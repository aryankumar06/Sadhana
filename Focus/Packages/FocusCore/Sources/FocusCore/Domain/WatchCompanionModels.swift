import Foundation

/// Watch companion commands sent from Apple Watch to iPhone enforcement authority.
public enum WatchSessionCommandAction: String, Sendable, Equatable, Codable, CaseIterable {
    case startSession = "start_session"
    case startBreak = "start_break"
    case resumeFocus = "resume_focus"
    case completeSession = "complete_session"
    case cancelSession = "cancel_session"
    case requestSync = "request_sync"
}

/// Versioned, expiring Watch command envelope carrying a unique command ID for idempotency.
public struct WatchCommandRequest: Sendable, Equatable, Codable, Identifiable {
    public static let currentSchemaVersion = 1
    public static let defaultValidityWindow: TimeInterval = 300
    public static let messagePayloadKey = "focus_watch_command_v1"

    public var id: UUID { commandID }
    public let schemaVersion: Int
    public let commandID: UUID
    public let action: WatchSessionCommandAction
    public let mode: StudySessionMode?
    public let durationMinutes: Int?
    public let breakMinutes: Int?
    public let blockDistractions: Bool?
    public let issuedAt: Date
    public let expiresAt: Date
    public let sourceDeviceID: String

    public init(
        schemaVersion: Int = WatchCommandRequest.currentSchemaVersion,
        commandID: UUID = UUID(),
        action: WatchSessionCommandAction,
        mode: StudySessionMode? = nil,
        durationMinutes: Int? = nil,
        breakMinutes: Int? = nil,
        blockDistractions: Bool? = nil,
        issuedAt: Date = Date(),
        expiresAt: Date? = nil,
        sourceDeviceID: String = "watch"
    ) {
        self.schemaVersion = schemaVersion
        self.commandID = commandID
        self.action = action
        self.mode = mode
        self.durationMinutes = durationMinutes
        self.breakMinutes = breakMinutes
        self.blockDistractions = blockDistractions
        self.issuedAt = issuedAt
        self.expiresAt = expiresAt ?? issuedAt.addingTimeInterval(Self.defaultValidityWindow)
        self.sourceDeviceID = sourceDeviceID
    }

    public func isStale(at date: Date) -> Bool {
        date > expiresAt || schemaVersion > Self.currentSchemaVersion
    }
}

/// Resolution status returned by the iPhone authority for a Watch command.
public enum WatchCommandStatus: String, Sendable, Equatable, Codable {
    case accepted
    case rejectedStale = "rejected_stale"
    case rejectedDuplicate = "rejected_duplicate"
    case rejectedConflict = "rejected_conflict"
    case rejectedNoActiveSession = "rejected_no_active_session"
    case rejectedAuthorizationRequired = "rejected_authorization_required"
    case rejectedSelectionEmpty = "rejected_selection_empty"
    case failed

    public var isAccepted: Bool {
        self == .accepted
    }
}

/// Authoritative acknowledgement produced only after the iPhone persists and enforces the transition.
public struct WatchCommandAcknowledgement: Sendable, Equatable, Codable {
    public static let messagePayloadKey = "focus_watch_ack_v1"

    public let schemaVersion: Int
    public let commandID: UUID
    public let action: WatchSessionCommandAction
    public let status: WatchCommandStatus
    public let message: String?
    public let processedAt: Date
    public let context: WatchCompanionContext

    public init(
        schemaVersion: Int = WatchCommandRequest.currentSchemaVersion,
        commandID: UUID,
        action: WatchSessionCommandAction,
        status: WatchCommandStatus,
        message: String? = nil,
        processedAt: Date = Date(),
        context: WatchCompanionContext
    ) {
        self.schemaVersion = schemaVersion
        self.commandID = commandID
        self.action = action
        self.status = status
        self.message = message
        self.processedAt = processedAt
        self.context = context
    }
}

/// Minimal state pushed from iPhone to Watch via WatchConnectivity.
/// Never carries Screen Time selection tokens or CloudKit state.
public struct WatchCompanionContext: Sendable, Equatable, Codable {
    public static let currentSchemaVersion = 1
    public static let applicationContextKey = "focus_watch_context_v1"

