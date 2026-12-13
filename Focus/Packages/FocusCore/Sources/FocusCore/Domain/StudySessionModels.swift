import Foundation

/// Explicit study mode determining defaults, analytics attribution, and UI context.
public enum StudySessionMode: String, Sendable, Equatable, Codable, CaseIterable, Identifiable {
    case pomodoro = "pomodoro"
    case deepStudy = "deep_study"
    case lecture = "lecture"
    case dsaPractice = "dsa_practice"
    case revision = "revision"
    case custom = "custom"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .pomodoro: "Pomodoro"
        case .deepStudy: "Deep Study"
        case .lecture: "Lecture"
        case .dsaPractice: "DSA Practice"
        case .revision: "Revision"
        case .custom: "Custom"
        }
    }

    public var symbolName: String {
        switch self {
        case .pomodoro: "timer"
        case .deepStudy: "brain.head.profile"
        case .lecture: "play.rectangle.fill"
        case .dsaPractice: "chevron.left.forwardslash.chevron.right"
        case .revision: "arrow.triangle.2.circlepath"
        case .custom: "slider.horizontal.3"
        }
    }

    public var defaultBlockMinutes: Int {
        switch self {
        case .pomodoro: 25
        case .deepStudy: 90
        case .lecture: 90
        case .dsaPractice: 60
        case .revision: 45
        case .custom: 25
        }
    }

    public var defaultBreakMinutes: Int {
        switch self {
        case .pomodoro: 5
        default: 15
        }
    }

    public var defaultTargetCycles: Int {
        switch self {
        case .pomodoro: 4
        default: 1
        }
    }
}

/// Explicit state machine lifecycle for a Focus study session.
public enum StudySessionState: String, Sendable, Equatable, Codable, CaseIterable {
    case starting
    case active
    case onBreak = "break"
    case completed
    case cancelled
    case interrupted
    case failed

    public var isOngoing: Bool {
        switch self {
        case .starting, .active, .onBreak:
            true
        case .completed, .cancelled, .interrupted, .failed:
            false
        }
    }

    public var isTerminal: Bool {
        !isOngoing
    }

    public var displayName: String {
        switch self {
        case .starting: "Starting"
        case .active: "Focusing"
        case .onBreak: "On Break"
        case .completed: "Completed"
        case .cancelled: "Cancelled"
        case .interrupted: "Interrupted"
        case .failed: "Failed"
        }
    }
}

/// Originating trigger for the session.
public enum StudySessionSource: String, Sendable, Equatable, Codable, CaseIterable {
    case iphone
    case watch
    case schedule
}

/// Break enforcement policy controlling only the session shield store.
/// Scheduled and manual shields are never cleared when starting a break.
public enum BreakShieldPolicy: String, Sendable, Equatable, Codable, CaseIterable, Identifiable {
    case liftSessionShields = "lift_session_shields"
    case keepSessionShields = "keep_session_shields"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .liftSessionShields: "Allow Apps During Break"
        case .keepSessionShields: "Keep Session Apps Blocked"
        }
    }
}

/// Independent ManagedSettings store scopes so Focus never clears an overlapping schedule or manual PoC shield.
public enum EnforcementScope: Hashable, Sendable, Codable {
    case manualPoC
    case studySession
    case schedule(UUID)

    public var storeName: String {
        switch self {
        case .manualPoC:
            "focus.manual.poc"
        case .studySession:
            "focus.study.session"
        case let .schedule(id):
            "focus.schedule.\(id.uuidString.lowercased())"
        }
    }
}

/// Kind of recorded interval inside a study session.
public enum SessionIntervalKind: String, Sendable, Equatable, Codable {
    case focus
    case breakTime = "break"
}

/// Timestamped interval recorded inside `StudySessionDTO` so focus time and break time never blur.
public struct SessionInterval: Sendable, Equatable, Codable, Identifiable {
    public let id: UUID
    public let kind: SessionIntervalKind
    public let startedAt: Date
    public let endedAt: Date?
    public let plannedDurationSeconds: Int

