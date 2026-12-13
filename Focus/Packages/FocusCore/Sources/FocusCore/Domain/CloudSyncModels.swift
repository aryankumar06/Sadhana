import Foundation

public enum CloudSyncConstants {
    public static let defaultBundlePrefix = "dev.sadhana.focus"
    public static let defaultContainerIdentifier = "iCloud.\(defaultBundlePrefix)"

    /// Resolves the reverse-DNS bundle prefix configured via `FOCUS_BUNDLE_PREFIX` from `Bundle.main.bundleIdentifier`,
    /// falling back to `dev.sadhana.focus` in SwiftPM test runners or unbundled hosts.
    public static var bundlePrefix: String {
        resolvedBundlePrefix(from: Bundle.main.bundleIdentifier)
    }

    public static func resolvedBundlePrefix(from bundleIdentifier: String?) -> String {
        guard let identifier = bundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines),
              !identifier.isEmpty else {
            return defaultBundlePrefix
        }
        let knownSuffixes = [
            ".ios.watchkitapp.widgets",
            ".ios.watchkitapp",
            ".ios.activitymonitor",
            ".ios.shieldconfiguration",
            ".ios.shieldaction",
            ".ios.widgets",
            ".ios.unittests",
            ".ios.integrationtests",
            ".ios.enforcementtests",
            ".ios",
            ".mac",
        ]
        for suffix in knownSuffixes where identifier.hasSuffix(suffix) {
            let prefix = String(identifier.dropLast(suffix.count))
            if !prefix.isEmpty {
                return prefix
            }
        }
        return defaultBundlePrefix
    }

    public static var containerIdentifier: String {
        "iCloud.\(bundlePrefix)"
    }

    public static let zoneName = "FocusPersonalZone"
    public static let supportedSchemaVersion = 1
    public static let tombstoneRetentionDays = 30
    public static let maxPayloadBytes = 65_536
}

/// All 17 personal study entities synchronized via the owner's CloudKit Private Database.
/// FamilyControls tokens, authorization state, ManagedSettings, and DeviceActivity registrations are strictly excluded.
public enum CloudSyncEntityType: String, Sendable, Equatable, Codable, CaseIterable {
    case subject = "Subject"
    case focusSettings = "FocusSettings"
    case studyBoard = "StudyBoard"
    case lecture = "Lecture"
    case dsaSheet = "DSASheet"
    case focusSchedule = "FocusSchedule"
    case boardColumn = "BoardColumn"
    case dsaTopic = "DSATopic"
    case lectureProgress = "LectureProgress"
    case note = "Note"
    case studyItem = "StudyItem"
    case dsaProblem = "DSAProblem"
    case noteBlock = "NoteBlock"
    case studyTask = "StudyTask"
    case revisionRecord = "RevisionRecord"
    case studySession = "StudySession"
    case progressEvent = "ProgressEvent"

    public var recordTypeName: String { rawValue }

    /// Dependency ordering so parents push before children cleanly.
    public var pushOrder: Int {
        switch self {
        case .subject, .focusSettings: 0
        case .studyBoard, .lecture, .dsaSheet: 1
        case .focusSchedule, .boardColumn, .dsaTopic, .lectureProgress, .note: 2
        case .studyItem, .dsaProblem, .noteBlock: 3
        case .studyTask, .revisionRecord: 4
        case .studySession: 5
        case .progressEvent: 6
        }
    }

    public func recordName(for id: UUID) -> String {
        "\(recordTypeName)_\(id.uuidString.lowercased())"
    }

    public static func parseRecordName(_ recordName: String) -> (entityType: CloudSyncEntityType, id: UUID)? {
        guard let splitIndex = recordName.firstIndex(of: "_") else { return nil }
        let typePart = String(recordName[..<splitIndex])
        let uuidPart = String(recordName[recordName.index(after: splitIndex)...])
        guard let entityType = CloudSyncEntityType(rawValue: typePart),
              let uuid = UUID(uuidString: uuidPart) else {
            return nil
        }
        return (entityType, uuid)
    }
}