    public let schemaVersion: Int
    public let generatedAt: Date
    public let sessionID: UUID?
    public let sessionTitle: String?
    public let sessionState: StudySessionState?
    public let sessionMode: StudySessionMode?
    public let intervalStartedAt: Date?
    public let intervalEndsAt: Date?
    public let focusedSecondsInSession: Int
    public let breakSecondsInSession: Int
    public let todayFocusedSeconds: Int
    public let todayBreakSeconds: Int
    public let dailyGoalSeconds: Int
    public let currentStreakDays: Int
    public let defaultSessionMinutes: Int
    public let defaultBreakMinutes: Int
    public let strictMode: Bool
    public let hapticsEnabled: Bool
    public let shieldsActive: Bool
    public let blockingReadyOnPhone: Bool
    public let lastErrorMessage: String?
    public let themeColor: AppThemeColor

    public init(
        schemaVersion: Int = WatchCompanionContext.currentSchemaVersion,
        generatedAt: Date,
        sessionID: UUID? = nil,
        sessionTitle: String? = nil,
        sessionState: StudySessionState? = nil,
        sessionMode: StudySessionMode? = nil,
        intervalStartedAt: Date? = nil,
        intervalEndsAt: Date? = nil,
        focusedSecondsInSession: Int = 0,
        breakSecondsInSession: Int = 0,
        todayFocusedSeconds: Int = 0,
        todayBreakSeconds: Int = 0,
        dailyGoalSeconds: Int = FocusSettingsDTO.defaultDailyGoalSeconds,
        currentStreakDays: Int = 0,
        defaultSessionMinutes: Int = 90,
        defaultBreakMinutes: Int = 15,
        strictMode: Bool = false,
        hapticsEnabled: Bool = true,
        shieldsActive: Bool = false,
        blockingReadyOnPhone: Bool = false,
        lastErrorMessage: String? = nil,
        themeColor: AppThemeColor = .blue
    ) {
        self.schemaVersion = schemaVersion
        self.generatedAt = generatedAt
        self.sessionID = sessionID
        self.sessionTitle = sessionTitle
        self.sessionState = sessionState
        self.sessionMode = sessionMode
        self.intervalStartedAt = intervalStartedAt
        self.intervalEndsAt = intervalEndsAt
        self.focusedSecondsInSession = max(0, focusedSecondsInSession)
        self.breakSecondsInSession = max(0, breakSecondsInSession)
        self.todayFocusedSeconds = max(0, todayFocusedSeconds)
        self.todayBreakSeconds = max(0, todayBreakSeconds)
        self.dailyGoalSeconds = max(900, dailyGoalSeconds)
        self.currentStreakDays = max(0, currentStreakDays)
        self.defaultSessionMinutes = max(5, defaultSessionMinutes)
        self.defaultBreakMinutes = max(0, defaultBreakMinutes)
        self.strictMode = strictMode
        self.hapticsEnabled = hapticsEnabled
        self.shieldsActive = shieldsActive
        self.blockingReadyOnPhone = blockingReadyOnPhone
        self.lastErrorMessage = lastErrorMessage
        self.themeColor = themeColor
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.schemaVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? Self.currentSchemaVersion
        self.generatedAt = try container.decode(Date.self, forKey: .generatedAt)
        self.sessionID = try container.decodeIfPresent(UUID.self, forKey: .sessionID)
        self.sessionTitle = try container.decodeIfPresent(String.self, forKey: .sessionTitle)
        self.sessionState = try container.decodeIfPresent(StudySessionState.self, forKey: .sessionState)
        self.sessionMode = try container.decodeIfPresent(StudySessionMode.self, forKey: .sessionMode)
        self.intervalStartedAt = try container.decodeIfPresent(Date.self, forKey: .intervalStartedAt)
        self.intervalEndsAt = try container.decodeIfPresent(Date.self, forKey: .intervalEndsAt)
        self.focusedSecondsInSession = try container.decodeIfPresent(Int.self, forKey: .focusedSecondsInSession) ?? 0
        self.breakSecondsInSession = try container.decodeIfPresent(Int.self, forKey: .breakSecondsInSession) ?? 0
        self.todayFocusedSeconds = try container.decodeIfPresent(Int.self, forKey: .todayFocusedSeconds) ?? 0
        self.todayBreakSeconds = try container.decodeIfPresent(Int.self, forKey: .todayBreakSeconds) ?? 0
        self.dailyGoalSeconds = try container.decodeIfPresent(Int.self, forKey: .dailyGoalSeconds) ?? FocusSettingsDTO.defaultDailyGoalSeconds
        self.currentStreakDays = try container.decodeIfPresent(Int.self, forKey: .currentStreakDays) ?? 0
        self.defaultSessionMinutes = try container.decodeIfPresent(Int.self, forKey: .defaultSessionMinutes) ?? 90
        self.defaultBreakMinutes = try container.decodeIfPresent(Int.self, forKey: .defaultBreakMinutes) ?? 15
        self.strictMode = try container.decodeIfPresent(Bool.self, forKey: .strictMode) ?? false
        self.hapticsEnabled = try container.decodeIfPresent(Bool.self, forKey: .hapticsEnabled) ?? true
        self.shieldsActive = try container.decodeIfPresent(Bool.self, forKey: .shieldsActive) ?? false
        self.blockingReadyOnPhone = try container.decodeIfPresent(Bool.self, forKey: .blockingReadyOnPhone) ?? false
        self.lastErrorMessage = try container.decodeIfPresent(String.self, forKey: .lastErrorMessage)
        self.themeColor = try container.decodeIfPresent(AppThemeColor.self, forKey: .themeColor) ?? .blue
    }

