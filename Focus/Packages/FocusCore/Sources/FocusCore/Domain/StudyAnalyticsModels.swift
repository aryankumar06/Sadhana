import Foundation

/// Persisted daily study metrics keeping focus, break, and planned time strictly separated.
public struct StudyDayMetric: Sendable, Equatable, Identifiable {
    public var id: String { calendarDayKey }
    public let calendarDayKey: String
    public let date: Date
    public let focusedSeconds: Int
    public let breakSeconds: Int
    public let plannedFocusSeconds: Int
    public let completedSessionCount: Int
    public let metDailyGoal: Bool

    public init(
        calendarDayKey: String,
        date: Date,
        focusedSeconds: Int,
        breakSeconds: Int,
        plannedFocusSeconds: Int,
        completedSessionCount: Int,
        metDailyGoal: Bool
    ) {
        self.calendarDayKey = calendarDayKey
        self.date = date
        self.focusedSeconds = max(0, focusedSeconds)
        self.breakSeconds = max(0, breakSeconds)
        self.plannedFocusSeconds = max(0, plannedFocusSeconds)
        self.completedSessionCount = max(0, completedSessionCount)
        self.metDailyGoal = metDailyGoal
    }
}

/// Deterministic study and daily-goal streak summary derived strictly from persisted focus events.
public struct StudyStreakSummary: Sendable, Equatable {
    public let minimumActiveDaySeconds: Int
    public let currentStudyStreakDays: Int
    public let longestStudyStreakDays: Int
    public let currentGoalStreakDays: Int
    public let studiedToday: Bool
    public let metDailyGoalToday: Bool
    public let ruleDescription: String

    public init(
        minimumActiveDaySeconds: Int = 60,
        currentStudyStreakDays: Int = 0,
        longestStudyStreakDays: Int = 0,
        currentGoalStreakDays: Int = 0,
        studiedToday: Bool = false,
        metDailyGoalToday: Bool = false,
        ruleDescription: String = "At least 1 minute of recorded focus per day (break time excluded); goal streak counts days meeting your daily focus goal."
    ) {
        self.minimumActiveDaySeconds = max(1, minimumActiveDaySeconds)
        self.currentStudyStreakDays = max(0, currentStudyStreakDays)
        self.longestStudyStreakDays = max(0, longestStudyStreakDays)
        self.currentGoalStreakDays = max(0, currentGoalStreakDays)
        self.studiedToday = studiedToday
        self.metDailyGoalToday = metDailyGoalToday
        self.ruleDescription = ruleDescription
    }
}

/// Objective health indicator for a subject derived from targets, dates, and persisted activity.
public enum SubjectProgressHealth: Sendable, Equatable {
    case onTrack
    case fallingBehind(reason: String)
    case noTarget

    public var isFallingBehind: Bool {
        if case .fallingBehind = self { return true }
        return false
    }

    public var label: String {
        switch self {
        case .onTrack: "On Track"
        case let .fallingBehind(reason): "Behind · \(reason)"
        case .noTarget: "Active"
        }
    }
}

/// Subject-level progress keeping tasks, lectures, and focused session time distinct.
public struct SubjectAnalyticsRow: Sendable, Equatable, Identifiable {
    public var id: UUID { subject.id }
    public let subject: SubjectDTO
    public let completedTasks: Int
    public let totalTasks: Int
    public let completedLectures: Int
    public let totalLectures: Int
    public let totalLectureWatchedSeconds: Int
    public let totalLectureKnownDurationSeconds: Int
    public let actualFocusedSeconds: Int
    public let targetStudySeconds: Int?
    public let health: SubjectProgressHealth

    public var taskCompletionFraction: Double? {
        guard totalTasks > 0 else { return nil }
        return min(1.0, Double(completedTasks) / Double(totalTasks))
    }

