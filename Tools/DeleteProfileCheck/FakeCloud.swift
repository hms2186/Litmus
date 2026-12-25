//
//  FakeCloud.swift
//  Stands in for iCloud's key-value store, so what the app writes there and removes from it can be read back without an
//  iCloud account. The app's own CloudBackup.swift is compiled unchanged against it (the name shadows Foundation's).
//

import Foundation

final class NSUbiquitousKeyValueStore {
    static let `default` = NSUbiquitousKeyValueStore()
    static let didChangeExternallyNotification = Notification.Name("FakeCloudDidChange")
    private var values: [String: Any] = [:]
    func data(forKey key: String) -> Data? { values[key] as? Data }
    func set(_ value: Any?, forKey key: String) { values[key] = value }
    func removeObject(forKey key: String) { values[key] = nil }
    @discardableResult func synchronize() -> Bool { true }
}