public enum CloudSyncValue: Sendable, Equatable, Codable {
    case string(String)
    case int64(Int64)
    case double(Double)
    case bool(Bool)
    case date(Date)
    case bytes(Data)
    case uuidString(String)

    public var stringValue: String? {
        switch self {
        case let .string(v): v
        case let .uuidString(v): v
        default: nil
        }
    }

    public var intValue: Int? {
        if case let .int64(v) = self { return Int(v) }
        return nil
    }

    public var int64Value: Int64? {
        if case let .int64(v) = self { return v }
        return nil
    }

    public var doubleValue: Double? {
        if case let .double(v) = self { return v }
        return nil
    }

    public var boolValue: Bool? {
        if case let .bool(v) = self { return v }
        if case let .int64(v) = self { return v != 0 }
        return nil
    }

    public var dateValue: Date? {
        if case let .date(v) = self { return v }
        return nil
    }

    public var dataValue: Data? {
        if case let .bytes(v) = self { return v }
        return nil
    }

    public var uuidValue: UUID? {
        switch self {
        case let .uuidString(v), let .string(v):
            UUID(uuidString: v)
        default:
            nil
        }
    }
}

/// Platform-agnostic representation of a synced record (`CLOUDKIT_SCHEMA.md` §3).
public struct CloudSyncRecordPayload: Sendable, Equatable, Codable, Identifiable {
    public let id: UUID
    public let entityType: CloudSyncEntityType
    public let recordName: String
    public var schemaVersion: Int
    public var createdAt: Date
    public var updatedAt: Date
    public var isDeleted: Bool
    public var deletedAt: Date?
    public var originDeviceID: String
    public var fields: [String: CloudSyncValue]
    public var systemFieldsArchive: Data?

    public var isReadOnlyUnsupportedSchema: Bool {
        schemaVersion > CloudSyncConstants.supportedSchemaVersion
    }

    public init(
        id: UUID,
        entityType: CloudSyncEntityType,
        recordName: String? = nil,
        schemaVersion: Int = CloudSyncConstants.supportedSchemaVersion,
        createdAt: Date,
        updatedAt: Date,
        isDeleted: Bool = false,
        deletedAt: Date? = nil,
        originDeviceID: String,
        fields: [String: CloudSyncValue] = [:],
        systemFieldsArchive: Data? = nil
    ) {
        self.id = id
        self.entityType = entityType
        self.recordName = recordName ?? entityType.recordName(for: id)
        self.schemaVersion = schemaVersion
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.isDeleted = isDeleted
        self.deletedAt = deletedAt
        self.originDeviceID = originDeviceID
        self.fields = fields
        self.systemFieldsArchive = systemFieldsArchive
    }
}

public enum CloudSyncAccountState: String, Sendable, Equatable, Codable {
    case available
    case noAccount
    case restricted
    case couldNotDetermine
    case temporarilyUnavailable

    public var displayReason: String {
        switch self {
        case .available: "iCloud Ready"
        case .noAccount: "iCloud signed out — local only"
        case .restricted: "iCloud access restricted on this device"
        case .couldNotDetermine: "Checking iCloud account status"
        case .temporarilyUnavailable: "iCloud temporarily unavailable"
        }
    }
}

public enum CloudSyncStatus: Sendable, Equatable, Codable {
    case idle(lastSyncedAt: Date?)
    case syncing
    case offline(pendingCount: Int)
    case accountUnavailable(reason: String)
    case quotaExceeded
    case failed(message: String, lastSyncedAt: Date?)

    public var summaryText: String {
        switch self {
        case let .idle(lastSyncedAt):
            if lastSyncedAt != nil {
                "Synced with iCloud Private Database"
            } else {
                "Ready to sync when signed in to iCloud"
            }
        case .syncing:
            "Syncing with iCloud..."
        case let .offline(pendingCount):
            pendingCount > 0
                ? "Offline — \(pendingCount) local change\(pendingCount == 1 ? "" : "s") queued"
                : "Offline — local study & blocking continue"
        case let .accountUnavailable(reason):
            reason
        case .quotaExceeded:
            "iCloud storage full — uploads paused (local unaffected)"
        case let .failed(message, _):
            "Sync paused: \(message)"
        }
    }
}

