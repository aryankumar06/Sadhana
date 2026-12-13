import FocusCore
import Foundation
import SwiftData
import XCTest
@testable import FocusiOS

final class SwiftDataDSAPersistenceTests: XCTestCase {
    private var tempDirectory: URL!
    private var storeURL: URL!

    override func setUpWithError() throws {
        tempDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("FocusDSAPersistenceTests-\(UUID().uuidString)", isDirectory: true)
        storeURL = tempDirectory.appendingPathComponent("StudyWorkspace.sqlite")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempDirectory)
    }

    private func makeRepositories(
        clock: any FocusClock = SystemFocusClock()
    ) throws -> (SwiftDataStudyWorkspaceRepository, SwiftDataDSARepository) {
        let container = try FocusModelContainerFactory.atURL(storeURL)
        let workspace = SwiftDataStudyWorkspaceRepository(
            modelContainer: container,
            clock: clock,
            originDeviceID: "dsa-integration-device"
        )
        let dsa = SwiftDataDSARepository(
            modelContainer: container,
            clock: clock,
            originDeviceID: "dsa-integration-device"
        )
        return (workspace, dsa)
    }

    func testCSVImportIsIdempotentAndRespectsOverwriteProgressFlag() async throws {
        let (_, dsa) = try makeRepositories()
        let sheet = try await dsa.createSheet(CreateDSASheetInput(name: "NeetCode 150", sourceLabel: "NeetCode"))

        let initialCSV = """
        Title,Topic,Difficulty,URL,Status,Tags
        Two Sum,Arrays,Easy,https://leetcode.com/problems/two-sum/,Not Started,"array, hash"
        3Sum,Two Pointers,Medium,https://leetcode.com/problems/3sum/,Not Started,"two-pointers"
        """
        let firstReport = try await dsa.importCSV(initialCSV, intoSheetID: sheet.id, overwriteProgress: false)
        XCTAssertEqual(firstReport.insertedCount, 2)
        XCTAssertEqual(firstReport.createdTopicCount, 2)

        let problemsBeforeSolve = try await dsa.fetchProblems(sheetID: sheet.id)
        let twoSum = try XCTUnwrap(problemsBeforeSolve.first { $0.title == "Two Sum" })
        _ = try await dsa.recordPractice(
            problemID: twoSum.id,
            additionalSeconds: 1200,
            incrementAttempt: true,
            newStatus: .solved
        )

        // Re-import with status Not Started and overwriteProgress == false -> keeps solved status!
        let reimportReport = try await dsa.importCSV(initialCSV, intoSheetID: sheet.id, overwriteProgress: false)
        XCTAssertEqual(reimportReport.insertedCount, 0)
        XCTAssertEqual(reimportReport.updatedCount, 2)

        let fetchedAfterReimport = try await dsa.fetchProblem(id: twoSum.id)
        let reloadedTwoSum = try XCTUnwrap(fetchedAfterReimport)
        XCTAssertEqual(reloadedTwoSum.status, .solved)
        XCTAssertEqual(reloadedTwoSum.timeSpentSeconds, 1200)

        // Re-import with overwriteProgress == true -> updates status as requested.
        _ = try await dsa.importCSV(initialCSV, intoSheetID: sheet.id, overwriteProgress: true)
        let fetchedAfterOverwrite = try await dsa.fetchProblem(id: twoSum.id)
        let overwrittenTwoSum = try XCTUnwrap(fetchedAfterOverwrite)
        XCTAssertEqual(overwrittenTwoSum.status, .notStarted)
    }

    func testRevisionWorkflowEasyHardForgotAndNeverAutoMasters() async throws {
        let baseDate = Date(timeIntervalSince1970: 1_700_000_000)
        let (_, dsa) = try makeRepositories(clock: FixedIntegrationClock(now: baseDate))
        let sheet = try await dsa.createSheet(CreateDSASheetInput(name: "Blind 75"))
        let topic = try await dsa.createTopic(sheetID: sheet.id, name: "Sliding Window")
        let problem = try await dsa.createProblem(
            CreateDSAProblemInput(
                sheetID: sheet.id,
                topicID: topic.id,
                title: "Longest Substring Without Repeating Characters",
                urlString: "https://leetcode.com/problems/longest-substring-without-repeating-characters/",
                difficulty: .medium
            )
        )

        // Solving schedules initial pending revision (interval = 1) and does NOT auto-mark mastered.
        let solved = try await dsa.recordPractice(
            problemID: problem.id,
            additionalSeconds: 2100,
            incrementAttempt: true,
            newStatus: .solved
        )
        XCTAssertEqual(solved.status, .solved)
        XCTAssertEqual(solved.attemptCount, 1)
        XCTAssertEqual(solved.timeSpentSeconds, 2100)
        let rev1 = try XCTUnwrap(solved.revisions.first { $0.isPending })
        XCTAssertEqual(rev1.intervalDays, 1)

        // Completing rev1 as Easy advances to interval 3.
        let afterEasy = try await dsa.completeRevision(revisionID: rev1.id, outcome: .easy, customIntervals: nil)
        XCTAssertEqual(afterEasy.status, .solved)
        let rev2 = try XCTUnwrap(afterEasy.revisions.first { $0.isPending })
        XCTAssertEqual(rev2.intervalDays, 3)

        // Completing rev2 as Hard repeats interval 3.
        let afterHard = try await dsa.completeRevision(revisionID: rev2.id, outcome: .hard, customIntervals: nil)
        let rev3 = try XCTUnwrap(afterHard.revisions.first { $0.isPending })
        XCTAssertEqual(rev3.intervalDays, 3)

        // Completing rev3 as Forgot resets interval to 1 and sets problem status to needsRevision.
        let afterForgot = try await dsa.completeRevision(revisionID: rev3.id, outcome: .forgot, customIntervals: nil)
        XCTAssertEqual(afterForgot.status, .needsRevision)
        let rev4 = try XCTUnwrap(afterForgot.revisions.first { $0.isPending })
        XCTAssertEqual(rev4.intervalDays, 1)
    }

    func testDeletionRulesAndForceQuitRelaunchPersistence() async throws {
        let sheetID: UUID
        let problemID: UUID
        do {
            let (workspace, dsa) = try makeRepositories()
            let subject = try await workspace.createSubject(CreateSubjectInput(name: "Data Structures"))
            let sheet = try await dsa.createSheet(
                CreateDSASheetInput(subjectID: subject.id, name: "Striver A2Z", sourceLabel: "takeUforward")
            )
            sheetID = sheet.id

            let topic = try await dsa.createTopic(sheetID: sheet.id, name: "Graphs")
            let problem = try await dsa.createProblem(
                CreateDSAProblemInput(
                    sheetID: sheet.id,
                    topicID: topic.id,
                    title: "Course Schedule",
                    urlString: "https://leetcode.com/problems/course-schedule/",
                    difficulty: .medium,
                    status: .solved,
                    notesText: "Kahn's algorithm or 3-color DFS.",
                    solutionApproach: "Topological sort cycle detection"
                )
            )
            problemID = problem.id
            _ = try await dsa.recordPractice(problemID: problem.id, additionalSeconds: 1800, incrementAttempt: true, newStatus: .solved)

            // Deleting subject preserves DSA sheet with subjectID == nil.
            try await workspace.deleteSubject(id: subject.id)
            // Deleting topic preserves problem with topicID == nil.
            try await dsa.deleteTopic(id: topic.id)
        }

        // Open fresh container & repository after simulated force-quit.
        let (_, dsaAfterRelaunch) = try makeRepositories()
        let fetchedSheet = try await dsaAfterRelaunch.fetchSheet(id: sheetID)
        let reloadedSheet = try XCTUnwrap(fetchedSheet)
        XCTAssertNil(reloadedSheet.subjectID)
        XCTAssertEqual(reloadedSheet.name, "Striver A2Z")

        let fetchedProblem = try await dsaAfterRelaunch.fetchProblem(id: problemID)
        let reloadedProblem = try XCTUnwrap(fetchedProblem)
        XCTAssertNil(reloadedProblem.topicID)
        XCTAssertEqual(reloadedProblem.status, .solved)
        XCTAssertEqual(reloadedProblem.attemptCount, 1)
        XCTAssertEqual(reloadedProblem.timeSpentSeconds, 1800)
        XCTAssertEqual(reloadedProblem.solutionApproach, "Topological sort cycle detection")
        XCTAssertEqual(reloadedProblem.revisions.count, 1)
    }

    func testFullStriverA2ZImportPreservesAll455ProblemsAcrossReimport() async throws {
        let (_, dsa) = try makeRepositories()
        let sheet = try await dsa.createSheet(CreateDSASheetInput(name: "Striver A2Z", sourceLabel: "takeUforward"))
        let csv = try XCTUnwrap(DSACuratedSheetsCatalog.csv(forTemplateNamed: sheet.name))

        let first = try await dsa.importCSV(csv, intoSheetID: sheet.id, overwriteProgress: false)
        XCTAssertEqual(first.insertedCount, 455)
        XCTAssertEqual(first.skippedCount, 0)
        XCTAssertEqual(first.createdTopicCount, 18)
        XCTAssertTrue(first.warnings.isEmpty, "Unexpected import warnings: \(first.warnings)")

        let topics = try await dsa.fetchTopics(sheetID: sheet.id)
        let problems = try await dsa.fetchProblems(sheetID: sheet.id)
        XCTAssertEqual(topics.count, 18)
        XCTAssertEqual(problems.count, 455)

        let second = try await dsa.importCSV(csv, intoSheetID: sheet.id, overwriteProgress: false)
        XCTAssertEqual(second.insertedCount, 0)
        XCTAssertEqual(second.updatedCount, 455)
        XCTAssertEqual(second.skippedCount, 0)
    }
}

private struct FixedIntegrationClock: FocusClock {
    let now: Date
}
