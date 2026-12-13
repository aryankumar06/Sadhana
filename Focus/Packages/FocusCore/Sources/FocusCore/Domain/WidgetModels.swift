import Foundation

/// Minimal task summary rendered by Home Screen and Lock Screen widgets without loading SwiftData.
public struct WidgetDisplayTaskSummary: Sendable, Equatable, Codable, Identifiable {
    public let id: UUID
    public let title: String
    public let subjectName: String?
    public let priority: StudyPriority
    public let dueDate: Date?

    public init(
        id: UUID,
        title: String,
        subjectName: String? = nil,
        priority: StudyPriority = .medium,
        dueDate: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.subjectName = subjectName
        self.priority = priority
        self.dueDate = dueDate
    }
}

/// Truthful widget presentation state avoiding negative or frozen countdowns (`TEST_PLAN.md` REL-54).
public enum WidgetEffectiveState: Sendable, Equatable {
    case idle
    case ongoing(isBreak: Bool, endsAt: Date?)
    case intervalElapsed(isBreak: Bool)
    case stale

    public var statusBadgeTitle: String {
        switch self {
        case .idle:
            "Ready"
        case let .ongoing(isBreak, _):
            isBreak ? "On Break" : "Focusing"
        case let .intervalElapsed(isBreak):
            isBreak ? "Break Ended" : "Block Ended"
        case .stale:
            "Needs Sync"
        }
    }

    public var isOngoing: Bool {
        if case .ongoing = self { return true }
        return false
    }
}

/// Shared minimal JSON snapshot written by the app to App Group storage for read-only WidgetKit extensions.
/// Never carries FamilyControls tokens, ManagedSettings objects, or CloudKit metadata.
public struct WidgetDisplaySnapshot: Sendable, Equatable, Codable {
    public static let currentSchemaVersion = 1
    public static let defaultStaleThreshold: TimeInterval = 3600
    public static let maxUpcomingTasks = 3

    public let schemaVersion: Int
    public let generatedAt: Date
    public let sessionID: UUID?
    public let sessionTitle: String?
    public let sessionState: StudySessionState?
    public let sessionMode: StudySessionMode?
    public let intervalStartedAt: Date?
    public let intervalEndsAt: Date?
    public let plannedBlockSeconds: Int
    public let closedSessionFocusedSeconds: Int
    public let baseClosedTodayFocusedSeconds: Int
    public let baseClosedTodayBreakSeconds: Int
    public let dailyGoalSeconds: Int
    public let currentStreakDays: Int
    public let currentSubjectName: String?
    public let upcomingTasks: [WidgetDisplayTaskSummary]
    public let shieldsActive: Bool
    public let showTimerSeconds: Bool
    public let themeColor: AppThemeColor

    public init(
        schemaVersion: Int = WidgetDisplaySnapshot.currentSchemaVersion,
        generatedAt: Date,
        sessionID: UUID? = nil,
        sessionTitle: String? = nil,
        sessionState: StudySessionState? = nil,
        sessionMode: StudySessionMode? = nil,
        intervalStartedAt: Date? = nil,
        intervalEndsAt: Date? = nil,
        plannedBlockSeconds: Int = 0,
        closedSessionFocusedSeconds: Int = 0,
        baseClosedTodayFocusedSeconds: Int = 0,
        baseClosedTodayBreakSeconds: Int = 0,
        dailyGoalSeconds: Int = FocusSettingsDTO.defaultDailyGoalSeconds,
        currentStreakDays: Int = 0,
        currentSubjectName: String? = nil,
        upcomingTasks: [WidgetDisplayTaskSummary] = [],
        shieldsActive: Bool = false,
        showTimerSeconds: Bool = true,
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
        self.plannedBlockSeconds = max(0, plannedBlockSeconds)
        self.closedSessionFocusedSeconds = max(0, closedSessionFocusedSeconds)
        self.baseClosedTodayFocusedSeconds = max(0, baseClosedTodayFocusedSeconds)
        self.baseClosedTodayBreakSeconds = max(0, baseClosedTodayBreakSeconds)
        self.dailyGoalSeconds = max(900, dailyGoalSeconds)
        self.currentStreakDays = max(0, currentStreakDays)
        self.currentSubjectName = currentSubjectName
        self.upcomingTasks = Array(upcomingTasks.prefix(Self.maxUpcomingTasks))
        self.shieldsActive = shieldsActive
        self.showTimerSeconds = showTimerSeconds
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
        self.plannedBlockSeconds = try container.decodeIfPresent(Int.self, forKey: .plannedBlockSeconds) ?? 0
        self.closedSessionFocusedSeconds = try container.decodeIfPresent(Int.self, forKey: .closedSessionFocusedSeconds) ?? 0
        self.baseClosedTodayFocusedSeconds = try container.decodeIfPresent(Int.self, forKey: .baseClosedTodayFocusedSeconds) ?? 0
        self.baseClosedTodayBreakSeconds = try container.decodeIfPresent(Int.self, forKey: .baseClosedTodayBreakSeconds) ?? 0
        self.dailyGoalSeconds = try container.decodeIfPresent(Int.self, forKey: .dailyGoalSeconds) ?? FocusSettingsDTO.defaultDailyGoalSeconds
        self.currentStreakDays = try container.decodeIfPresent(Int.self, forKey: .currentStreakDays) ?? 0
        self.currentSubjectName = try container.decodeIfPresent(String.self, forKey: .currentSubjectName)
        self.upcomingTasks = try container.decodeIfPresent([WidgetDisplayTaskSummary].self, forKey: .upcomingTasks) ?? []
        self.shieldsActive = try container.decodeIfPresent(Bool.self, forKey: .shieldsActive) ?? false
        self.showTimerSeconds = try container.decodeIfPresent(Bool.self, forKey: .showTimerSeconds) ?? true
        self.themeColor = try container.decodeIfPresent(AppThemeColor.self, forKey: .themeColor) ?? .blue
    }

