//
//  ScreenTimeManager.swift
//  Litmus
//
//  Official Apple Screen Time API integration using FamilyControls and ManagedSettings.
//  Shields selected applications, categories, and web domains while a focus session/lap is active,
//  and lifts restrictions as soon as the session finishes or is aborted.
//
//  COMPLIANCE & HIG SPECIFICATIONS:
//  - Strictly adheres to Apple App Store Review Guideline 2.5.1 for Individual Device Management.
//  - Operates exclusively on-device: FamilyActivitySelection and opaque ApplicationTokens are never
//    transmitted, inspected, or synced to any external server.
//  - Uses PropertyListEncoder / PropertyListDecoder for persistent storage of opaque tokens.
//  - Observes live authorization status changes via Combine subscription to AuthorizationCenter.shared.$authorizationStatus.
//

import SwiftUI
import Combine
import FamilyControls
import ManagedSettings
import DeviceActivity

@MainActor
public final class ScreenTimeManager: ObservableObject {
    public static let shared = ScreenTimeManager()

    // MARK: - Published Properties

    @Published public private(set) var status: AuthorizationStatus = AuthorizationCenter.shared.authorizationStatus
    @Published public var selection: FamilyActivitySelection {
        didSet {
            saveSelection()
        }
    }
    @Published public private(set) var isShieldActive: Bool = false
    @Published public private(set) var isRequestingAuth: Bool = false
    @Published public private(set) var statusMessage: String = ""
    /// When a running Strict Mode timer ends. Until then nothing in Litmus lifts the shield, closing and reopening included
    @Published public private(set) var strictHoldEnd: Date?

    /// Master user preference to activate app blocking during focus stints
    @AppStorage("settings_app_blocking") public var isAppBlockingEnabled: Bool = true

    /// Strict Mode: while a timer is blocking apps, it cannot be paused or ended early (the timer screen enforces it).
    @AppStorage("settings_app_blocking_strict") public var isStrictMode: Bool = false


    // MARK: - Private Storage & Store

    private let store: ManagedSettingsStore
    private let selectionKey = "dev.bongo.Litmus.FamilyActivitySelection.v2"
    /// When the running lap's shield should be gone. Shields live in the system, not in the app, so this is how a
    /// shield left behind by a closed app is found and lifted.
    private let shieldEndKey = "dev.bongo.Litmus.ShieldEndsAt"
    private let strictHoldKey = "dev.bongo.Litmus.StrictHoldEndsAt"
    /// The schedule the monitor extension (LitmusShieldMonitor) watches, to lift the shield on time with Litmus closed
    private let unblockActivity = DeviceActivityName("dev.bongo.Litmus.FocusLap")
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Computed Properties

    public var isAuthorized: Bool { Self.isApproved(status) }

    /// A Strict Mode timer is running and apps are held until it ends. Taking Screen Time access away in iOS Settings
    /// releases it (the system then drops the shield itself).
    public var isStrictLockActive: Bool {
        guard let end = strictHoldEnd, status != .denied else { return false }
        return Date() < end
    }

    public var hasSelection: Bool {
        let hasRealSelection = !selection.applicationTokens.isEmpty ||
                               !selection.categoryTokens.isEmpty ||
                               !selection.webDomainTokens.isEmpty
        return hasRealSelection
    }

    public var selectionCount: Int {
        let realCount = selection.applicationTokens.count +
                        selection.categoryTokens.count +
                        selection.webDomainTokens.count
        return realCount
    }

    // MARK: - Initialization