    public var isOngoing: Bool {
        sessionState?.isOngoing == true
    }

    public var isActiveFocus: Bool {
        sessionState == .active
    }

    public var isOnBreak: Bool {
        sessionState == .onBreak
    }

    public var todayGoalFraction: Double {
        guard dailyGoalSeconds > 0 else { return 0 }
        return min(1.0, Double(todayFocusedSeconds) / Double(dailyGoalSeconds))
    }

    public func remainingSeconds(at date: Date) -> Int {
        guard isOngoing, let intervalEndsAt else { return 0 }
        return max(0, Int(ceil(intervalEndsAt.timeIntervalSince(date))))
    }

    public func isStale(at date: Date, threshold: TimeInterval = 3600) -> Bool {
        date.timeIntervalSince(generatedAt) > threshold
    }

    public static func idlePlaceholder(at date: Date = Date()) -> WatchCompanionContext {
        WatchCompanionContext(generatedAt: date)
    }
}

/// Property-list safe Wire codec shared identically by Phone and Watch targets.
public enum WatchConnectivityCodec {
    private static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    public static func encode<T: Encodable>(_ value: T) throws -> Data {
        try makeEncoder().encode(value)
    }

    public static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        try makeDecoder().decode(type, from: data)
    }
}

/// Live connectivity diagnostics surfaced to Settings (iPhone) and Watch status banner.
public struct WatchReachabilitySnapshot: Sendable, Equatable {
    public let isSupported: Bool
    public let isPaired: Bool
    public let isWatchAppInstalled: Bool
    public let isReachable: Bool
    public let activationStateLabel: String
    public let lastContextSyncedAt: Date?
    public let lastCommandProcessedAt: Date?
    public let lastStatusMessage: String?

    public init(
        isSupported: Bool = false,
        isPaired: Bool = false,
        isWatchAppInstalled: Bool = false,
        isReachable: Bool = false,
        activationStateLabel: String = "Inactive",
        lastContextSyncedAt: Date? = nil,
        lastCommandProcessedAt: Date? = nil,
        lastStatusMessage: String? = nil
    ) {
        self.isSupported = isSupported
        self.isPaired = isPaired
        self.isWatchAppInstalled = isWatchAppInstalled
        self.isReachable = isReachable
        self.activationStateLabel = activationStateLabel
        self.lastContextSyncedAt = lastContextSyncedAt
        self.lastCommandProcessedAt = lastCommandProcessedAt
        self.lastStatusMessage = lastStatusMessage
    }

    public static let unsupported = WatchReachabilitySnapshot(
        isSupported: false,
        activationStateLabel: "Not Supported on Device"
    )
}
