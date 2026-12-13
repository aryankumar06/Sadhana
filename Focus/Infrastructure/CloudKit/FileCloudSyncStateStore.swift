import FocusCore
import Foundation

/// Persists device-local CloudKit sync bookkeeping (change tokens, upload timestamps,
/// CKRecord system fields archives, and unresolved orphan parent links). Nothing here ever syncs to CloudKit.
actor FileCloudSyncStateStore: CloudSyncStatePersisting {
    struct Journal: Codable, Sendable {
        var snapshot: CloudSyncStateSnapshot = CloudSyncStateSnapshot()
        var uploadedTimestamps: [String: Date] = [:]
        var systemFieldsArchives: [String: Data] = [:]
        var pendingParentLinks: [String: [String: UUID]] = [:]
    }

    private let fileURL: URL
    private let fileManager: FileManager
    private var cachedJournal: Journal?

    init(
        directoryURL: URL = FileCloudSyncStateStore.defaultDirectory(),
        fileName: String = "cloud_sync_journal_v1.json",
        fileManager: FileManager = .default
    ) {
        self.fileURL = directoryURL.appendingPathComponent(fileName, isDirectory: false)
        self.fileManager = fileManager
    }

    static func defaultDirectory(fileManager: FileManager = .default) -> URL {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return base.appendingPathComponent("FocusSync", isDirectory: true)
    }

    // MARK: - CloudSyncStatePersisting

    func loadState() async throws -> CloudSyncStateSnapshot {
        try loadJournal().snapshot
    }

    func saveState(_ state: CloudSyncStateSnapshot) async throws {
        var journal = try loadJournal()
        journal.snapshot = state
        try persist(journal)
    }

    // MARK: - Sync Journal Bookkeeping

    func uploadedTimestamp(for recordName: String) throws -> Date? {
        try loadJournal().uploadedTimestamps[recordName]
    }

    func systemFieldsArchive(for recordName: String) throws -> Data? {
        try loadJournal().systemFieldsArchives[recordName]
    }

    func markUploaded(recordName: String, updatedAt: Date, systemFieldsArchive: Data?) throws {
        var journal = try loadJournal()
        journal.uploadedTimestamps[recordName] = updatedAt
        if let systemFieldsArchive {
            journal.systemFieldsArchives[recordName] = systemFieldsArchive
        }
        try persist(journal)
    }

    func markSyncedFromRemote(
        recordName: String,
        updatedAt: Date?,
        systemFieldsArchive: Data?
    ) throws {
        var journal = try loadJournal()
        if let updatedAt {
            journal.uploadedTimestamps[recordName] = updatedAt
        }
        if let systemFieldsArchive {
            journal.systemFieldsArchives[recordName] = systemFieldsArchive
        }
        try persist(journal)
    }

    func removeUploadedTracking(recordNames: [String]) throws {
        guard !recordNames.isEmpty else { return }
        var journal = try loadJournal()
        for name in recordNames {
            journal.uploadedTimestamps.removeValue(forKey: name)
            journal.systemFieldsArchives.removeValue(forKey: name)
            journal.pendingParentLinks.removeValue(forKey: name)
        }
        try persist(journal)
    }

    func setPendingParentLinks(_ links: [String: UUID], for recordName: String) throws {
        var journal = try loadJournal()
        if links.isEmpty {
            journal.pendingParentLinks.removeValue(forKey: recordName)
        } else {
            journal.pendingParentLinks[recordName] = links
        }
        try persist(journal)
    }

    func pendingLinksSnapshot() throws -> [String: [String: UUID]] {
        try loadJournal().pendingParentLinks
    }

    func resetAll() throws {
        cachedJournal = Journal()
        if fileManager.fileExists(atPath: fileURL.path) {
            try fileManager.removeItem(at: fileURL)
        }
    }

    private func loadJournal() throws -> Journal {
        if let cachedJournal {
            return cachedJournal
        }
        guard fileManager.fileExists(atPath: fileURL.path) else {
            let empty = Journal()
            cachedJournal = empty
            return empty
        }
        let data = try Data(contentsOf: fileURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(Journal.self, from: data)
        cachedJournal = decoded
        return decoded
    }

    private func persist(_ journal: Journal) throws {
        let dir = fileURL.deletingLastPathComponent()
        try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(journal)
        try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        cachedJournal = journal
    }
}
