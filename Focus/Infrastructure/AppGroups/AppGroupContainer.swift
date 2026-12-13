import FocusCore
import Foundation

/// Resolves the on-device directory that holds Focus's local state (selection, enforcement snapshot).
///
/// Resolution order:
/// 1. The configured App Group container (`FocusState/`, default `group.dev.sadhana.focus`), when the entitlement is provisioned.
/// 2. `Application Support/FocusFallback/` when the App Group is unavailable (for example an unprovisioned build).
///
/// The reported `StorageLocation` always reflects where files actually live, so the UI never claims
/// App Group storage when the fallback is in use. Nothing here is synced to CloudKit.
struct AppGroupContainer: Sendable, Equatable {
    static let defaultAppGroupIdentifier = "group.\(CloudSyncConstants.defaultBundlePrefix)"
    static let defaultWatchAppGroupIdentifier = "group.\(CloudSyncConstants.defaultBundlePrefix).watch"
    static let appGroupDirectoryName = "FocusState"
    static let fallbackDirectoryName = "FocusFallback"

    static var appGroupIdentifier: String {
        "group.\(CloudSyncConstants.bundlePrefix)"
    }

    static var watchAppGroupIdentifier: String {
        "group.\(CloudSyncConstants.bundlePrefix).watch"
    }

    let directoryURL: URL
    let storageLocation: StorageLocation

    /// Creates a container rooted at an explicit directory. Used by tests for deterministic isolation.
    init(
        injectedDirectory: URL,
        storageLocation: StorageLocation = .localFallback(reason: "Injected storage directory.")
    ) {
        self.directoryURL = injectedDirectory
        self.storageLocation = storageLocation
    }

    /// Resolves the real container for this process.
    static func resolve(
        groupIdentifier: String = appGroupIdentifier,
        fileManager: FileManager = .default
    ) -> AppGroupContainer {
        if let groupURL = fileManager.containerURL(forSecurityApplicationGroupIdentifier: groupIdentifier) {
            return AppGroupContainer(
                injectedDirectory: groupURL.appendingPathComponent(appGroupDirectoryName, isDirectory: true),
                storageLocation: .appGroup(identifier: groupIdentifier)
            )
        }

        let reason = "App Group \(groupIdentifier) is not available to this build; using app-private storage."
        let supportURL = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return AppGroupContainer(
            injectedDirectory: supportURL.appendingPathComponent(fallbackDirectoryName, isDirectory: true),
            storageLocation: .localFallback(reason: reason)
        )
    }

    // MARK: - File access

    func fileURL(named name: String) -> URL {
        directoryURL.appendingPathComponent(name, isDirectory: false)
    }

    /// Atomically writes `data`, protected until first user authentication so background reads still work after unlock.
    func write(_ data: Data, named name: String) throws {
        try ensureDirectoryExists()
        try data.write(
            to: fileURL(named: name),
            options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        )
    }

    /// Returns file contents, or `nil` if the file does not exist.
    func read(named name: String) throws -> Data? {
        let url = fileURL(named: name)
        guard FileManager.default.fileExists(atPath: url.path) else {
            return nil
        }
        return try Data(contentsOf: url)
    }

    /// Removes a file if present. Idempotent.
    func remove(named name: String) throws {
        let url = fileURL(named: name)
        guard FileManager.default.fileExists(atPath: url.path) else {
            return
        }
        try FileManager.default.removeItem(at: url)
    }

    private func ensureDirectoryExists() throws {
        try FileManager.default.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true,
            attributes: nil
        )
    }
}