    public init(
        id: UUID = UUID(),
        kind: SessionIntervalKind,
        startedAt: Date,
        endedAt: Date? = nil,
        plannedDurationSeconds: Int
    ) {
        self.id = id
        self.kind = kind
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.plannedDurationSeconds = max(0, plannedDurationSeconds)
    }

    public func closed(at endDate: Date) -> SessionInterval {
        SessionInterval(
            id: id,
            kind: kind,
            startedAt: startedAt,
            endedAt: max(startedAt, endDate),
            plannedDurationSeconds: plannedDurationSeconds
        )
    }

    public var durationSeconds: Int {
        guard let endedAt else { return 0 }
        return max(0, Int(endedAt.timeIntervalSince(startedAt)))
    }
}

/// Preserved study session DTO synchronized locally via SwiftData.
public struct StudySessionDTO: Sendable, Equatable, Codable, Identifiable {
    public let id: UUID
    public var title: String
    public var mode: StudySessionMode
    public var state: StudySessionState
    public var startedAt: Date
    public var endedAt: Date?
    public var plannedBlockSeconds: Int
    public var plannedBreakSeconds: Int
    public var plannedFocusSeconds: Int
    public var targetCycles: Int
    public var completedCycles: Int
    public var currentIntervalStartedAt: Date?
    public var currentIntervalEndsAt: Date?
    public var focusedSeconds: Int
    public var breakSeconds: Int
    public var intervals: [SessionInterval]
    public var blockDistractions: Bool
    public var breakShieldPolicy: BreakShieldPolicy
    public var source: StudySessionSource
    public var subjectID: UUID?
    public var lectureID: UUID?
    public var dsaProblemID: UUID?
    public var studyTaskID: UUID?
    public var failureReason: String?
    public var metadata: RecordMetadata

    public init(
        id: UUID = UUID(),
        title: String = "",
        mode: StudySessionMode,
        state: StudySessionState,
        startedAt: Date,
        endedAt: Date? = nil,
        plannedBlockSeconds: Int,
        plannedBreakSeconds: Int,
        plannedFocusSeconds: Int,
        targetCycles: Int = 1,
        completedCycles: Int = 0,
        currentIntervalStartedAt: Date? = nil,
        currentIntervalEndsAt: Date? = nil,
        focusedSeconds: Int = 0,
        breakSeconds: Int = 0,
        intervals: [SessionInterval] = [],
        blockDistractions: Bool = true,
        breakShieldPolicy: BreakShieldPolicy = .liftSessionShields,
        source: StudySessionSource = .iphone,
        subjectID: UUID? = nil,
        lectureID: UUID? = nil,
        dsaProblemID: UUID? = nil,
        studyTaskID: UUID? = nil,
        failureReason: String? = nil,
        metadata: RecordMetadata
    ) {
        self.id = id
        self.title = title
        self.mode = mode
        self.state = state
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.plannedBlockSeconds = max(60, plannedBlockSeconds)
        self.plannedBreakSeconds = max(0, plannedBreakSeconds)
        self.plannedFocusSeconds = max(60, plannedFocusSeconds)
        self.targetCycles = max(1, targetCycles)
        self.completedCycles = max(0, completedCycles)
        self.currentIntervalStartedAt = currentIntervalStartedAt
        self.currentIntervalEndsAt = currentIntervalEndsAt
        self.focusedSeconds = max(0, focusedSeconds)
        self.breakSeconds = max(0, breakSeconds)
        self.intervals = intervals
        self.blockDistractions = blockDistractions
        self.breakShieldPolicy = breakShieldPolicy
        self.source = source
        self.subjectID = subjectID
        self.lectureID = lectureID
        self.dsaProblemID = dsaProblemID
        self.studyTaskID = studyTaskID
        self.failureReason = failureReason
        self.metadata = metadata
    }

    /// Live focused seconds including elapsed open focus interval (strictly separated from break & planned time).
    public func liveFocusedSeconds(at date: Date) -> Int {
        guard state == .active,
              let intervalStart = currentIntervalStartedAt else {
            return focusedSeconds
        }
        let openElapsed = max(0, Int(date.timeIntervalSince(intervalStart)))
        let cappedElapsed = min(openElapsed, plannedBlockSeconds)
        return focusedSeconds + cappedElapsed
    }

