import Foundation

/// SwiftData / local persistence boundary for StudySession, FocusSettings, FocusSchedule, and ProgressEvent.
public protocol StudySessionRepository: Sendable {
    func fetchActiveSession() async throws -> StudySessionDTO?
    func fetchSession(id: UUID) async throws -> StudySessionDTO?
    func fetchRecentSessions(limit: Int) async throws -> [StudySessionDTO]
    func saveSession(_ session: StudySessionDTO) async throws -> StudySessionDTO

    func fetchSettings() async throws -> FocusSettingsDTO
    func updateSettings(_ settings: FocusSettingsDTO) async throws -> FocusSettingsDTO

    func fetchSchedules(includeDisabled: Bool) async throws -> [FocusScheduleDTO]
    func createSchedule(_ input: CreateFocusScheduleInput) async throws -> FocusScheduleDTO
    func updateSchedule(_ input: UpdateFocusScheduleInput) async throws -> FocusScheduleDTO
    func deleteSchedule(id: UUID) async throws

    func recordProgressEvent(_ event: ProgressEventDTO) async throws -> ProgressEventDTO
    func fetchProgressEvents(calendarDayKey: String) async throws -> [ProgressEventDTO]
    func fetchProgressEvents(sinceDayKey: String?) async throws -> [ProgressEventDTO]
    func fetchSessions(since: Date?) async throws -> [StudySessionDTO]
    func fetchTotalFocusedSeconds(calendarDayKey: String) async throws -> Int
    func fetchTotalBreakSeconds(calendarDayKey: String) async throws -> Int
}

/// Manages independent named ManagedSettings stores so session and schedule shields never clobber one another.
public protocol ScopedShieldEnforcing: Sendable {
    func applyShields(scope: EnforcementScope) async throws
    func clearShields(scope: EnforcementScope) async throws
    func hasActiveShields(scope: EnforcementScope) async -> Bool
}

/// Synchronizes owner-configured schedules with system DeviceActivity monitoring and shared App Group metadata.
public protocol DeviceActivityScheduleMonitoring: Sendable {
    func syncSchedules(_ schedules: [FocusScheduleDTO]) async throws
}

/// Schedules or cancels local notifications without throwing on user notification denial.
public protocol StudyNotificationScheduling: Sendable {
    func scheduleIntervalEndNotification(
        sessionID: UUID,
        mode: StudySessionMode,
        isBreak: Bool,
        endsAt: Date
    ) async
    func cancelNotifications(sessionID: UUID) async
}

/// Schedules or cancels local reminder notifications for timed study tasks.
public protocol TaskNotificationScheduling: Sendable {
    func scheduleTaskReminder(
        taskID: UUID,
        title: String,
        startsAt: Date,
        leadMinutes: Int
    ) async
    func cancelTaskReminder(taskID: UUID) async
}

/// Pure fire-date calculation for pre-study task reminders (default: 20 minutes before start).
public enum TaskReminderCalculator {
    public static let defaultLeadMinutes = 20

    public struct ScheduledReminder: Sendable, Equatable {
        public let fireDate: Date
        public let isImmediateSoonAlert: Bool

        public init(fireDate: Date, isImmediateSoonAlert: Bool) {
            self.fireDate = fireDate
            self.isImmediateSoonAlert = isImmediateSoonAlert
        }
    }

    public static func computeReminder(
        startsAt: Date,
        leadMinutes: Int = defaultLeadMinutes,
        now: Date
    ) -> ScheduledReminder? {
        guard startsAt > now else { return nil }
        let clampedLead = max(1, leadMinutes)
        let idealFire = startsAt.addingTimeInterval(-Double(clampedLead * 60))
        if idealFire > now.addingTimeInterval(2) {
            return ScheduledReminder(fireDate: idealFire, isImmediateSoonAlert: false)
        }
        return ScheduledReminder(fireDate: now.addingTimeInterval(3), isImmediateSoonAlert: true)
    }
}

/// Pure backlog carryover and date-matching rules so unfinished planned tasks move automatically to Today.
public enum TaskBacklogEvaluator {
    public static func isBacklog(
        _ task: StudyTaskDTO,
        asOf now: Date,
        calendar: Calendar = .current
    ) -> Bool {
        guard !task.isCompleted, !task.metadata.isDeleted, let dueDate = task.dueDate else {
            return false
        }
        return calendar.startOfDay(for: dueDate) < calendar.startOfDay(for: now)
    }

    public static func backlogDaysOverdue(
        _ task: StudyTaskDTO,
        asOf now: Date,
        calendar: Calendar = .current
    ) -> Int {
        guard isBacklog(task, asOf: now, calendar: calendar), let dueDate = task.dueDate else {
            return 0
        }
        let dueDay = calendar.startOfDay(for: dueDate)
        let todayStart = calendar.startOfDay(for: now)
        return max(1, calendar.dateComponents([.day], from: dueDay, to: todayStart).day ?? 1)
    }

    public static func tasks(
        for targetDate: Date,
        in allTasks: [StudyTaskDTO],
        asOf now: Date,
        calendar: Calendar = .current
    ) -> [StudyTaskDTO] {
        let targetDayStart = calendar.startOfDay(for: targetDate)
        let todayStart = calendar.startOfDay(for: now)

        return allTasks.filter { task in
            guard task.parentTaskID == nil, !task.metadata.isDeleted else { return false }

            if targetDayStart == todayStart {
                if !task.isCompleted {
                    // Open tasks with no explicit date, due today, OR carried over from an earlier day.
                    guard let dueDate = task.dueDate else { return true }
                    return calendar.startOfDay(for: dueDate) <= todayStart
                }
                let doneDate = task.completedAt ?? task.metadata.updatedAt
                return calendar.isDate(doneDate, inSameDayAs: now)
            } else if targetDayStart > todayStart {
                guard let dueDate = task.dueDate else { return false }
                return calendar.isDate(dueDate, inSameDayAs: targetDate)
            } else {
                if let dueDate = task.dueDate, calendar.isDate(dueDate, inSameDayAs: targetDate) {
                    return true
                }
                if task.isCompleted {
                    let doneDate = task.completedAt ?? task.metadata.updatedAt
                    return calendar.isDate(doneDate, inSameDayAs: targetDate)
                }
                return false
            }
        }
    }
}