    public init(
        subject: SubjectDTO,
        completedTasks: Int,
        totalTasks: Int,
        completedLectures: Int,
        totalLectures: Int,
        totalLectureWatchedSeconds: Int,
        totalLectureKnownDurationSeconds: Int,
        actualFocusedSeconds: Int,
        targetStudySeconds: Int?,
        health: SubjectProgressHealth
    ) {
        self.subject = subject
        self.completedTasks = max(0, completedTasks)
        self.totalTasks = max(0, totalTasks)
        self.completedLectures = max(0, completedLectures)
        self.totalLectures = max(0, totalLectures)
        self.totalLectureWatchedSeconds = max(0, totalLectureWatchedSeconds)
        self.totalLectureKnownDurationSeconds = max(0, totalLectureKnownDurationSeconds)
        self.actualFocusedSeconds = max(0, actualFocusedSeconds)
        self.targetStudySeconds = targetStudySeconds
        self.health = health
    }
}

/// In-progress lecture item ready for quick resumption from its saved timestamp.
public struct LectureContinuationItem: Sendable, Equatable, Identifiable {
    public var id: UUID { lecture.id }
    public let lecture: LectureDTO
    public let subjectName: String?
    public let watchedSeconds: Int
    public let remainingSeconds: Int?
    public let completionFraction: Double?
    public let lastPositionSeconds: Int
    public let resumeURL: URL?

    public init(
        lecture: LectureDTO,
        subjectName: String?,
        watchedSeconds: Int,
        remainingSeconds: Int?,
        completionFraction: Double?,
        lastPositionSeconds: Int,
        resumeURL: URL?
    ) {
        self.lecture = lecture
        self.subjectName = subjectName
        self.watchedSeconds = max(0, watchedSeconds)
        self.remainingSeconds = remainingSeconds
        self.completionFraction = completionFraction
        self.lastPositionSeconds = max(0, lastPositionSeconds)
        self.resumeURL = resumeURL
    }
}

/// Scheduled or overdue DSA problem revision surfaced for today and the next 7 days.
public struct DSAUpcomingRevisionItem: Sendable, Equatable, Identifiable {
    public var id: UUID { problem.id }
    public let problem: DSAProblemDTO
    public let sheetName: String?
    public let topicName: String
    public let dueDate: Date
    public let isOverdue: Bool

    public init(
        problem: DSAProblemDTO,
        sheetName: String?,
        topicName: String,
        dueDate: Date,
        isOverdue: Bool
    ) {
        self.problem = problem
        self.sheetName = sheetName
        self.topicName = topicName
        self.dueDate = dueDate
        self.isOverdue = isOverdue
    }
}

/// DSA topic needing attention based on persisted `needsRevision` or overdue revision items.
public struct DSATopicAttentionItem: Sendable, Equatable, Identifiable {
    public var id: String { topicName.lowercased() }
    public let topicName: String
    public let totalProblems: Int
    public let solvedOrMastered: Int
    public let needsRevisionCount: Int
    public let dueRevisionsCount: Int

    public init(
        topicName: String,
        totalProblems: Int,
        solvedOrMastered: Int,
        needsRevisionCount: Int,
        dueRevisionsCount: Int
    ) {
        self.topicName = topicName
        self.totalProblems = max(0, totalProblems)
        self.solvedOrMastered = max(0, solvedOrMastered)
        self.needsRevisionCount = max(0, needsRevisionCount)
        self.dueRevisionsCount = max(0, dueRevisionsCount)
    }
}

/// 7-day rolling study summary keeping focus, break, and planned session durations strictly distinct.
public struct WeeklyStudySummary: Sendable, Equatable {
    public let days: [StudyDayMetric]
    public let totalFocusedSeconds: Int
    public let totalBreakSeconds: Int
    public let totalPlannedFocusSeconds: Int
    public let completedSessionsCount: Int
    public let daysMeetingGoal: Int

    public init(
        days: [StudyDayMetric] = [],
        totalFocusedSeconds: Int = 0,
        totalBreakSeconds: Int = 0,
        totalPlannedFocusSeconds: Int = 0,
        completedSessionsCount: Int = 0,
        daysMeetingGoal: Int = 0
    ) {
        self.days = days
        self.totalFocusedSeconds = max(0, totalFocusedSeconds)
        self.totalBreakSeconds = max(0, totalBreakSeconds)
        self.totalPlannedFocusSeconds = max(0, totalPlannedFocusSeconds)
        self.completedSessionsCount = max(0, completedSessionsCount)
        self.daysMeetingGoal = max(0, daysMeetingGoal)
    }
}