    /// Live break seconds including elapsed open break interval.
    public func liveBreakSeconds(at date: Date) -> Int {
        guard state == .onBreak,
              let intervalStart = currentIntervalStartedAt else {
            return breakSeconds
        }
        let openElapsed = max(0, Int(date.timeIntervalSince(intervalStart)))
        let cappedElapsed = plannedBreakSeconds > 0 ? min(openElapsed, plannedBreakSeconds) : openElapsed
        return breakSeconds + cappedElapsed
    }

    public func remainingIntervalSeconds(at date: Date) -> Int {
        guard let currentIntervalEndsAt, state == .active || state == .onBreak else {
            return 0
        }
        return max(0, Int(ceil(currentIntervalEndsAt.timeIntervalSince(date))))
    }
}

/// App-wide appearance override persisted locally and via FocusSettings.
public enum AppAppearanceMode: String, Sendable, Equatable, Codable, CaseIterable, Identifiable {
    case system
    case light
    case dark

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    public static func fromRaw(_ rawValue: String) -> Self {
        Self(rawValue: rawValue) ?? .system
    }
}

/// App-wide accent theme color stored across iCloud Settings & local defaults.
public enum AppThemeColor: String, Sendable, Equatable, Codable, CaseIterable, Identifiable {
    case saffron
    case blue
    case indigo
    case teal
    case green
    case orange
    case rose

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .saffron: "Saffron"
        case .blue: "Ocean Blue"
        case .indigo: "Indigo"
        case .teal: "Teal"
        case .green: "Forest"
        case .orange: "Amber"
        case .rose: "Rose"
        }
    }

    public static func fromRaw(_ rawValue: String) -> Self {
        Self(rawValue: rawValue) ?? .blue
    }
}

/// App-wide readable text scale layered atop SwiftUI's Dynamic Type system.
public enum AppFontScale: String, Sendable, Equatable, Codable, CaseIterable, Identifiable {
    case compact
    case standard
    case large
    case extraLarge

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .compact: "Compact"
        case .standard: "Default"
        case .large: "Large"
        case .extraLarge: "Extra Large"
        }
    }

    public var sampleSubtitle: String {
        switch self {
        case .compact: "Tighter density for Kanban & tables"
        case .standard: "Matches your iOS text size setting"
        case .large: "Easier long-session note reading"
        case .extraLarge: "High-visibility study dashboards"
        }
    }

    public static func fromRaw(_ rawValue: String) -> Self {
        Self(rawValue: rawValue) ?? .standard
    }
}

/// Owner-selectable spaced repetition schedule for DSA revisions.
public enum DSARevisionPreset: String, Sendable, Equatable, Codable, CaseIterable, Identifiable {
    case standard
    case intensive
    case relaxed

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .standard: "Standard (1·3·7·14·30d)"
        case .intensive: "Interview Sprint (1·2·5·10·21d)"
        case .relaxed: "Long-Term (2·7·14·30d)"
        }
    }

    public var intervals: [Int] {
        switch self {
        case .standard: [1, 3, 7, 14, 30]
        case .intensive: [1, 2, 5, 10, 21]
        case .relaxed: [2, 7, 14, 30]
        }
    }

    public static func fromRaw(_ rawValue: String) -> Self {
        Self(rawValue: rawValue) ?? .standard
    }
}

/// Singleton owner settings synced locally without relying on `@Attribute(.unique)`.
public struct FocusSettingsDTO: Sendable, Equatable, Codable, Identifiable {
    public static let singletonID = DeterministicUUID.v5(
        namespace: DeterministicUUID.focusNamespace,
        name: "focus-settings-singleton"
    )
    public static let defaultDailyGoalSeconds = 6 * 3600

    public let id: UUID
    public var dailyFocusGoalSeconds: Int
    public var defaultSessionMinutes: Int
    public var defaultBreakMinutes: Int
    public var breakShieldPolicy: BreakShieldPolicy
    public var strictMode: Bool
    public var notificationsEnabled: Bool
    public var calendarDayResetHour: Int
    public var appearanceMode: AppAppearanceMode
    public var themeColor: AppThemeColor
    public var fontScale: AppFontScale
    public var showTimerSeconds: Bool
    public var hapticsEnabled: Bool
    public var autoBlockOnFocusStart: Bool
    public var revisionPreset: DSARevisionPreset
    public var metadata: RecordMetadata

