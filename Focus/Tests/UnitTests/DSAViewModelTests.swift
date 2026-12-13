import FocusCore
import Foundation
import XCTest
@testable import FocusiOS

private actor MockDSARepository: DSARepository {
    var sheets: [UUID: DSASheetDTO] = [:]
    var topics: [UUID: DSATopicDTO] = [:]
    var problems: [UUID: DSAProblemDTO] = [:]
    var lastImportReport: DSACSVImportReport?
    private let now: Date

    init(now: Date = Date(timeIntervalSince1970: 1_700_000_000)) {
        self.now = now
    }

    private func meta() -> RecordMetadata {
        RecordMetadata(createdAt: now, updatedAt: now, originDeviceID: "mock")
    }

    func fetchSheetSummaries(includeArchived: Bool) async throws -> [DSASheetSummary] {
        sheets.values
            .filter { includeArchived || !$0.isArchived }
            .sorted { $0.sortOrder < $1.sortOrder }
            .map { sheet in
                let sheetProblems = problems.values.filter { $0.sheetID == sheet.id }
                let sheetTopics = topics.values.filter { $0.sheetID == sheet.id }
                return DSASheetSummary(
                    sheet: sheet,
                    totalProblems: sheetProblems.count,
                    solvedProblems: sheetProblems.filter { $0.status == .solved }.count,
                    masteredProblems: sheetProblems.filter { $0.status == .mastered }.count,
                    needsRevisionProblems: sheetProblems.filter { $0.status == .needsRevision }.count,
                    dueRevisionsCount: sheetProblems.filter { $0.isRevisionDue(asOf: now) }.count,
                    topicCount: sheetTopics.count,
                    totalPracticeSeconds: sheetProblems.reduce(0) { $0 + $1.timeSpentSeconds }
                )
            }
    }

    func fetchSheet(id: UUID) async throws -> DSASheetDTO? { sheets[id] }

    func createSheet(_ input: CreateDSASheetInput) async throws -> DSASheetDTO {
        let sheet = DSASheetDTO(
            subjectID: input.subjectID,
            name: input.name,
            details: input.details,
            sourceLabel: input.sourceLabel,
            targetCompletionDate: input.targetCompletionDate,
            sortOrder: Double(sheets.count + 1) * 100,
            metadata: meta()
        )
        sheets[sheet.id] = sheet
        return sheet
    }

    func updateSheet(_ input: UpdateDSASheetInput) async throws -> DSASheetDTO {
        guard var sheet = sheets[input.id] else { throw StudyWorkspaceError.notFound(entity: "DSA Sheet", id: input.id) }
        sheet.name = input.name
        sheets[input.id] = sheet
        return sheet
    }

    func deleteSheet(id: UUID) async throws {
        sheets.removeValue(forKey: id)
    }

    func fetchTopics(sheetID: UUID) async throws -> [DSATopicDTO] {
        topics.values.filter { $0.sheetID == sheetID }.sorted { $0.sortOrder < $1.sortOrder }
    }

    func createTopic(sheetID: UUID, name: String) async throws -> DSATopicDTO {
        let topic = DSATopicDTO(sheetID: sheetID, name: name, sortOrder: Double(topics.count + 1) * 100, metadata: meta())
        topics[topic.id] = topic
        return topic
    }

    func deleteTopic(id: UUID) async throws {
        topics.removeValue(forKey: id)
    }

    func fetchProblems(sheetID: UUID?) async throws -> [DSAProblemDTO] {
        problems.values.filter { sheetID == nil || $0.sheetID == sheetID }.sorted { $0.sortOrder < $1.sortOrder }
    }

    func fetchProblem(id: UUID) async throws -> DSAProblemDTO? { problems[id] }

    func createProblem(_ input: CreateDSAProblemInput) async throws -> DSAProblemDTO {
        let topicName = input.topicID.flatMap { topics[$0]?.name } ?? ""
        let problem = DSAProblemDTO(
            sheetID: input.sheetID,
            topicID: input.topicID,
            topicName: topicName,
            title: input.title,
            urlString: input.urlString,
            platform: input.platform ?? DSAPlatform.detect(fromURLString: input.urlString),
            difficulty: input.difficulty,
            status: input.status,
            notesText: input.notesText,
            solutionApproach: input.solutionApproach,
            tags: input.tags,
            sortOrder: Double(problems.count + 1) * 100,
            metadata: meta()
        )
        problems[problem.id] = problem
        return problem
    }

    func updateProblem(_ input: UpdateDSAProblemInput) async throws -> DSAProblemDTO {
        guard var problem = problems[input.id] else { throw StudyWorkspaceError.notFound(entity: "Problem", id: input.id) }
        problem.title = input.title
        problem.topicID = input.topicID
        problem.topicName = input.topicID.flatMap { topics[$0]?.name } ?? ""
        problem.difficulty = input.difficulty
        problem.status = input.status
        problem.notesText = input.notesText
        problem.solutionApproach = input.solutionApproach
        problems[input.id] = problem
        return problem
    }

    func recordPractice(
        problemID: UUID,
        additionalSeconds: Int,
        incrementAttempt: Bool,
        newStatus: DSAProblemStatus?
    ) async throws -> DSAProblemDTO {
        guard var problem = problems[problemID] else { throw StudyWorkspaceError.notFound(entity: "Problem", id: problemID) }
        problem.timeSpentSeconds += additionalSeconds
        if incrementAttempt { problem.attemptCount += 1 }
        problem.lastAttemptedAt = now
        if let newStatus {
            problem.status = newStatus
            if newStatus.isSolvedOrMastered && problem.solvedAt == nil { problem.solvedAt = now }
        }
        problems[problemID] = problem
        return problem
    }

    func deleteProblem(id: UUID) async throws {
        problems.removeValue(forKey: id)
    }

    func scheduleManualRevision(problemID: UUID, scheduledFor: Date) async throws -> RevisionRecordDTO {
        guard var problem = problems[problemID] else { throw StudyWorkspaceError.notFound(entity: "Problem", id: problemID) }
        let rev = RevisionRecordDTO(problemID: problemID, sequenceNumber: problem.revisions.count + 1, scheduledFor: scheduledFor, metadata: meta())
        problem.revisions.append(rev)
        problem.nextRevisionDate = scheduledFor
        problems[problemID] = problem
        return rev
    }

    func completeRevision(revisionID: UUID, outcome: RevisionOutcome, customIntervals: [Int]?) async throws -> DSAProblemDTO {
        for (pid, var problem) in problems {
            if let idx = problem.revisions.firstIndex(where: { $0.id == revisionID }) {
                problem.revisions[idx].outcome = outcome
                problem.revisions[idx].completedAt = now
                let next = DSARevisionScheduler.nextSchedule(
                    after: problem.revisions[idx].intervalDays,
                    currentSequence: problem.revisions[idx].sequenceNumber,
                    outcome: outcome,
                    completedAt: now
                )
                problem.revisions.append(
                    RevisionRecordDTO(
                        problemID: pid,
                        sequenceNumber: next.sequenceNumber,
                        scheduledFor: next.scheduledFor,
                        intervalDays: next.intervalDays,
                        metadata: meta()
                    )
                )
                problem.nextRevisionDate = next.scheduledFor
                if outcome == .forgot { problem.status = .needsRevision }
                problems[pid] = problem
                return problem
            }
        }
        throw StudyWorkspaceError.notFound(entity: "Revision", id: revisionID)
    }

    func importCSV(_ csvText: String, intoSheetID: UUID, overwriteProgress: Bool) async throws -> DSACSVImportReport {
        let parsed = try DSACSVImporter.parse(csvText, sheetID: intoSheetID)
        var createdTopics = 0
        for row in parsed.rows {
            let topic: DSATopicDTO
            if let existing = topics.values.first(where: {
                $0.sheetID == intoSheetID && $0.name.caseInsensitiveCompare(row.topicName) == .orderedSame
            }) {
                topic = existing
            } else {
                let newTopic = DSATopicDTO(sheetID: intoSheetID, name: row.topicName, sortOrder: Double(topics.count + 1), metadata: meta())
                topics[newTopic.id] = newTopic
                createdTopics += 1
                topic = newTopic
            }
            _ = try await createProblem(
                CreateDSAProblemInput(
                    sheetID: intoSheetID,
                    topicID: topic.id,
                    title: row.title,
                    urlString: row.urlString,
                    platform: row.platform,
                    difficulty: row.difficulty,
                    status: row.status,
                    notesText: row.notesText,
                    solutionApproach: row.solutionApproach,
                    tags: row.tags
                )
            )
        }
        let report = DSACSVImportReport(
            insertedCount: parsed.rows.count,
            updatedCount: 0,
            skippedCount: 0,
            createdTopicCount: createdTopics,
            warnings: parsed.warnings,
            ignoredColumnCount: parsed.ignoredColumnCount
        )
        lastImportReport = report
        return report
    }
}