/// Complete Milestone 6 dashboard snapshot computed exclusively from real persisted entities.
public struct StudyDashboardSnapshot: Sendable, Equatable {
    public let generatedAt: Date
    public let todayDayKey: String
    public let dailyGoalSeconds: Int

    // Strictly separated today metrics (derived from closed ProgressEvents + open session interval)
    public let todayFocusedSeconds: Int
    public let todayBreakSeconds: Int
    public let todayPlannedFocusSeconds: Int

    // Sections 1–9
    public let todaySchedules: [FocusScheduleDTO]
    public let activeSession: StudySessionDTO?
    public let streak: StudyStreakSummary
    public let priorityTasks: [StudyTaskDTO]
    public let continueLearningLectures: [LectureContinuationItem]
    public let completedLecturesCount: Int
    public let totalLecturesCount: Int
    public let dsaAnalytics: DSAAnalyticsSnapshot
    public let upcomingRevisions: [DSAUpcomingRevisionItem]
    public let topicsNeedingRevision: [DSATopicAttentionItem]
    public let subjectProgress: [SubjectAnalyticsRow]
    public let subjectsFallingBehind: [SubjectAnalyticsRow]
    public let weeklySummary: WeeklyStudySummary
    public let calendarDayMetrics: [StudyDayMetric]

    public var isEmptyWorkspace: Bool {
        todaySchedules.isEmpty
            && activeSession == nil
            && priorityTasks.isEmpty
            && continueLearningLectures.isEmpty
            && totalLecturesCount == 0
            && dsaAnalytics.totalProblems == 0
            && subjectProgress.isEmpty
            && weeklySummary.totalFocusedSeconds == 0
            && weeklySummary.totalBreakSeconds == 0
    }

    public init(
        generatedAt: Date = Date(),
        todayDayKey: String = "",
        dailyGoalSeconds: Int = FocusSettingsDTO.defaultDailyGoalSeconds,
        todayFocusedSeconds: Int = 0,
        todayBreakSeconds: Int = 0,
        todayPlannedFocusSeconds: Int = 0,
        todaySchedules: [FocusScheduleDTO] = [],
        activeSession: StudySessionDTO? = nil,
        streak: StudyStreakSummary = StudyStreakSummary(),
        priorityTasks: [StudyTaskDTO] = [],
        continueLearningLectures: [LectureContinuationItem] = [],
        completedLecturesCount: Int = 0,
        totalLecturesCount: Int = 0,
        dsaAnalytics: DSAAnalyticsSnapshot = DSAAnalyticsSnapshot(),
        upcomingRevisions: [DSAUpcomingRevisionItem] = [],
        topicsNeedingRevision: [DSATopicAttentionItem] = [],
        subjectProgress: [SubjectAnalyticsRow] = [],
        subjectsFallingBehind: [SubjectAnalyticsRow] = [],
        weeklySummary: WeeklyStudySummary = WeeklyStudySummary(),
        calendarDayMetrics: [StudyDayMetric] = []
    ) {
        self.generatedAt = generatedAt
        self.todayDayKey = todayDayKey
        self.dailyGoalSeconds = max(900, dailyGoalSeconds)
        self.todayFocusedSeconds = max(0, todayFocusedSeconds)
        self.todayBreakSeconds = max(0, todayBreakSeconds)
        self.todayPlannedFocusSeconds = max(0, todayPlannedFocusSeconds)
        self.todaySchedules = todaySchedules
        self.activeSession = activeSession
        self.streak = streak
        self.priorityTasks = priorityTasks
        self.continueLearningLectures = continueLearningLectures
        self.completedLecturesCount = max(0, completedLecturesCount)
        self.totalLecturesCount = max(0, totalLecturesCount)
        self.dsaAnalytics = dsaAnalytics
        self.upcomingRevisions = upcomingRevisions
        self.topicsNeedingRevision = topicsNeedingRevision
        self.subjectProgress = subjectProgress
        self.subjectsFallingBehind = subjectsFallingBehind
        self.weeklySummary = weeklySummary
        self.calendarDayMetrics = calendarDayMetrics
    }
}