    public init(
        id: UUID = FocusSettingsDTO.singletonID,
        dailyFocusGoalSeconds: Int = FocusSettingsDTO.defaultDailyGoalSeconds,
        defaultSessionMinutes: Int = 90,
        defaultBreakMinutes: Int = 15,
        breakShieldPolicy: BreakShieldPolicy = .liftSessionShields,
        strictMode: Bool = false,
        notificationsEnabled: Bool = true,
        calendarDayResetHour: Int = 0,
        appearanceMode: AppAppearanceMode = .system,
        themeColor: AppThemeColor = .blue,
        fontScale: AppFontScale = .standard,
        showTimerSeconds: Bool = true,
        hapticsEnabled: Bool = true,
        autoBlockOnFocusStart: Bool = false,
        revisionPreset: DSARevisionPreset = .standard,
        metadata: RecordMetadata
    ) {
        self.id = id
        self.dailyFocusGoalSeconds = max(900, dailyFocusGoalSeconds)
        self.defaultSessionMinutes = max(5, defaultSessionMinutes)
        self.defaultBreakMinutes = max(0, defaultBreakMinutes)
        self.breakShieldPolicy = breakShieldPolicy
        self.strictMode = strictMode
        self.notificationsEnabled = notificationsEnabled
        self.calendarDayResetHour = min(23, max(0, calendarDayResetHour))
        self.appearanceMode = appearanceMode
        self.themeColor = themeColor
        self.fontScale = fontScale
        self.showTimerSeconds = showTimerSeconds
        self.hapticsEnabled = hapticsEnabled
        self.autoBlockOnFocusStart = autoBlockOnFocusStart
        self.revisionPreset = revisionPreset
        self.metadata = metadata
    }
}

/// Recurring DeviceActivity blocking window configured by the owner.
public struct FocusScheduleDTO: Sendable, Equatable, Codable, Identifiable {
    public static let allWeekdaysMask = 0b1111111

    public let id: UUID
    public var title: String
    public var mode: StudySessionMode
    public var startHour: Int
    public var startMinute: Int
    public var endHour: Int
    public var endMinute: Int
    public var weekdaysMask: Int
    public var isEnabled: Bool
    public var subjectID: UUID?
    public var lectureID: UUID?
    public var dsaProblemID: UUID?
    public var metadata: RecordMetadata

    public init(
        id: UUID = UUID(),
        title: String,
        mode: StudySessionMode = .deepStudy,
        startHour: Int,
        startMinute: Int,
        endHour: Int,
        endMinute: Int,
        weekdaysMask: Int = FocusScheduleDTO.allWeekdaysMask,
        isEnabled: Bool = true,
        subjectID: UUID? = nil,
        lectureID: UUID? = nil,
        dsaProblemID: UUID? = nil,
        metadata: RecordMetadata
    ) {
        self.id = id
        self.title = title
        self.mode = mode
        self.startHour = min(23, max(0, startHour))
        self.startMinute = min(59, max(0, startMinute))
        self.endHour = min(23, max(0, endHour))
        self.endMinute = min(59, max(0, endMinute))
        self.weekdaysMask = weekdaysMask & FocusScheduleDTO.allWeekdaysMask
        self.isEnabled = isEnabled
        self.subjectID = subjectID
        self.lectureID = lectureID
        self.dsaProblemID = dsaProblemID
        self.metadata = metadata
    }
}

/// Explicit progress event classification separating focus blocks from breaks, lecture progress, and DSA time.
public enum ProgressEventKind: String, Sendable, Equatable, Codable {
    case focusBlockCompleted = "focus_block_completed"
    case breakBlockCompleted = "break_block_completed"
    case sessionCompleted = "session_completed"
    case sessionCancelled = "session_cancelled"
    case sessionInterrupted = "session_interrupted"
}