private actor StubWorkspaceForDSATests: StudyWorkspaceRepository {
    func fetchSubjectSummaries(includeArchived: Bool) async throws -> [SubjectSummary] { [] }
    func createSubject(_ input: CreateSubjectInput) async throws -> SubjectDTO { fatalError() }
    func updateSubject(_ subject: SubjectDTO) async throws -> SubjectDTO { fatalError() }
    func deleteSubject(id: UUID) async throws {}
    func fetchBoards(subjectID: UUID?, includeArchived: Bool) async throws -> [StudyBoardDTO] { [] }
    func createBoard(title: String, subjectID: UUID?, defaultView: BoardViewMode) async throws -> StudyBoardDTO { fatalError() }
    func updateBoard(_ board: StudyBoardDTO) async throws -> StudyBoardDTO { fatalError() }
    func deleteBoard(id: UUID) async throws {}
    func fetchColumns(boardID: UUID) async throws -> [BoardColumnDTO] { [] }
    func createColumn(boardID: UUID, title: String, kind: BoardColumnKind, isDoneColumn: Bool) async throws -> BoardColumnDTO { fatalError() }
    func renameColumn(id: UUID, title: String) async throws -> BoardColumnDTO { fatalError() }
    func reorderColumns(boardID: UUID, orderedIDs: [UUID]) async throws {}
    func deleteColumn(id: UUID) async throws {}
    func fetchItems(boardID: UUID) async throws -> [StudyItemDTO] { [] }
    func fetchAllItems() async throws -> [StudyItemDTO] { [] }
    func fetchTasks(subjectID: UUID?) async throws -> [StudyTaskDTO] { [] }
    func createCard(_ input: CreateCardInput) async throws -> StudyItemDTO { fatalError() }
    func updateCard(_ input: UpdateCardInput) async throws -> StudyItemDTO { fatalError() }
    func moveCard(itemID: UUID, toColumnID: UUID?, targetSortOrder: Double?) async throws -> StudyItemDTO { fatalError() }
    func reorderCards(boardID: UUID, columnID: UUID?, orderedItemIDs: [UUID]) async throws {}
    func setTaskCompleted(taskID: UUID, isCompleted: Bool) async throws -> StudyTaskDTO { fatalError() }
    func addSubtask(parentTaskID: UUID, title: String) async throws -> StudyTaskDTO { fatalError() }
    func deleteSubtask(id: UUID) async throws {}
    func deleteCard(itemID: UUID, deleteUnderlyingTask: Bool) async throws {}
}