    public func isStale(at date: Date, threshold: TimeInterval = WidgetDisplaySnapshot.defaultStaleThreshold) -> Bool {
        if schemaVersion > Self.currentSchemaVersion {
            return true
        }
        return date.timeIntervalSince(generatedAt) > threshold
    }

    /// Evaluates truthful state at `date`, expiring active timers at `intervalEndsAt` rather than showing negative time.
    public func effectiveState(at date: Date, staleThreshold: TimeInterval = WidgetDisplaySnapshot.defaultStaleThreshold) -> WidgetEffectiveState {
        if sessionState == .active || sessionState == .onBreak {
            let isBreak = sessionState == .onBreak
            if let intervalEndsAt, date >= intervalEndsAt {
                return .intervalElapsed(isBreak: isBreak)
            }
            if isStale(at: date, threshold: staleThreshold) {
                return .stale
            }
            return .ongoing(isBreak: isBreak, endsAt: intervalEndsAt)
        }
        if isStale(at: date, threshold: staleThreshold) {
            return .stale
        }
        return .idle
    }

    public func remainingSeconds(at date: Date) -> Int {
        guard case let .ongoing(_, endsAt) = effectiveState(at: date),
              let endsAt else {
            return 0
        }
        return max(0, Int(ceil(endsAt.timeIntervalSince(date))))
    }

    /// Computes today's focused seconds up to `date`, capped cleanly at `intervalEndsAt` / `plannedBlockSeconds`.
    /// Never folds break duration into focused time.
    public func todayFocusedSeconds(at date: Date) -> Int {
        guard sessionState == .active,
              let intervalStartedAt else {
            return baseClosedTodayFocusedSeconds
        }
        let effectiveEnd = intervalEndsAt.map { min(date, $0) } ?? date
        let openElapsed = max(0, Int(effectiveEnd.timeIntervalSince(intervalStartedAt)))
        let capped = plannedBlockSeconds > 0 ? min(openElapsed, plannedBlockSeconds) : openElapsed
        return baseClosedTodayFocusedSeconds + capped
    }

    public func todayGoalFraction(at date: Date) -> Double {
        guard dailyGoalSeconds > 0 else { return 0 }
        return min(1.0, Double(todayFocusedSeconds(at: date)) / Double(dailyGoalSeconds))
    }

    /// Timeline entry dates aligned with WidgetKit refresh budgets (state transitions, never 1-second polling).
    public func timelineBoundaryDates(
        from now: Date,
        staleThreshold: TimeInterval = WidgetDisplaySnapshot.defaultStaleThreshold
    ) -> [Date] {
        var dates: [Date] = [now]

        if (sessionState == .active || sessionState == .onBreak),
           let endsAt = intervalEndsAt,
           endsAt > now {
            dates.append(endsAt)
        }

        let staleDate = generatedAt.addingTimeInterval(staleThreshold)
        if staleDate > now {
            dates.append(staleDate)
        }

        return Array(Set(dates)).sorted()
    }

    public func nextReloadDate(
        from now: Date,
        idleInterval: TimeInterval = 30 * 60
    ) -> Date {
        if let endsAt = intervalEndsAt,
           (sessionState == .active || sessionState == .onBreak),
           endsAt > now {
            return endsAt.addingTimeInterval(2)
        }
        return now.addingTimeInterval(max(900, idleInterval))
    }