/// Append-only persisted metric event for accurate daily totals and analytics without double-counting.
public struct ProgressEventDTO: Sendable, Equatable, Codable, Identifiable {
    public let id: UUID
    public var kind: ProgressEventKind
    public var occurredAt: Date
    public var calendarDayKey: String
    public var durationSeconds: Int
    public var mode: StudySessionMode?
    public var sessionID: UUID?
    public var subjectID: UUID?
    public var lectureID: UUID?
    public var dsaProblemID: UUID?
    public var studyTaskID: UUID?
    public var metadata: RecordMetadata

    public init(
        id: UUID,
        kind: ProgressEventKind,
        occurredAt: Date,
        calendarDayKey: String,
        durationSeconds: Int,
        mode: StudySessionMode? = nil,
        sessionID: UUID? = nil,
        subjectID: UUID? = nil,
        lectureID: UUID? = nil,
        dsaProblemID: UUID? = nil,
        studyTaskID: UUID? = nil,
        metadata: RecordMetadata
    ) {
        self.id = id
        self.kind = kind
        self.occurredAt = occurredAt
        self.calendarDayKey = calendarDayKey
        self.durationSeconds = max(0, durationSeconds)
        self.mode = mode
        self.sessionID = sessionID
        self.subjectID = subjectID
        self.lectureID = lectureID
        self.dsaProblemID = dsaProblemID
        self.studyTaskID = studyTaskID
        self.metadata = metadata
    }
}

/// Input parameters for initiating a study session.
public struct StartStudySessionInput: Sendable, Equatable {
    public var title: String
    public var mode: StudySessionMode
    public var blockMinutes: Int
    public var breakMinutes: Int
    public var targetCycles: Int
    public var blockDistractions: Bool
    public var breakShieldPolicy: BreakShieldPolicy
    public var source: StudySessionSource
    public var subjectID: UUID?
    public var lectureID: UUID?
    public var dsaProblemID: UUID?
    public var studyTaskID: UUID?

    public init(
        title: String = "",
        mode: StudySessionMode,
        blockMinutes: Int,
        breakMinutes: Int = 15,
        targetCycles: Int = 1,
        blockDistractions: Bool = true,
        breakShieldPolicy: BreakShieldPolicy = .liftSessionShields,
        source: StudySessionSource = .iphone,
        subjectID: UUID? = nil,
        lectureID: UUID? = nil,
        dsaProblemID: UUID? = nil,
        studyTaskID: UUID? = nil
    ) {
        self.title = title
        self.mode = mode
        self.blockMinutes = blockMinutes
        self.breakMinutes = breakMinutes
        self.targetCycles = max(1, targetCycles)
        self.blockDistractions = blockDistractions
        self.breakShieldPolicy = breakShieldPolicy
        self.source = source
        self.subjectID = subjectID
        self.lectureID = lectureID
        self.dsaProblemID = dsaProblemID
        self.studyTaskID = studyTaskID
    }
}

public struct CreateFocusScheduleInput: Sendable, Equatable {
    public var title: String
    public var mode: StudySessionMode
    public var startHour: Int
    public var startMinute: Int
    public var endHour: Int
    public var endMinute: Int
    public var weekdaysMask: Int
    public var isEnabled: Bool
    public var subjectID: UUID?
    public var lectureID: UUID?
    public var dsaProblemID: UUID?

    public init(
        title: String,
        mode: StudySessionMode = .deepStudy,
        startHour: Int,
        startMinute: Int,
        endHour: Int,
        endMinute: Int,
        weekdaysMask: Int = FocusScheduleDTO.allWeekdaysMask,
        isEnabled: Bool = true,
        subjectID: UUID? = nil,
        lectureID: UUID? = nil,
        dsaProblemID: UUID? = nil
    ) {
        self.title = title
        self.mode = mode
        self.startHour = startHour
        self.startMinute = startMinute
        self.endHour = endHour
        self.endMinute = endMinute
        self.weekdaysMask = weekdaysMask
        self.isEnabled = isEnabled
        self.subjectID = subjectID
        self.lectureID = lectureID
        self.dsaProblemID = dsaProblemID
    }
}

