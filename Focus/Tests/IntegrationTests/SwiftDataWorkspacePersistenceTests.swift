import FocusCore
import Foundation
import SwiftData
import XCTest
@testable import FocusiOS

final class SwiftDataWorkspacePersistenceTests: XCTestCase {
    private var tempDirectory: URL!
    private var storeURL: URL!

    override func setUpWithError() throws {
        tempDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("FocusSwiftDataTests-\(UUID().uuidString)", isDirectory: true)
        storeURL = tempDirectory.appendingPathComponent("StudyWorkspace.sqlite")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempDirectory)
    }

    private func makeRepository(clock: any FocusClock = SystemFocusClock()) throws -> SwiftDataStudyWorkspaceRepository {
        let container = try FocusModelContainerFactory.atURL(storeURL)
        return SwiftDataStudyWorkspaceRepository(
            modelContainer: container,
            clock: clock,
            originDeviceID: "integration-device"
        )
    }

    func testCreateBoardCreatesFiveDefaultColumnsIncludingSingleDoneColumn() async throws {
        let repo = try makeRepository()
        let board = try await repo.createBoard(title: "CS Fundamentals", subjectID: nil, defaultView: .kanban)
        let columns = try await repo.fetchColumns(boardID: board.id)

        XCTAssertEqual(columns.map(\.kind), [.backlog, .planned, .inProgress, .review, .done])
        XCTAssertEqual(columns.filter(\.isDoneColumn).count, 1)
        XCTAssertEqual(columns.last?.title, "Completed")
    }

    func testSingleSourceOfTruthBetweenCardPlacementAndStudyTaskCompletion() async throws {
        let repo = try makeRepository()
        let subject = try await repo.createSubject(CreateSubjectInput(name: "Operating Systems"))
        let board = try await repo.createBoard(title: "OS Board", subjectID: subject.id, defaultView: .kanban)
        let columns = try await repo.fetchColumns(boardID: board.id)
        let backlog = try XCTUnwrap(columns.first { $0.kind == .backlog })
        let done = try XCTUnwrap(columns.first { $0.isDoneColumn })

        let card = try await repo.createCard(
            CreateCardInput(
                boardID: board.id,
                columnID: backlog.id,
                title: "Virtual Memory",
                priority: .high,
                plannedMinutes: 90,
                tags: ["paging", "tlb"]
            )
        )
        XCTAssertFalse(card.isCompleted)
        let taskID = try XCTUnwrap(card.taskID)

        // Moving card to Done column completes the canonical task.
        let movedToDone = try await repo.moveCard(itemID: card.id, toColumnID: done.id, targetSortOrder: nil)
        XCTAssertTrue(movedToDone.isCompleted)
        XCTAssertNotNil(movedToDone.task?.completedAt)

        // Uncompleting the canonical task reopens the card out of Done.
        let reopenedTask = try await repo.setTaskCompleted(taskID: taskID, isCompleted: false)
        XCTAssertFalse(reopenedTask.isCompleted)
        let itemsAfterReopen = try await repo.fetchItems(boardID: board.id)
        XCTAssertEqual(itemsAfterReopen.first?.columnID, backlog.id)
        XCTAssertFalse(itemsAfterReopen.first?.isCompleted ?? true)

        // Completing the canonical task moves the card back to Done.
        _ = try await repo.setTaskCompleted(taskID: taskID, isCompleted: true)
        let itemsAfterComplete = try await repo.fetchItems(boardID: board.id)
        XCTAssertEqual(itemsAfterComplete.first?.columnID, done.id)
        XCTAssertTrue(itemsAfterComplete.first?.isCompleted ?? false)
    }

    func testSubtaskDepthIsLimitedToOneLevel() async throws {
        let repo = try makeRepository()
        let board = try await repo.createBoard(title: "DSA", subjectID: nil, defaultView: .list)
        let card = try await repo.createCard(CreateCardInput(boardID: board.id, title: "Dynamic Programming"))
        let parentTaskID = try XCTUnwrap(card.taskID)

        let subtask = try await repo.addSubtask(parentTaskID: parentTaskID, title: "Knapsack 0/1")
        XCTAssertEqual(subtask.parentTaskID, parentTaskID)

        do {
            _ = try await repo.addSubtask(parentTaskID: subtask.id, title: "Nested Grandchild")
            XCTFail("Expected subtaskDepthExceeded")
        } catch let error as StudyWorkspaceError {
            XCTAssertEqual(error, .subtaskDepthExceeded)
        }
    }

    func testDeleteColumnRehomesCardsToNeighboringColumn() async throws {
        let repo = try makeRepository()
        let board = try await repo.createBoard(title: "Networks", subjectID: nil, defaultView: .kanban)
        let columns = try await repo.fetchColumns(boardID: board.id)
        let planned = try XCTUnwrap(columns.first { $0.kind == .planned })
        let backlog = try XCTUnwrap(columns.first { $0.kind == .backlog })

        let card = try await repo.createCard(CreateCardInput(boardID: board.id, columnID: planned.id, title: "TCP Congestion Control"))
        try await repo.deleteColumn(id: planned.id)

        let remainingColumns = try await repo.fetchColumns(boardID: board.id)
        XCTAssertFalse(remainingColumns.contains { $0.id == planned.id })

        let items = try await repo.fetchItems(boardID: board.id)
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items.first?.id, card.id)
        XCTAssertEqual(items.first?.columnID, backlog.id)
    }

    func testDeleteBoardPreservesUnderlyingTasksAndDeleteSubjectNullifiesTasks() async throws {
        let repo = try makeRepository()
        let subject = try await repo.createSubject(CreateSubjectInput(name: "DBMS"))
        let board = try await repo.createBoard(title: "DBMS Plan", subjectID: subject.id, defaultView: .kanban)
        let card = try await repo.createCard(CreateCardInput(boardID: board.id, subjectID: subject.id, title: "B+ Trees"))
        let taskID = try XCTUnwrap(card.taskID)

        try await repo.deleteBoard(id: board.id)

        let remainingBoards = try await repo.fetchBoards(subjectID: nil, includeArchived: true)
        let remainingItems = try await repo.fetchAllItems()
        XCTAssertTrue(remainingBoards.isEmpty)
        XCTAssertTrue(remainingItems.isEmpty)

        // Task survived board deletion.
        let tasksAfterBoardDelete = try await repo.fetchTasks(subjectID: subject.id)
        XCTAssertEqual(tasksAfterBoardDelete.map(\.id), [taskID])

        // Deleting subject keeps tasks alive with subjectID nullified.
        try await repo.deleteSubject(id: subject.id)
        let tasksAfterSubjectDelete = try await repo.fetchTasks(subjectID: nil)
        XCTAssertEqual(tasksAfterSubjectDelete.map(\.id), [taskID])
        XCTAssertNil(tasksAfterSubjectDelete.first?.subjectID)
    }

    func testWorkspacePersistsAcrossSimulatedForceQuitAndRelaunch() async throws {
        let subjectID: UUID
        let boardID: UUID
        let reviewColumnID: UUID
        let activeCardID: UUID
        let deletedCardID: UUID

        do {
            let repo1 = try makeRepository()
            let subject = try await repo1.createSubject(
                CreateSubjectInput(
                    name: "System Design",
                    details: "Distributed systems & storage",
                    colorToken: "indigo",
                    symbolName: "square.stack.3d.up",
                    priority: .high,
                    targetStudyHours: 40
                )
            )
            subjectID = subject.id

            let board = try await repo1.createBoard(title: "Interview Prep", subjectID: subject.id, defaultView: .list)
            boardID = board.id

            let columns = try await repo1.fetchColumns(boardID: board.id)
            let review = try XCTUnwrap(columns.first { $0.kind == .review })
            reviewColumnID = review.id

            let activeCard = try await repo1.createCard(
                CreateCardInput(
                    boardID: board.id,
                    columnID: review.id,
                    subjectID: subject.id,
                    title: "Consistent Hashing",
                    details: "Virtual nodes and rebalancing",
                    kind: .revision,
                    priority: .high,
                    plannedMinutes: 60,
                    tags: ["distributed", "caching"]
                )
            )
            activeCardID = activeCard.id
            let parentTaskID = try XCTUnwrap(activeCard.taskID)
            let subtask = try await repo1.addSubtask(parentTaskID: parentTaskID, title: "Draw ring diagram")
            _ = try await repo1.setTaskCompleted(taskID: subtask.id, isCompleted: true)

            let deletedCard = try await repo1.createCard(
                CreateCardInput(boardID: board.id, columnID: review.id, title: "To Be Tombstoned")
            )
            deletedCardID = deletedCard.id
            try await repo1.deleteCard(itemID: deletedCardID, deleteUnderlyingTask: true)
        }

        // Open a completely fresh ModelContainer and repository pointing to the same SQLite file.
        let repo2 = try makeRepository()
        let summaries = try await repo2.fetchSubjectSummaries(includeArchived: false)
        XCTAssertEqual(summaries.count, 1)
        XCTAssertEqual(summaries[0].id, subjectID)
        XCTAssertEqual(summaries[0].subject.name, "System Design")
        XCTAssertEqual(summaries[0].subject.targetStudyHours, 40)
        XCTAssertEqual(summaries[0].boardCount, 1)
        XCTAssertEqual(summaries[0].totalTaskCount, 1)

        let boards = try await repo2.fetchBoards(subjectID: subjectID, includeArchived: false)
        XCTAssertEqual(boards.count, 1)
        XCTAssertEqual(boards[0].id, boardID)
        XCTAssertEqual(boards[0].defaultView, .list)

        let items = try await repo2.fetchItems(boardID: boardID)
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items[0].id, activeCardID)
        XCTAssertEqual(items[0].columnID, reviewColumnID)
        XCTAssertEqual(items[0].tags, ["distributed", "caching"])
        XCTAssertEqual(items[0].plannedMinutes, 60)
        XCTAssertEqual(items[0].subtasks.count, 1)
        XCTAssertEqual(items[0].subtasks[0].title, "Draw ring diagram")
        XCTAssertTrue(items[0].subtasks[0].isCompleted)
    }
}