public struct CloudSyncConflictPair: Sendable, Equatable {
    public let localRecordName: String
    public let serverRecord: CloudSyncRecordPayload

    public init(localRecordName: String, serverRecord: CloudSyncRecordPayload) {
        self.localRecordName = localRecordName
        self.serverRecord = serverRecord
    }
}

public enum CloudSyncTransportError: Error, Sendable, Equatable, LocalizedError {
    case notAuthenticated
    case accountUnavailable(CloudSyncAccountState)
    case quotaExceeded
    case networkUnavailable
    case rateLimited(retryAfterSeconds: TimeInterval?)
    case zoneNotFound
    case userDeletedZone
    case changeTokenExpired
    case serverRecordChanged(serverRecord: CloudSyncRecordPayload)
    case partialFailures(savedRecordNames: [String], conflicts: [CloudSyncConflictPair], firstFailureMessage: String?)
    case unknown(String)

    public var errorDescription: String? {
        switch self {
        case .notAuthenticated:
            "iCloud signed out — local only"
        case let .accountUnavailable(state):
            state.displayReason
        case .quotaExceeded:
            "iCloud storage full"
        case .networkUnavailable:
            "No internet connection"
        case .rateLimited:
            "iCloud requested temporary backoff"
        case .zoneNotFound, .userDeletedZone:
            "Private sync zone missing and will be recreated"
        case .changeTokenExpired:
            "Sync change token expired — performing full re-fetch"
        case .serverRecordChanged:
            "Record conflict resolved by deterministic merge"
        case let .partialFailures(_, _, message):
            message ?? "Some records could not be uploaded"
        case let .unknown(message):
            message
        }
    }
}

public struct CloudSyncBatchResult: Sendable, Equatable {
    public let savedRecords: [CloudSyncRecordPayload]
    public let conflicts: [CloudSyncConflictPair]
    public let quotaExceeded: Bool
    public let transientError: CloudSyncTransportError?

    public init(
        savedRecords: [CloudSyncRecordPayload] = [],
        conflicts: [CloudSyncConflictPair] = [],
        quotaExceeded: Bool = false,
        transientError: CloudSyncTransportError? = nil
    ) {
        self.savedRecords = savedRecords
        self.conflicts = conflicts
        self.quotaExceeded = quotaExceeded
        self.transientError = transientError
    }
}

public struct CloudSyncPullResult: Sendable, Equatable {
    public let changedRecords: [CloudSyncRecordPayload]
    public let deletedRecordNames: [String]
    public let nextChangeTokenData: Data?

    public init(
        changedRecords: [CloudSyncRecordPayload] = [],
        deletedRecordNames: [String] = [],
        nextChangeTokenData: Data? = nil
    ) {
        self.changedRecords = changedRecords
        self.deletedRecordNames = deletedRecordNames
        self.nextChangeTokenData = nextChangeTokenData
    }
}

public struct CloudSyncStateSnapshot: Sendable, Equatable, Codable {
    public var status: CloudSyncStatus
    public var pendingRecordNames: Set<String>
    public var lastChangeTokenData: Data?
    public var lastSuccessfulSyncAt: Date?
    public var zoneCreated: Bool
    public var isQuotaPaused: Bool
    public var needsFullResync: Bool

    public init(
        status: CloudSyncStatus = .idle(lastSyncedAt: nil),
        pendingRecordNames: Set<String> = [],
        lastChangeTokenData: Data? = nil,
        lastSuccessfulSyncAt: Date? = nil,
        zoneCreated: Bool = false,
        isQuotaPaused: Bool = false,
        needsFullResync: Bool = false
    ) {
        self.status = status
        self.pendingRecordNames = pendingRecordNames
        self.lastChangeTokenData = lastChangeTokenData
        self.lastSuccessfulSyncAt = lastSuccessfulSyncAt
        self.zoneCreated = zoneCreated
        self.isQuotaPaused = isQuotaPaused
        self.needsFullResync = needsFullResync
    }
}
