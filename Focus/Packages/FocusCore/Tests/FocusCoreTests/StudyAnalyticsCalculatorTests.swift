import FocusCore
import Foundation
import XCTest

final class StudyAnalyticsCalculatorTests: XCTestCase {
    private var utcCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return cal
    }

    func testEmptyWorkspaceProducesZeroedHonestMetrics() throws {
        let now = try XCTUnwrap(DateComponents(calendar: utcCalendar, year: 2026, month: 5, day: 15, hour: 12).date)
        let meta = RecordMetadata(createdAt: now, updatedAt: now)
        let settings = FocusSettingsDTO(metadata: meta)

        let snapshot = StudyAnalyticsCalculator.computeDashboard(
            asOf: now,
            settings: settings,
            activeSession: nil,
            sessions: [],
            progressEvents: [],
            schedules: [],
            subjectSummaries: [],
            openTasks: [],
            lectures: [],
            dsaSheets: [],
            dsaProblems: [],
            dsaTopics: [],
            calendar: utcCalendar
        )

        XCTAssertTrue(snapshot.isEmptyWorkspace)
        XCTAssertEqual(snapshot.todayFocusedSeconds, 0)
        XCTAssertEqual(snapshot.todayBreakSeconds, 0)
        XCTAssertEqual(snapshot.todayPlannedFocusSeconds, 0)
        XCTAssertEqual(snapshot.streak.currentStudyStreakDays, 0)
        XCTAssertEqual(snapshot.streak.longestStudyStreakDays, 0)
        XCTAssertEqual(snapshot.weeklySummary.days.count, 7)
        XCTAssertTrue(snapshot.subjectsFallingBehind.isEmpty)
        XCTAssertTrue(snapshot.upcomingRevisions.isEmpty)
    }

    func testMetricSeparationBetweenPlannedFocusedBreakAndTenHourLecture() throws {
        let now = try XCTUnwrap(DateComponents(calendar: utcCalendar, year: 2026, month: 5, day: 15, hour: 14).date)
        let meta = RecordMetadata(createdAt: now, updatedAt: now)
        let settings = FocusSettingsDTO(dailyFocusGoalSeconds: 6 * 3600, metadata: meta)
        let dayKey = StudySessionStateMachine.calendarDayKey(for: now, resetHour: 0, calendar: utcCalendar)

        let subjectID = UUID()
        let lectureWithDuration = LectureDTO(
            id: UUID(),
            subjectID: subjectID,
            title: "OS 10h Course",
            durationSeconds: 10 * 3600,
            progress: LectureProgressDTO(
                lectureID: UUID(),
                lastPositionSeconds: 7200,
                watchedRanges: [WatchedRange(startSeconds: 0, endSeconds: 7200)!],
                watchedSeconds: 7200,
                lastWatchedAt: now,
                metadata: meta
            ),
            metadata: meta
        )
        let lectureUnknownDuration = LectureDTO(
            id: UUID(),
            subjectID: subjectID,
            title: "Graph Theory (Unknown Duration)",
            durationSeconds: nil,
            progress: LectureProgressDTO(
                lectureID: UUID(),
                lastPositionSeconds: 1800,
                watchedRanges: [WatchedRange(startSeconds: 0, endSeconds: 1800)!],
                watchedSeconds: 1800,
                lastWatchedAt: now.addingTimeInterval(-3600),
                metadata: meta
            ),
            metadata: meta
        )

        // Session planned 120m (7200s), focused 90m (5400s), break 15m (900s)
        let session = StudySessionDTO(
            id: UUID(),
            title: "OS Lecture Session",
            mode: .lecture,
            state: .completed,
            startedAt: now.addingTimeInterval(-7200),
            endedAt: now.addingTimeInterval(-900),
            plannedBlockSeconds: 7200,
            plannedBreakSeconds: 900,
            plannedFocusSeconds: 7200,
            focusedSeconds: 5400,
            breakSeconds: 900,
            subjectID: subjectID,
            lectureID: lectureWithDuration.id,
            metadata: meta
        )

        let events = [
            ProgressEventDTO(
                id: UUID(),
                kind: .focusBlockCompleted,
                occurredAt: now,
                calendarDayKey: dayKey,
                durationSeconds: 5400,
                mode: .lecture,
                sessionID: session.id,
                subjectID: subjectID,
                lectureID: lectureWithDuration.id,
                metadata: meta
            ),
            ProgressEventDTO(
                id: UUID(),
                kind: .breakBlockCompleted,
                occurredAt: now,
                calendarDayKey: dayKey,
                durationSeconds: 900,
                mode: .lecture,
                sessionID: session.id,
                subjectID: subjectID,
                lectureID: lectureWithDuration.id,
                metadata: meta
            ),
        ]

        let dsaProblem = DSAProblemDTO(
            sheetID: UUID(),
            topicName: "Sliding Window",
            title: "Longest Substring",
            difficulty: .medium,
            status: .needsRevision,
            timeSpentSeconds: 2100,
            metadata: meta
        )

        let snapshot = StudyAnalyticsCalculator.computeDashboard(
            asOf: now,
            settings: settings,
            activeSession: nil,
            sessions: [session],
            progressEvents: events,
            schedules: [],
            subjectSummaries: [
                SubjectSummary(
                    subject: SubjectDTO(id: subjectID, name: "Operating Systems", metadata: meta),
                    boardCount: 1,
                    totalTaskCount: 4,
                    completedTaskCount: 1
                )
            ],
            openTasks: [],
            lectures: [lectureWithDuration, lectureUnknownDuration],
            dsaSheets: [],
            dsaProblems: [dsaProblem],
            dsaTopics: [],
            calendar: utcCalendar
        )

        // Strict metric independence assertions
        XCTAssertEqual(snapshot.todayFocusedSeconds, 5400)
        XCTAssertEqual(snapshot.todayBreakSeconds, 900)
        XCTAssertEqual(snapshot.todayPlannedFocusSeconds, 7200)
        XCTAssertEqual(snapshot.dsaAnalytics.totalPracticeSeconds, 2100)

        let firstContinuation = try XCTUnwrap(snapshot.continueLearningLectures.first)
        XCTAssertEqual(firstContinuation.watchedSeconds, 7200)
        XCTAssertEqual(firstContinuation.remainingSeconds, 28800)
        XCTAssertEqual(firstContinuation.completionFraction ?? -1, 0.2, accuracy: 0.0001)

        let unknownContinuation = try XCTUnwrap(snapshot.continueLearningLectures.last)
        XCTAssertNil(unknownContinuation.remainingSeconds)
        XCTAssertNil(unknownContinuation.completionFraction)
    }

    func testStreakRulesPreserveActiveYesterdayAndExcludeBreaks() throws {
        let now = try XCTUnwrap(DateComponents(calendar: utcCalendar, year: 2026, month: 5, day: 15, hour: 9).date)
        let meta = RecordMetadata(createdAt: now, updatedAt: now)
        let settings = FocusSettingsDTO(dailyFocusGoalSeconds: 3600, metadata: meta)

        // Studied on May 14 and May 13 (>= 3600s each), plus May 10 (isolated older day), nothing focused yet today (only break today)
        let events = [
            ProgressEventDTO(id: UUID(), kind: .focusBlockCompleted, occurredAt: now.addingTimeInterval(-5 * 86_400), calendarDayKey: "2026-05-10", durationSeconds: 4000, metadata: meta),
            ProgressEventDTO(id: UUID(), kind: .focusBlockCompleted, occurredAt: now.addingTimeInterval(-2 * 86_400), calendarDayKey: "2026-05-13", durationSeconds: 3600, metadata: meta),
            ProgressEventDTO(id: UUID(), kind: .focusBlockCompleted, occurredAt: now.addingTimeInterval(-1 * 86_400), calendarDayKey: "2026-05-14", durationSeconds: 4200, metadata: meta),
            ProgressEventDTO(id: UUID(), kind: .breakBlockCompleted, occurredAt: now, calendarDayKey: "2026-05-15", durationSeconds: 1800, metadata: meta),
        ]

        let streak = StudyAnalyticsCalculator.computeStreak(
            asOf: now,
            settings: settings,
            liveTodayFocusDelta: 0,
            progressEvents: events,
            calendar: utcCalendar
        )

        XCTAssertFalse(streak.studiedToday)
        XCTAssertFalse(streak.metDailyGoalToday)
        XCTAssertEqual(streak.currentStudyStreakDays, 2)
        XCTAssertEqual(streak.currentGoalStreakDays, 2)
        XCTAssertEqual(streak.longestStudyStreakDays, 2)

        // Missing day yesterday resets current streak to 0 while keeping longest
        let skippedYesterday = [events[0]]
        let resetStreak = StudyAnalyticsCalculator.computeStreak(
            asOf: now,
            settings: settings,
            liveTodayFocusDelta: 0,
            progressEvents: skippedYesterday,
            calendar: utcCalendar
        )
        XCTAssertEqual(resetStreak.currentStudyStreakDays, 0)
        XCTAssertEqual(resetStreak.longestStudyStreakDays, 1)
    }

    func testSubjectFallingBehindAndUpcomingDSARevisions() throws {
        let now = try XCTUnwrap(DateComponents(calendar: utcCalendar, year: 2026, month: 5, day: 15, hour: 12).date)
        let meta = RecordMetadata(createdAt: now, updatedAt: now)
        let osID = UUID()
        let dbmsID = UUID()
        let sheetID = UUID()

        let osSubject = SubjectDTO(
            id: osID,
            name: "Operating Systems",
            targetCompletionDate: now.addingTimeInterval(-86_400),
            targetStudyHours: 20,
            metadata: meta
        )
        let dbmsSubject = SubjectDTO(
            id: dbmsID,
            name: "DBMS",
            targetCompletionDate: now.addingTimeInterval(30 * 86_400),
            targetStudyHours: 10,
            metadata: meta
        )

        let dueSoonProblem = DSAProblemDTO(
            sheetID: sheetID,
            topicName: "Graphs",
            title: "Course Schedule",
            difficulty: .medium,
            status: .needsRevision,
            nextRevisionDate: now.addingTimeInterval(2 * 86_400),
            metadata: meta
        )
        let farFutureProblem = DSAProblemDTO(
            sheetID: sheetID,
            topicName: "Trees",
            title: "Invert Binary Tree",
            difficulty: .easy,
            status: .solved,
            nextRevisionDate: now.addingTimeInterval(20 * 86_400),
            metadata: meta
        )

        let snapshot = StudyAnalyticsCalculator.computeDashboard(
            asOf: now,
            settings: FocusSettingsDTO(metadata: meta),
            activeSession: nil,
            sessions: [],
            progressEvents: [],
            schedules: [],
            subjectSummaries: [
                SubjectSummary(subject: osSubject, boardCount: 1, totalTaskCount: 5, completedTaskCount: 2),
                SubjectSummary(subject: dbmsSubject, boardCount: 1, totalTaskCount: 4, completedTaskCount: 2),
            ],
            openTasks: [],
            lectures: [],
            dsaSheets: [
                DSASheetSummary(
                    sheet: DSASheetDTO(id: sheetID, name: "Blind 75", metadata: meta),
                    totalProblems: 2,
                    solvedProblems: 1,
                    masteredProblems: 0,
                    needsRevisionProblems: 1,
                    dueRevisionsCount: 0,
                    topicCount: 2,
                    totalPracticeSeconds: 0
                )
            ],
            dsaProblems: [dueSoonProblem, farFutureProblem],
            dsaTopics: [],
            calendar: utcCalendar
        )

        XCTAssertEqual(snapshot.subjectsFallingBehind.map(\.subject.id), [osID])
        XCTAssertEqual(snapshot.upcomingRevisions.map(\.problem.id), [dueSoonProblem.id])
        XCTAssertEqual(snapshot.topicsNeedingRevision.map(\.topicName), ["Graphs"])
    }

    func testBacklogCarryoverAndPreTaskTwentyMinuteReminderMath() throws {
        let now = try XCTUnwrap(DateComponents(calendar: utcCalendar, year: 2026, month: 5, day: 15, hour: 10, minute: 0).date)
        let yesterday = try XCTUnwrap(DateComponents(calendar: utcCalendar, year: 2026, month: 5, day: 14, hour: 16, minute: 0).date)
        let twoDaysAgo = try XCTUnwrap(DateComponents(calendar: utcCalendar, year: 2026, month: 5, day: 13, hour: 18, minute: 0).date)
        let tomorrowFourPM = try XCTUnwrap(DateComponents(calendar: utcCalendar, year: 2026, month: 5, day: 16, hour: 16, minute: 0).date)
        let meta = RecordMetadata(createdAt: twoDaysAgo, updatedAt: twoDaysAgo)

        let unfinishedYesterday = StudyTaskDTO(title: "Revise Deadlocks", isCompleted: false, dueDate: yesterday, metadata: meta)
        let unfinishedOld = StudyTaskDTO(title: "Read Virtual Memory", isCompleted: false, dueDate: twoDaysAgo, metadata: meta)
        let completedYesterday = StudyTaskDTO(title: "Sorting Notes", isCompleted: true, completedAt: yesterday, dueDate: yesterday, metadata: meta)
        let plannedTomorrow = StudyTaskDTO(title: "Solve Graphs", isCompleted: false, dueDate: tomorrowFourPM, metadata: meta)
        let unscheduled = StudyTaskDTO(title: "Organize Notes", isCompleted: false, dueDate: nil, metadata: meta)

        XCTAssertTrue(TaskBacklogEvaluator.isBacklog(unfinishedYesterday, asOf: now, calendar: utcCalendar))
        XCTAssertEqual(TaskBacklogEvaluator.backlogDaysOverdue(unfinishedYesterday, asOf: now, calendar: utcCalendar), 1)
        XCTAssertEqual(TaskBacklogEvaluator.backlogDaysOverdue(unfinishedOld, asOf: now, calendar: utcCalendar), 2)
        XCTAssertFalse(TaskBacklogEvaluator.isBacklog(completedYesterday, asOf: now, calendar: utcCalendar))
        XCTAssertFalse(TaskBacklogEvaluator.isBacklog(plannedTomorrow, asOf: now, calendar: utcCalendar))

        let todayPlan = TaskBacklogEvaluator.tasks(
            for: now,
            in: [unfinishedYesterday, unfinishedOld, completedYesterday, plannedTomorrow, unscheduled],
            asOf: now,
            calendar: utcCalendar
        )
        XCTAssertEqual(Set(todayPlan.map(\.id)), Set([unfinishedYesterday.id, unfinishedOld.id, unscheduled.id]))

        let tomorrowPlan = TaskBacklogEvaluator.tasks(
            for: tomorrowFourPM,
            in: [unfinishedYesterday, unfinishedOld, completedYesterday, plannedTomorrow, unscheduled],
            asOf: now,
            calendar: utcCalendar
        )
        XCTAssertEqual(tomorrowPlan.map(\.id), [plannedTomorrow.id])

        // 20-minute notification before 4:00 PM -> 3:40 PM
        let reminder = try XCTUnwrap(TaskReminderCalculator.computeReminder(startsAt: tomorrowFourPM, now: now))
        let expectedFire = try XCTUnwrap(DateComponents(calendar: utcCalendar, year: 2026, month: 5, day: 16, hour: 15, minute: 40).date)
        XCTAssertEqual(reminder.fireDate, expectedFire)
        XCTAssertFalse(reminder.isImmediateSoonAlert)

        // Starting in 10 minutes (< 20 min lead) -> immediate soon alert
        let soonStart = now.addingTimeInterval(10 * 60)
        let soonReminder = try XCTUnwrap(TaskReminderCalculator.computeReminder(startsAt: soonStart, now: now))
        XCTAssertTrue(soonReminder.isImmediateSoonAlert)

        // Already started / past -> nil
        XCTAssertNil(TaskReminderCalculator.computeReminder(startsAt: now.addingTimeInterval(-60), now: now))
    }
}