    public static func fromDashboardSnapshot(
        _ snapshot: StudyDashboardSnapshot,
        settings: FocusSettingsDTO,
        shieldsActive: Bool,
        at now: Date = Date()
    ) -> WidgetDisplaySnapshot {
        let subjectsByID = Dictionary(uniqueKeysWithValues: snapshot.subjectProgress.map { ($0.subject.id, $0.subject.name) })
        let active = snapshot.activeSession
        let openFocusDelta = StudyAnalyticsCalculator.liveOpenFocusDelta(activeSession: active, at: now)
        let openBreakDelta = StudyAnalyticsCalculator.liveOpenBreakDelta(activeSession: active, at: now)

        let baseTodayFocus = max(0, snapshot.todayFocusedSeconds - openFocusDelta)
        let baseTodayBreak = max(0, snapshot.todayBreakSeconds - openBreakDelta)
        let activeSubjectName = active?.subjectID.flatMap { subjectsByID[$0] }

        let taskSummaries = snapshot.priorityTasks
            .prefix(Self.maxUpcomingTasks)
            .map { task in
                WidgetDisplayTaskSummary(
                    id: task.id,
                    title: task.title,
                    subjectName: task.subjectID.flatMap { subjectsByID[$0] },
                    priority: task.priority,
                    dueDate: task.dueDate
                )
            }

        return WidgetDisplaySnapshot(
            generatedAt: now,
            sessionID: active?.id,
            sessionTitle: active?.title,
            sessionState: active?.state,
            sessionMode: active?.mode,
            intervalStartedAt: active?.currentIntervalStartedAt,
            intervalEndsAt: active?.currentIntervalEndsAt,
            plannedBlockSeconds: active?.plannedBlockSeconds ?? 0,
            closedSessionFocusedSeconds: active?.focusedSeconds ?? 0,
            baseClosedTodayFocusedSeconds: baseTodayFocus,
            baseClosedTodayBreakSeconds: baseTodayBreak,
            dailyGoalSeconds: settings.dailyFocusGoalSeconds,
            currentStreakDays: snapshot.streak.currentStudyStreakDays,
            currentSubjectName: activeSubjectName,
            upcomingTasks: taskSummaries,
            shieldsActive: shieldsActive,
            showTimerSeconds: settings.showTimerSeconds,
            themeColor: settings.themeColor
        )
    }

    public static func fromWatchContext(
        _ context: WatchCompanionContext,
        existingTasks: [WidgetDisplayTaskSummary] = []
    ) -> WidgetDisplaySnapshot {
        let now = context.generatedAt
        let isOpenFocus = context.sessionState == .active
        let openFocusDelta = isOpenFocus ? context.focusedSecondsInSession : 0
        let baseTodayFocus = max(0, context.todayFocusedSeconds - openFocusDelta)

        return WidgetDisplaySnapshot(
            generatedAt: now,
            sessionID: context.sessionID,
            sessionTitle: context.sessionTitle,
            sessionState: context.sessionState,
            sessionMode: context.sessionMode,
            intervalStartedAt: context.intervalStartedAt,
            intervalEndsAt: context.intervalEndsAt,
            plannedBlockSeconds: {
                if let start = context.intervalStartedAt, let end = context.intervalEndsAt {
                    return max(0, Int(end.timeIntervalSince(start)))
                }
                return context.defaultSessionMinutes * 60
            }(),
            closedSessionFocusedSeconds: 0,
            baseClosedTodayFocusedSeconds: baseTodayFocus,
            baseClosedTodayBreakSeconds: context.todayBreakSeconds,
            dailyGoalSeconds: context.dailyGoalSeconds,
            currentStreakDays: context.currentStreakDays,
            currentSubjectName: nil,
            upcomingTasks: existingTasks,
            shieldsActive: context.shieldsActive,
            showTimerSeconds: true,
            themeColor: context.themeColor
        )
    }

    public static func empty(at date: Date = Date()) -> WidgetDisplaySnapshot {
        WidgetDisplaySnapshot(generatedAt: date)
    }

    public static func placeholder(at date: Date = Date()) -> WidgetDisplaySnapshot {
        WidgetDisplaySnapshot(
            generatedAt: date,
            sessionID: DeterministicUUID.v5(namespace: DeterministicUUID.focusNamespace, name: "widget-placeholder"),
            sessionTitle: "Operating Systems",
            sessionState: .active,
            sessionMode: .deepStudy,
            intervalStartedAt: date.addingTimeInterval(-25 * 60),
            intervalEndsAt: date.addingTimeInterval(65 * 60),
            plannedBlockSeconds: 90 * 60,
            closedSessionFocusedSeconds: 0,
            baseClosedTodayFocusedSeconds: 75 * 60,
            baseClosedTodayBreakSeconds: 15 * 60,
            dailyGoalSeconds: FocusSettingsDTO.defaultDailyGoalSeconds,
            currentStreakDays: 3,
            currentSubjectName: "Operating Systems",
            upcomingTasks: [
                WidgetDisplayTaskSummary(id: UUID(), title: "Revise Process Scheduling", subjectName: "OS", priority: .high),
                WidgetDisplayTaskSummary(id: UUID(), title: "Longest Substring Without Repeating Characters", subjectName: "DSA", priority: .medium),
            ],
            shieldsActive: true,
            showTimerSeconds: true
        )
    }
}
