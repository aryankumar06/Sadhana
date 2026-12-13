@testable import FocusCore
import Foundation
import XCTest

final class WidgetModelsTests: XCTestCase {
    func testEffectiveStateNeverShowsNegativeCountdownAndTransitionsToElapsedAndStale() {
        let start = Date(timeIntervalSince1970: 1_751_000_000)
        let endsAt = start.addingTimeInterval(45 * 60)
        let snapshot = WidgetDisplaySnapshot(
            generatedAt: start,
            sessionID: UUID(),
            sessionTitle: "OS Scheduling",
            sessionState: .active,
            sessionMode: .deepStudy,
            intervalStartedAt: start,
            intervalEndsAt: endsAt,
            plannedBlockSeconds: 45 * 60,
            baseClosedTodayFocusedSeconds: 30 * 60,
            baseClosedTodayBreakSeconds: 15 * 60,
            dailyGoalSeconds: 6 * 3600,
            shieldsActive: true
        )

        // Mid-session: ongoing with exact remaining seconds and capped live today focus
        let mid = start.addingTimeInterval(20 * 60)
        XCTAssertEqual(snapshot.effectiveState(at: mid), .ongoing(isBreak: false, endsAt: endsAt))
        XCTAssertEqual(snapshot.remainingSeconds(at: mid), 25 * 60)
        XCTAssertEqual(snapshot.todayFocusedSeconds(at: mid), 50 * 60)

        // Past intervalEndsAt: must become .intervalElapsed with 0 remaining seconds (never negative)
        let pastEnd = endsAt.addingTimeInterval(120)
        XCTAssertEqual(snapshot.effectiveState(at: pastEnd), .intervalElapsed(isBreak: false))
        XCTAssertEqual(snapshot.remainingSeconds(at: pastEnd), 0)
        XCTAssertEqual(snapshot.todayFocusedSeconds(at: pastEnd), 75 * 60)

        // Idle snapshot older than stale threshold (> 1h) transitions to .stale
        let idleSnapshot = WidgetDisplaySnapshot(generatedAt: start)
        XCTAssertEqual(idleSnapshot.effectiveState(at: start.addingTimeInterval(60)), .idle)
        XCTAssertEqual(idleSnapshot.effectiveState(at: start.addingTimeInterval(3700)), .stale)
    }

    func testTimelineBoundaryDatesIncludeIntervalEndAndStaleTransitionsRespectingBudgets() {
        let start = Date(timeIntervalSince1970: 1_751_100_000)
        let endsAt = start.addingTimeInterval(25 * 60)
        let snapshot = WidgetDisplaySnapshot(
            generatedAt: start,
            sessionID: UUID(),
            sessionState: .active,
            sessionMode: .dsaPractice,
            intervalStartedAt: start,
            intervalEndsAt: endsAt,
            plannedBlockSeconds: 25 * 60
        )

        let dates = snapshot.timelineBoundaryDates(from: start)
        XCTAssertEqual(dates.count, 3)
        XCTAssertEqual(dates[0], start)
        XCTAssertEqual(dates[1], endsAt)
        XCTAssertEqual(dates[2], start.addingTimeInterval(WidgetDisplaySnapshot.defaultStaleThreshold))

        let reload = snapshot.nextReloadDate(from: start)
        XCTAssertEqual(reload, endsAt.addingTimeInterval(2))
    }