public struct UpdateFocusScheduleInput: Sendable, Equatable {
    public var id: UUID
    public var title: String
    public var mode: StudySessionMode
    public var startHour: Int
    public var startMinute: Int
    public var endHour: Int
    public var endMinute: Int
    public var weekdaysMask: Int
    public var isEnabled: Bool
    public var subjectID: UUID?
    public var lectureID: UUID?
    public var dsaProblemID: UUID?

    public init(
        id: UUID,
        title: String,
        mode: StudySessionMode,
        startHour: Int,
        startMinute: Int,
        endHour: Int,
        endMinute: Int,
        weekdaysMask: Int,
        isEnabled: Bool,
        subjectID: UUID? = nil,
        lectureID: UUID? = nil,
        dsaProblemID: UUID? = nil
    ) {
        self.id = id
        self.title = title
        self.mode = mode
        self.startHour = startHour
        self.startMinute = startMinute
        self.endHour = endHour
        self.endMinute = endMinute
        self.weekdaysMask = weekdaysMask
        self.isEnabled = isEnabled
        self.subjectID = subjectID
        self.lectureID = lectureID
        self.dsaProblemID = dsaProblemID
    }
}

/// Terminal disposition requested by the user or reconciliation engine.
public enum SessionCompletionKind: String, Sendable, Equatable {
    case completed
    case cancelled
    case interrupted
}

/// Snapshot returned after session engine state transitions or reconciliation.
public struct SessionEngineSnapshot: Sendable, Equatable {
    public let activeSession: StudySessionDTO?
    public let authorizationState: AuthorizationState
    public let hasSessionShields: Bool
    public let activeScheduleIDs: [UUID]
    public let warningMessage: String?

    public init(
        activeSession: StudySessionDTO?,
        authorizationState: AuthorizationState,
        hasSessionShields: Bool,
        activeScheduleIDs: [UUID],
        warningMessage: String? = nil
    ) {
        self.activeSession = activeSession
        self.authorizationState = authorizationState
        self.hasSessionShields = hasSessionShields
        self.activeScheduleIDs = activeScheduleIDs
        self.warningMessage = warningMessage
    }
}

/// Typed errors raised by the Study Session Engine.
public enum StudySessionError: Error, Sendable, Equatable, LocalizedError {
    case activeSessionAlreadyExists
    case noActiveSession
    case invalidDurationMinutes
    case invalidTargetCycles
    case mutuallyExclusiveLinks
    case invalidTransition(from: StudySessionState, to: StudySessionState)
    case authorizationRequired(AuthorizationState)
    case emptyAppSelection
    case enforcementFailed(String)
    case invalidScheduleTitle
    case invalidScheduleWeekdays
    case invalidScheduleTimeWindow
    case scheduleLimitExceeded(max: Int)
    case persistenceFailed(String)

    public var errorDescription: String? {
        switch self {
        case .activeSessionAlreadyExists:
            "End or cancel your current focus session before starting another."
        case .noActiveSession:
            "There is no active focus session."
        case .invalidDurationMinutes:
            "Study block duration must be at least 1 minute."
        case .invalidTargetCycles:
            "Study cycles must be at least 1."
        case .mutuallyExclusiveLinks:
            "A focus session can link to either a lecture or a DSA problem, not both."
        case let .invalidTransition(from, to):
            "Cannot transition session from \(from.displayName) to \(to.displayName)."
        case .authorizationRequired:
            "Screen Time authorization is required to block apps during this session."
        case .emptyAppSelection:
            "Select at least one distracting app, category, or website in Blocking Setup first."
        case let .enforcementFailed(detail):
            "Could not apply app restrictions: \(detail)"
        case .invalidScheduleTitle:
            "Schedule title cannot be empty."
        case .invalidScheduleWeekdays:
            "Choose at least one weekday for the schedule."
        case .invalidScheduleTimeWindow:
            "Schedule start and end times cannot be identical."
        case let .scheduleLimitExceeded(max):
            "At most \(max) enabled schedules can run concurrently due to Apple DeviceActivity limits."
        case let .persistenceFailed(detail):
            "Session storage failed: \(detail)"
        }
    }
}
