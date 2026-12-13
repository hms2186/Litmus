//
//  CloudBackupStub.swift
//  ProgressStore asks CloudBackup to schedule a backup after saving. The test scripts compile ProgressStore without the app, and
//  the real CloudBackup needs the app's profile and study managers, so this stands in for it. It does nothing.
//

final class CloudBackup {
    static let shared = CloudBackup()
    func scheduleBackup() {}
}
