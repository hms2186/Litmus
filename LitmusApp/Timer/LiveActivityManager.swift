//
//  LiveActivityManager.swift
//  Prototype
//
//  Native Apple ActivityKit controller for Live Focus Stint Activities.
//  Provides real-time lock screen & Dynamic Island telemetry tracking.
//

import Foundation
import SwiftUI
import ActivityKit
import Combine

// MARK: - Native ActivityKit Manager
@MainActor
public final class LiveActivityManager: ObservableObject {
    public static let shared = LiveActivityManager()
    
    @Published public private(set) var activeActivityID: String?
    @Published public private(set) var isActivityActive: Bool = false
    
    private var currentActivity: Activity<FocusTimerAttributes>?
    
    private init() {}
    
    public func startFocusActivity(
        driverName: String,
        tyreCompound: String,
        topicTitle: String,
        subject: String = "",
        totalSeconds: Int,
        secondsRemaining: Int
    ) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            print("ActivityKit: Live Activities are not enabled on this device/simulator.")
            return
        }
        
        endFocusActivity()
        
        let attributes = FocusTimerAttributes(
            driverName: driverName,
            tyreCompound: tyreCompound,
            subject: subject
        )
        
        let contentState = Self.state(secondsRemaining: secondsRemaining, totalSeconds: totalSeconds, stint: tyreCompound, isPaused: false, topic: topicTitle)
        
        do {
            let activity = try Activity<FocusTimerAttributes>.request(
                attributes: attributes,
                content: .init(state: contentState, staleDate: contentState.endTime)
            )
            self.currentActivity = activity
            self.activeActivityID = activity.id
            self.isActivityActive = true
            print("ActivityKit: Successfully started live activity \(activity.id)")
        } catch {
            print("ActivityKit Error: \(error.localizedDescription)")
        }
    }
    
    public func updateFocusActivity(
        secondsRemaining: Int,
        totalSeconds: Int,
        isPaused: Bool,
        topicTitle: String
    ) {
        guard let activity = currentActivity else { return }
        let updatedState = Self.state(secondsRemaining: secondsRemaining, totalSeconds: totalSeconds, stint: activity.attributes.tyreCompound, isPaused: isPaused, topic: topicTitle)
        Task { @MainActor in
            await activity.update(.init(state: updatedState, staleDate: isPaused ? nil : updatedState.endTime))
        }
    }

    /// The timer as the widget needs it: when the whole timer began and when it ends, worked out from the time left now.
    private static func state(secondsRemaining: Int, totalSeconds: Int, stint: String, isPaused: Bool, topic: String) -> FocusTimerAttributes.ContentState {
        let now = Date()
        let progress = max(0.0, min(1.0, 1.0 - Double(secondsRemaining) / Double(max(1, totalSeconds))))
        return FocusTimerAttributes.ContentState(
            secondsRemaining: secondsRemaining,
            totalSeconds: totalSeconds,
            lapProgress: progress,
            currentStint: stint,
            isPaused: isPaused,
            topicTitle: topic,
            startTime: now.addingTimeInterval(-Double(totalSeconds - secondsRemaining)),
            endTime: now.addingTimeInterval(Double(secondsRemaining))
        )
    }

    /// Ends the timer's Live Activity, and any other of this app's: one left over from an earlier launch (the app was
    /// closed or restarted while a timer ran) has no reference here, and would otherwise keep counting on the Lock Screen
    /// and in the Dynamic Island with no timer behind it.
    public func endFocusActivity() {
        var running = Activity<FocusTimerAttributes>.activities
        if let current = currentActivity, !running.contains(where: { $0.id == current.id }) { running.append(current) }
        currentActivity = nil
        activeActivityID = nil
        isActivityActive = false
        guard !running.isEmpty else { return }
        Task { @MainActor in
            for activity in running { await activity.end(nil, dismissalPolicy: .immediate) }
            print("ActivityKit: Live activity ended")
        }
    }

    // MARK: - Convenient Lap Lifecycle Helpers
    public func startLapActivity(
        topicTitle: String,
        subject: String = "",
        durationMinutes: Double,
        tyreCompound: String = "Medium"
    ) {
        let total = Int(max(1.0, durationMinutes) * 60)
        startFocusActivity(
            driverName: "Driver",
            tyreCompound: tyreCompound,
            topicTitle: topicTitle,
            subject: subject,
            totalSeconds: total,
            secondsRemaining: total
        )
    }
    
    public func updateLapProgress(
        remainingSeconds: Int,
        totalMinutes: Double,
        isPaused: Bool = false,
        topicTitle: String = ""
    ) {
        let totalSecs = Int(max(1.0, totalMinutes) * 60)
        let title = topicTitle.isEmpty ? (currentActivity?.content.state.topicTitle ?? "Double Coincidence of Wants") : topicTitle
        updateFocusActivity(
            secondsRemaining: remainingSeconds,
            totalSeconds: totalSecs,
            isPaused: isPaused,
            topicTitle: title
        )
    }
    
    public func endLapActivity() {
        endFocusActivity()
    }
}