    func testDashboardConversionSeparatesMetricsAndCapsUpcomingTasksAtThree() {
        let now = Date(timeIntervalSince1970: 1_751_200_000)
        let subjectID = UUID()
        let meta = RecordMetadata(createdAt: now, updatedAt: now)
        let subject = SubjectDTO(id: subjectID, name: "DBMS", metadata: meta)
        let subjectSummary = SubjectSummary(subject: subject, boardCount: 1, totalTaskCount: 4, completedTaskCount: 1)
        let subjectAnalytics = SubjectAnalyticsRow(
            subject: subject,
            completedTasks: 1,
            totalTasks: 4,
            completedLectures: 0,
            totalLectures: 0,
            totalLectureWatchedSeconds: 0,
            totalLectureKnownDurationSeconds: 0,
            actualFocusedSeconds: 1800,
            targetStudySeconds: nil,
            health: .noTarget
        )

        let tasks = (1...5).map { idx in
            StudyTaskDTO(subjectID: subjectID, title: "Task \(idx)", priority: .high, metadata: meta)
        }
        let session = StudySessionDTO(
            title: "Relational Algebra",
            mode: .lecture,
            state: .active,
            startedAt: now.addingTimeInterval(-600),
            plannedBlockSeconds: 90 * 60,
            plannedBreakSeconds: 15 * 60,
            plannedFocusSeconds: 90 * 60,
            currentIntervalStartedAt: now.addingTimeInterval(-600),
            currentIntervalEndsAt: now.addingTimeInterval(80 * 60),
            subjectID: subjectID,
            metadata: meta
        )
        let dashboard = StudyDashboardSnapshot(
            generatedAt: now,
            todayDayKey: "2026-12-13",
            dailyGoalSeconds: 8 * 3600,
            todayFocusedSeconds: 2400,
            todayBreakSeconds: 300,
            activeSession: session,
            streak: StudyStreakSummary(currentStudyStreakDays: 5),
            priorityTasks: tasks,
            subjectProgress: [subjectAnalytics]
        )
        _ = subjectSummary

        let settings = FocusSettingsDTO(
            dailyFocusGoalSeconds: 8 * 3600,
            themeColor: .rose,
            showTimerSeconds: false,
            metadata: meta
        )
        let widgetSnapshot = WidgetDisplaySnapshot.fromDashboardSnapshot(
            dashboard,
            settings: settings,
            shieldsActive: true,
            at: now
        )

        XCTAssertEqual(widgetSnapshot.upcomingTasks.count, 3)
        XCTAssertEqual(widgetSnapshot.upcomingTasks.first?.subjectName, "DBMS")
        XCTAssertEqual(widgetSnapshot.currentSubjectName, "DBMS")
        XCTAssertEqual(widgetSnapshot.baseClosedTodayBreakSeconds, 300)
        XCTAssertEqual(widgetSnapshot.todayFocusedSeconds(at: now), 2400)
        XCTAssertFalse(widgetSnapshot.showTimerSeconds)
        XCTAssertTrue(widgetSnapshot.shieldsActive)
        XCTAssertEqual(widgetSnapshot.currentStreakDays, 5)
        XCTAssertEqual(widgetSnapshot.themeColor, .rose)
    }

    func testWidgetSnapshotCodableRoundTripAndWatchContextMapping() throws {
        let now = Date(timeIntervalSince1970: 1_751_300_000)
        let context = WatchCompanionContext(
            generatedAt: now,
            sessionID: UUID(),
            sessionTitle: "Graphs Revision",
            sessionState: .onBreak,
            sessionMode: .revision,
            intervalStartedAt: now,
            intervalEndsAt: now.addingTimeInterval(15 * 60),
            todayFocusedSeconds: 5400,
            todayBreakSeconds: 600,
            dailyGoalSeconds: 6 * 3600,
            currentStreakDays: 2,
            shieldsActive: false,
            themeColor: .teal
        )
        let converted = WidgetDisplaySnapshot.fromWatchContext(context)
        let encoded = try JSONEncoder().encode(converted)
        let decoded = try JSONDecoder().decode(WidgetDisplaySnapshot.self, from: encoded)

        XCTAssertEqual(decoded, converted)
        XCTAssertEqual(decoded.effectiveState(at: now), .ongoing(isBreak: true, endsAt: now.addingTimeInterval(15 * 60)))
        XCTAssertEqual(decoded.baseClosedTodayBreakSeconds, 600)
        XCTAssertEqual(decoded.currentStreakDays, 2)
        XCTAssertEqual(decoded.themeColor, .teal)
    }
}
