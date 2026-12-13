import FocusCore
import Foundation
import XCTest

final class DSARevisionAndAnalyticsTests: XCTestCase {
    private var fixedCalendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }()

    func testRevisionSchedulerEasyHardAndForgotTransitions() {
        let baseDate = Date(timeIntervalSince1970: 1_700_000_000) // 2023-11-14 22:13:20 UTC
        let dayStart = fixedCalendar.startOfDay(for: baseDate)

        // Easy advances: 1 -> 3 -> 7
        let r1 = DSARevisionScheduler.nextSchedule(
            after: 1,
            currentSequence: 1,
            outcome: .easy,
            completedAt: baseDate,
            calendar: fixedCalendar
        )
        XCTAssertEqual(r1.sequenceNumber, 2)
        XCTAssertEqual(r1.intervalDays, 3)
        XCTAssertEqual(r1.scheduledFor, fixedCalendar.date(byAdding: .day, value: 3, to: dayStart))

        // Hard repeats current interval (3)
        let r2 = DSARevisionScheduler.nextSchedule(
            after: 3,
            currentSequence: 2,
            outcome: .hard,
            completedAt: baseDate,
            calendar: fixedCalendar
        )
        XCTAssertEqual(r2.sequenceNumber, 3)
        XCTAssertEqual(r2.intervalDays, 3)

        // Forgot resets to initial interval (1)
        let r3 = DSARevisionScheduler.nextSchedule(
            after: 14,
            currentSequence: 4,
            outcome: .forgot,
            completedAt: baseDate,
            calendar: fixedCalendar
        )
        XCTAssertEqual(r3.sequenceNumber, 5)
        XCTAssertEqual(r3.intervalDays, 1)
    }

    func testAnalyticsComputesStrictPersistedProgressDifficultyAndWeeklyConsistency() {
        let sheetID = UUID()
        let arraysID = UUID()
        let dpID = UUID()
        let now = fixedCalendar.date(from: DateComponents(year: 2026, month: 12, day: 13, hour: 12))!
        let yesterday = fixedCalendar.date(byAdding: .day, value: -1, to: now)!
        let meta = RecordMetadata(createdAt: now, updatedAt: now, originDeviceID: "test")

        let topics = [
            DSATopicDTO(id: arraysID, sheetID: sheetID, name: "Arrays", sortOrder: 100, metadata: meta),
            DSATopicDTO(id: dpID, sheetID: sheetID, name: "Dynamic Programming", sortOrder: 200, metadata: meta),
        ]

        let problems = [
            DSAProblemDTO(
                sheetID: sheetID,
                topicID: arraysID,
                topicName: "Arrays",
                title: "Two Sum",
                difficulty: .easy,
                status: .solved,
                timeSpentSeconds: 900,
                attemptCount: 1,
                lastAttemptedAt: now,
                solvedAt: now,
                nextRevisionDate: yesterday, // overdue
                metadata: meta
            ),
            DSAProblemDTO(
                sheetID: sheetID,
                topicID: dpID,
                topicName: "Dynamic Programming",
                title: "Edit Distance",
                difficulty: .hard,
                status: .needsRevision,
                timeSpentSeconds: 2100,
                attemptCount: 2,
                lastAttemptedAt: yesterday,
                nextRevisionDate: now,
                metadata: meta
            ),
            DSAProblemDTO(
                sheetID: sheetID,
                topicID: dpID,
                topicName: "Dynamic Programming",
                title: "Coin Change",
                difficulty: .medium,
                status: .mastered,
                timeSpentSeconds: 1500,
                attemptCount: 3,
                lastAttemptedAt: yesterday,
                solvedAt: yesterday,
                metadata: meta
            ),
        ]

        let snapshot = DSAAnalyticsCalculator.computeAnalytics(
            problems: problems,
            topics: topics,
            asOf: now,
            calendar: fixedCalendar
        )

        XCTAssertEqual(snapshot.totalProblems, 3)
        XCTAssertEqual(snapshot.solvedProblems, 1)
        XCTAssertEqual(snapshot.masteredProblems, 1)
        XCTAssertEqual(snapshot.needsRevisionProblems, 1)
        XCTAssertEqual(snapshot.completedProblems, 2)
        XCTAssertEqual(snapshot.dueRevisionsCount, 2)
        XCTAssertEqual(snapshot.totalPracticeSeconds, 4500)
        XCTAssertEqual(snapshot.activePracticeDaysThisWeek, 2)
        XCTAssertEqual(snapshot.difficultyBreakdown.easyCompleted, 1)
        XCTAssertEqual(snapshot.difficultyBreakdown.mediumCompleted, 1)
        XCTAssertEqual(snapshot.difficultyBreakdown.hardCompleted, 0)
        XCTAssertEqual(snapshot.topicProgress.first(where: { $0.topicName == "Arrays" })?.completionFraction, 1.0)
        XCTAssertEqual(snapshot.topicProgress.first(where: { $0.topicName == "Dynamic Programming" })?.completionFraction, 0.5)
    }

    func testFilterProblemsByTopicDifficultyStatusDueDateAndSearch() {
        let sheetID = UUID()
        let arraysID = UUID()
        let graphsID = UUID()
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let meta = RecordMetadata(createdAt: now, updatedAt: now, originDeviceID: "test")

        let problems = [
            DSAProblemDTO(
                sheetID: sheetID,
                topicID: arraysID,
                topicName: "Arrays",
                title: "Longest Substring Without Repeating Characters",
                difficulty: .medium,
                status: .solved,
                nextRevisionDate: now.addingTimeInterval(-60),
                tags: ["sliding-window"],
                metadata: meta
            ),
            DSAProblemDTO(
                sheetID: sheetID,
                topicID: graphsID,
                topicName: "Graphs",
                title: "Course Schedule",
                difficulty: .medium,
                status: .inProgress,
                nextRevisionDate: now.addingTimeInterval(86400),
                metadata: meta
            ),
        ]

        let dueOnly = DSAAnalyticsCalculator.filterProblems(
            problems,
            using: DSAProblemFilter(onlyDueRevisions: true, searchQuery: "sliding"),
            asOf: now
        )
        XCTAssertEqual(dueOnly.map(\.title), ["Longest Substring Without Repeating Characters"])

        let inProgressGraphs = DSAAnalyticsCalculator.filterProblems(
            problems,
            using: DSAProblemFilter(topicID: graphsID, difficulty: .medium, status: .inProgress),
            asOf: now
        )
        XCTAssertEqual(inProgressGraphs.map(\.title), ["Course Schedule"])
    }
}