@MainActor
final class DSAViewModelTests: XCTestCase {
    private let fixedNow = Date(timeIntervalSince1970: 1_700_000_000)

    func testSheetsDetailAndProblemViewModelsEndToEnd() async throws {
        let dsaRepo = MockDSARepository(now: fixedNow)
        let workspaceRepo = StubWorkspaceForDSATests()
        let clock = FixedClock(fixedNow)

        let sheetsVM = DSASheetsViewModel(dsaRepository: dsaRepo, workspaceRepository: workspaceRepo, clock: clock)
        _ = await sheetsVM.createSheet(CreateDSASheetInput(name: "Custom CSV Sheet", details: "Practice"))
        XCTAssertEqual(sheetsVM.summaries.count, 1)

        let sheet = try XCTUnwrap(sheetsVM.summaries.first?.sheet)
        let detailVM = sheetsVM.makeDetailViewModel(for: sheet)
        await detailVM.load()

        let report = await detailVM.importCSV(
            text: "title,topic,difficulty,status\nTwo Sum,Arrays,Easy,Solved\nLongest Substring,Sliding Window,Medium,In Progress\n",
            overwriteProgress: false
        )
        XCTAssertEqual(report?.insertedCount, 2)
        XCTAssertEqual(detailVM.analytics.totalProblems, 2)
        XCTAssertEqual(detailVM.analytics.completedProblems, 1)

        // Filtering by difficulty and search works.
        detailVM.filter.difficulty = .medium
        detailVM.filter.searchQuery = "substring"
        XCTAssertEqual(detailVM.filteredProblems.map(\.title), ["Longest Substring"])
        detailVM.clearFilters()
        XCTAssertEqual(detailVM.filteredProblems.count, 2)

        // Problem practice logging & revision workflow.
        let problem = try XCTUnwrap(detailVM.problems.first { $0.title == "Longest Substring" })
        let problemVM = detailVM.makeProblemDetailViewModel(for: problem)
        await problemVM.recordPractice(additionalMinutes: 35, incrementAttempt: true, newStatus: .solved)
        XCTAssertEqual(problemVM.problem.attemptCount, 1)
        XCTAssertEqual(problemVM.problem.timeSpentSeconds, 2100)
        XCTAssertEqual(problemVM.problem.status, .solved) // never auto-marked mastered

        await problemVM.completeRevision(outcome: .forgot)
        XCTAssertEqual(problemVM.problem.status, .needsRevision)
        XCTAssertEqual(problemVM.completedRevisions.count, 1)
        XCTAssertNotNil(problemVM.pendingRevision)
    }