    private init() {
        self.store = ManagedSettingsStore(named: ManagedSettingsStore.Name("dev.bongo.Litmus.FocusShield"))

        // Load saved selection via PropertyListDecoder (required for opaque tokens)
        if let data = UserDefaults.standard.data(forKey: selectionKey),
           let saved = try? PropertyListDecoder().decode(FamilyActivitySelection.self, from: data) {
            self.selection = saved
        } else {
            self.selection = FamilyActivitySelection()
        }


        let held = UserDefaults.standard.double(forKey: strictHoldKey)
        if held > 0 { strictHoldEnd = Date(timeIntervalSince1970: held) }

        observeAuthorizationStatus()

        // Access removed while Litmus was closed can read as "not asked" rather than "denied". A Strict Mode hold
        // left from then is released once the status has had time to arrive and still is not approved
        if strictHoldEnd != nil {
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(10))
                guard let self, self.strictHoldEnd != nil, !self.isAuthorized else { return }
                self.releaseStrictHold()
            }
        }

        // Closing Litmus ends an ordinary lap, so its shield is lifted with it (a Strict Mode shield stays: stopBlocking
        // refuses). iOS does not send this to a suspended app: the monitor extension and reconcileShield cover that
        NotificationCenter.default.publisher(for: UIApplication.willTerminateNotification)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.stopBlocking() } }
            .store(in: &cancellables)
    }

    // MARK: - Authorization

    private func observeAuthorizationStatus() {
        AuthorizationCenter.shared.$authorizationStatus
            .receive(on: DispatchQueue.main)
            .sink { [weak self] newStatus in
                self?.handleStatusUpdate(newStatus)
            }
            .store(in: &cancellables)
    }

    private func handleStatusUpdate(_ newStatus: AuthorizationStatus) {
        // Access taken away is the way out of Strict Mode. It does not always read as "denied"
        let removed = Self.isApproved(status) && !Self.isApproved(newStatus)
        self.status = newStatus
        if removed { releaseStrictHold() }
        // Matched through isApproved, because `approvedWithDataAccess` exists only from iOS 26.4
        if Self.isApproved(newStatus) {
            self.statusMessage = "Screen Time access authorized."
            return
        }
        switch newStatus {
        case .denied:
            self.statusMessage = "Screen Time permission denied. Enable in Settings."
        case .notDetermined:
            self.statusMessage = "Screen Time authorization required."
        default:
            self.statusMessage = "Screen Time status unknown."
        }
    }

    /// Ends a Strict Mode hold early and lifts the shield.
    private func releaseStrictHold() {
        strictHoldEnd = nil
        stopBlocking()
    }

    /// Approved, including the variant that also allows data access (iOS 26.4 and later).
    private static func isApproved(_ status: AuthorizationStatus) -> Bool {
        if status == .approved { return true }
        if #available(iOS 26.4, *), status == .approvedWithDataAccess { return true }
        return false
    }

    /// Requests Screen Time authorization using Apple's official FamilyControls framework.
    /// Strictly requests `.individual` authorization to adhere to App Store Review Guideline 2.5.1.
    @discardableResult
    public func requestAuthorization() async -> Bool {
        isRequestingAuth = true
        defer { isRequestingAuth = false }

        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
            handleStatusUpdate(AuthorizationCenter.shared.authorizationStatus)
            return isAuthorized
        } catch let authError as FamilyControlsError {
            switch authError {
            case .restricted:
                statusMessage = "Screen Time access is restricted on this \(DeviceKind.name). On a child’s account, a parent can limit apps in Settings, under Screen Time."
            case .unavailable:
                statusMessage = "Screen Time is unavailable on this \(DeviceKind.name)."
            case .invalidArgument:
                statusMessage = "Invalid Screen Time configuration."
            case .invalidAccountType:
                statusMessage = "This Apple Account can’t allow app blocking. On a child’s account, a parent can limit apps in Settings, under Screen Time."
            case .authorizationConflict:
                statusMessage = "Screen Time authorization conflict detected."
            case .authorizationCanceled:
                statusMessage = "Screen Time authorization request was canceled."
            case .networkError:
                statusMessage = "Network error during Screen Time verification."
            case .authenticationMethodUnavailable:
                statusMessage = "Set a passcode on this \(DeviceKind.name), then try again."
            case .unauthorized:
                statusMessage = "Screen Time access was not approved."
            @unknown default:
                statusMessage = "Screen Time authorization failed."
            }
            print("[ScreenTimeManager] FamilyControlsError: \(authError.localizedDescription)")
            return false
        } catch {
            print("[ScreenTimeManager] Authorization error: \(error.localizedDescription)")
            // The system's own wording here is about its internals ("Couldn’t communicate with a helper application")
            statusMessage = "App blocking isn’t available on this \(DeviceKind.name) right now. On a child’s account, a parent can limit apps in Settings, under Screen Time."
            return false
        }
    }

    // MARK: - Shield Activation & Deactivation

    /// Applies native shields to selected applications, categories, and web domains for the active focus lap.
    public func startBlocking(for seconds: TimeInterval? = nil) {
        guard isAppBlockingEnabled else { return }
        guard isAuthorized, hasSelection else { return }
        // Recorded first, so a shield is never applied without a time by which it must be lifted
        let limit = seconds ?? 4 * 3600
        UserDefaults.standard.set(Date().addingTimeInterval(limit + 10).timeIntervalSince1970, forKey: shieldEndKey)
        let end = Date().addingTimeInterval(limit)
        if isStrictMode, seconds != nil {
            strictHoldEnd = end
            UserDefaults.standard.set(end.timeIntervalSince1970, forKey: strictHoldKey)
        }
        scheduleUnblock(at: end)

        let applications = selection.applicationTokens
        let categories = selection.categoryTokens
        let webDomains = selection.webDomainTokens

        // The system takes at most 50 of each at once (AppBlockingView says so when more are chosen)
        store.shield.applications = applications.isEmpty ? nil : Set(applications.prefix(Self.shieldLimit))
        store.shield.applicationCategories = categories.isEmpty ? nil : .specific(Set(categories.prefix(Self.shieldLimit)))
        // A chosen category covers its websites too, or a blocked app is simply opened in Safari instead
        store.shield.webDomainCategories = categories.isEmpty ? nil : .specific(Set(categories.prefix(Self.shieldLimit)))
        store.shield.webDomains = webDomains.isEmpty ? nil : Set(webDomains.prefix(Self.shieldLimit))
        isShieldActive = true
    }

    /// Lifts all shields immediately, restoring normal access to all applications.
    public func stopBlocking() {
        // Two seconds of grace: the lap's own clock reaches zero about when the hold does
        if let end = strictHoldEnd, status != .denied, Date() < end.addingTimeInterval(-2) { return }
        strictHoldEnd = nil
        UserDefaults.standard.removeObject(forKey: strictHoldKey)
        UserDefaults.standard.removeObject(forKey: shieldEndKey)
        DeviceActivityCenter().stopMonitoring([unblockActivity])
        store.clearAllSettings()
        isShieldActive = false
    }

    /// Asks the system to run the monitor extension when the lap ends, which lifts the shield even if Litmus is closed.
    private func scheduleUnblock(at end: Date) {
        // A schedule shorter than 15 minutes is refused, so a short lap's interval starts in the past
        let start = min(Date(), end.addingTimeInterval(-15 * 60 - 5))
        let parts: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        let schedule = DeviceActivitySchedule(intervalStart: Calendar.current.dateComponents(parts, from: start),
                                              intervalEnd: Calendar.current.dateComponents(parts, from: end), repeats: false)
        do {
            try DeviceActivityCenter().startMonitoring(unblockActivity, during: schedule)
        } catch {
            // The shield is still lifted when Litmus is next in front (reconcileShield)
            print("[ScreenTimeManager] Could not schedule the unblock: \(error.localizedDescription)")
        }
    }

    /// Lifts a shield that no lap is using any more. At launch (`coldLaunch`) no lap can be running, because a lap
    /// does not survive the app being closed. While the app is open, a shield is lifted once its time has passed.
    public func reconcileShield(coldLaunch: Bool) {
        // A Strict Mode lap does survive closing: its shield stays until its time
        if isStrictLockActive { isShieldActive = true; return }
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: shieldEndKey) != nil else { return }
        let end = defaults.double(forKey: shieldEndKey)
        if coldLaunch || Date().timeIntervalSince1970 > end { stopBlocking() }
    }

    /// Clears selected applications and restores normal device access.
    public func clearSelection() {
        selection = FamilyActivitySelection()
        saveSelection()
        if isShieldActive {
            stopBlocking()
        }
    }

    /// Reset App: lifts any shield, a Strict Mode hold included, and forgets the chosen apps.
    func eraseForReset() {
        strictHoldEnd = nil
        stopBlocking()
        selection = FamilyActivitySelection()
    }

    /// Whether more apps or websites are chosen than the system can block at once.
    var isOverShieldLimit: Bool {
        selection.applicationTokens.count > Self.shieldLimit || selection.webDomainTokens.count > Self.shieldLimit
    }

    static let shieldLimit = 50

    /// Opens the Settings app to allow user to adjust Screen Time permissions.
    public func openSystemSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    // MARK: - Token Serialization

    private func saveSelection() {
        do {
            let data = try PropertyListEncoder().encode(selection)
            UserDefaults.standard.set(data, forKey: selectionKey)
        } catch {
            print("[ScreenTimeManager] PropertyListEncoder error saving selection: \(error)")
        }
    }
}

// MARK: - Compatibility Alias
public typealias AppBlocker = ScreenTimeManager
