//
//  LitmusShieldMonitor.swift
//  The Screen Time monitor extension. The system runs it when a focus timer's time is up, even with Litmus closed,
//  and it lifts the app shield. ScreenTimeManager (in the app) schedules that moment.
//
//  Needs the Family Controls capability on this target as well as on Litmus before it can run.
//

import DeviceActivity
import ManagedSettings

class LitmusShieldMonitor: DeviceActivityMonitor {
    /// The same named store as ScreenTimeManager's
    private let store = ManagedSettingsStore(named: ManagedSettingsStore.Name("dev.bongo.Litmus.FocusShield"))

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        store.clearAllSettings()
    }
}