    func testStriverA2ZPresetAutoPopulatesGroupedTopicsAndQuickSolveToggle() async throws {
        let dsaRepo = MockDSARepository(now: fixedNow)
        let workspaceRepo = StubWorkspaceForDSATests()
        let clock = FixedClock(fixedNow)

        let sheetsVM = DSASheetsViewModel(dsaRepository: dsaRepo, workspaceRepository: workspaceRepo, clock: clock)
        await sheetsVM.createPresetSheet(
            name: "Striver A2Z",
            sourceLabel: "takeUforward",
            details: "Comprehensive curriculum"
        )

        let summary = try XCTUnwrap(sheetsVM.summaries.first)
        XCTAssertEqual(summary.sheet.name, "Striver A2Z")
        XCTAssertEqual(summary.totalProblems, 455)

        let detailVM = sheetsVM.makeDetailViewModel(for: summary.sheet)
        await detailVM.load()
        XCTAssertEqual(detailVM.groupedSections.count, 18)

        let firstProblem = try XCTUnwrap(detailVM.problems.first)
        XCTAssertFalse(firstProblem.status.isSolvedOrMastered)

        await detailVM.toggleQuickSolve(firstProblem)
        XCTAssertEqual(detailVM.analytics.completedProblems, 1)
        XCTAssertEqual(detailVM.problems.first(where: { $0.id == firstProblem.id })?.status, .solved)

        await detailVM.toggleQuickSolve(try XCTUnwrap(detailVM.problems.first(where: { $0.id == firstProblem.id })))
        XCTAssertEqual(detailVM.analytics.completedProblems, 0)
    }
}
