import FocusCore
import Foundation
import XCTest
@testable import FocusiOS

private actor MockStudyWorkspaceRepository: StudyWorkspaceRepository {
    var subjects: [UUID: SubjectDTO] = [:]
    var boards: [UUID: StudyBoardDTO] = [:]
    var columns: [UUID: BoardColumnDTO] = [:]
    var items: [UUID: StudyItemDTO] = [:]
    var tasks: [UUID: StudyTaskDTO] = [:]
    var injectedError: (any Error)?

    private var now = Date(timeIntervalSince1970: 1_700_000_000)

    private func nextMeta() -> RecordMetadata {
        now = now.addingTimeInterval(1)
        return RecordMetadata(createdAt: now, updatedAt: now, originDeviceID: "mock-device")
    }

    func setInjectedError(_ error: (any Error)?) {
        injectedError = error
    }

    private func checkError() throws {
        if let injectedError {
            throw injectedError
        }
    }

    func fetchSubjectSummaries(includeArchived: Bool) async throws -> [SubjectSummary] {
        try checkError()
        let activeSubjects = subjects.values
            .filter { !$0.metadata.isDeleted && (includeArchived || !$0.isArchived) }
            .sorted { $0.sortOrder < $1.sortOrder }

        return activeSubjects.map { subject in
            let boardCount = boards.values.filter { !$0.metadata.isDeleted && !$0.isArchived && $0.subjectID == subject.id }.count
            let subjectTasks = tasks.values.filter { !$0.metadata.isDeleted && $0.subjectID == subject.id && $0.parentTaskID == nil }
            let completed = subjectTasks.filter(\.isCompleted).count
            return SubjectSummary(subject: subject, boardCount: boardCount, totalTaskCount: subjectTasks.count, completedTaskCount: completed)
        }
    }

    func createSubject(_ input: CreateSubjectInput) async throws -> SubjectDTO {
        try checkError()
        let trimmed = input.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw StudyWorkspaceError.emptyTitle(entity: "Subject") }
        let order = SortOrderCalculator.nextOrder(after: subjects.values.map(\.sortOrder).max())
        let subject = SubjectDTO(
            name: trimmed,
            details: input.details,
            colorToken: input.colorToken,
            symbolName: input.symbolName,
            priority: input.priority,
            targetCompletionDate: input.targetCompletionDate,
            targetStudyHours: input.targetStudyHours,
            sortOrder: order,
            metadata: nextMeta()
        )
        subjects[subject.id] = subject
        return subject
    }

    func updateSubject(_ subject: SubjectDTO) async throws -> SubjectDTO {
        try checkError()
        subjects[subject.id] = subject
        return subject
    }

    func deleteSubject(id: UUID) async throws {
        try checkError()
        subjects.removeValue(forKey: id)
    }

    func fetchBoards(subjectID: UUID?, includeArchived: Bool) async throws -> [StudyBoardDTO] {
        try checkError()
        return boards.values
            .filter {
                !$0.metadata.isDeleted
                    && (includeArchived || !$0.isArchived)
                    && (subjectID == nil || $0.subjectID == subjectID)
            }
            .sorted { $0.sortOrder < $1.sortOrder }
    }

    func createBoard(title: String, subjectID: UUID?, defaultView: BoardViewMode) async throws -> StudyBoardDTO {
        try checkError()
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw StudyWorkspaceError.emptyTitle(entity: "Board") }
        let board = StudyBoardDTO(
            subjectID: subjectID,
            title: trimmed,
            defaultView: defaultView,
            sortOrder: SortOrderCalculator.nextOrder(after: boards.values.map(\.sortOrder).max()),
            metadata: nextMeta()
        )
        boards[board.id] = board

        let defaultKinds: [(BoardColumnKind, Bool)] = [
            (.backlog, false), (.planned, false), (.inProgress, false), (.review, false), (.done, true)
        ]
        for (idx, entry) in defaultKinds.enumerated() {
            let col = BoardColumnDTO(
                boardID: board.id,
                title: entry.0.defaultTitle,
                kind: entry.0,
                isDoneColumn: entry.1,
                sortOrder: Double(idx + 1) * 100,
                metadata: nextMeta()
            )
            columns[col.id] = col
        }
        return board
    }

    func updateBoard(_ board: StudyBoardDTO) async throws -> StudyBoardDTO {
        try checkError()
        boards[board.id] = board
        return board
    }

    func deleteBoard(id: UUID) async throws {
        try checkError()
        boards.removeValue(forKey: id)
    }

    func fetchColumns(boardID: UUID) async throws -> [BoardColumnDTO] {
        try checkError()
        return columns.values.filter { $0.boardID == boardID && !$0.metadata.isDeleted }.sorted { $0.sortOrder < $1.sortOrder }
    }

    func createColumn(boardID: UUID, title: String, kind: BoardColumnKind, isDoneColumn: Bool) async throws -> BoardColumnDTO {
        try checkError()
        let col = BoardColumnDTO(
            boardID: boardID,
            title: title,
            kind: kind,
            isDoneColumn: isDoneColumn,
            sortOrder: SortOrderCalculator.nextOrder(after: columns.values.filter { $0.boardID == boardID }.map(\.sortOrder).max()),
            metadata: nextMeta()
        )
        columns[col.id] = col
        return col
    }

    func renameColumn(id: UUID, title: String) async throws -> BoardColumnDTO {
        try checkError()
        guard var col = columns[id] else { throw StudyWorkspaceError.notFound(entity: "Column", id: id) }
        col.title = title
        columns[id] = col
        return col
    }

    func reorderColumns(boardID: UUID, orderedIDs: [UUID]) async throws {
        try checkError()
        for (index, id) in orderedIDs.enumerated() {
            if var col = columns[id], col.boardID == boardID {
                col.sortOrder = Double(index + 1) * 100
                columns[id] = col
            }
        }
    }

    func deleteColumn(id: UUID) async throws {
        try checkError()
        columns.removeValue(forKey: id)
        for itemID in items.keys where items[itemID]?.columnID == id {
            items[itemID]?.columnID = nil
        }
    }

    func fetchItems(boardID: UUID) async throws -> [StudyItemDTO] {
        try checkError()
        return items.values
            .filter { $0.boardID == boardID }
            .map(hydratedItem)
            .sorted { $0.sortOrder < $1.sortOrder }
    }

    func fetchAllItems() async throws -> [StudyItemDTO] {
        try checkError()
        return items.values.map(hydratedItem).sorted { $0.sortOrder < $1.sortOrder }
    }

    func fetchTasks(subjectID: UUID?) async throws -> [StudyTaskDTO] {
        try checkError()
        return tasks.values.filter { subjectID == nil || $0.subjectID == subjectID }.sorted { $0.sortOrder < $1.sortOrder }
    }

    func createCard(_ input: CreateCardInput) async throws -> StudyItemDTO {
        try checkError()
        let isDone = input.columnID.flatMap { columns[$0]?.isDoneColumn } ?? false
        let order = SortOrderCalculator.nextOrder(after: items.values.map(\.sortOrder).max())
        let task = StudyTaskDTO(
            subjectID: input.subjectID,
            title: input.title,
            isCompleted: isDone,
            completedAt: isDone ? now : nil,
            dueDate: input.dueDate,
            plannedMinutes: input.plannedMinutes,
            priority: input.priority,
            sortOrder: order,
            metadata: nextMeta()
        )
        tasks[task.id] = task
        let item = StudyItemDTO(
            boardID: input.boardID,
            columnID: input.columnID,
            taskID: task.id,
            title: input.title,
            details: input.details,
            kind: input.kind,
            priority: input.priority,
            tags: input.tags,
            sortOrder: order,
            metadata: nextMeta(),
            task: task,
            subtasks: []
        )
        items[item.id] = item
        return hydratedItem(item)
    }

    func updateCard(_ input: UpdateCardInput) async throws -> StudyItemDTO {
        try checkError()
        guard var item = items[input.itemID] else { throw StudyWorkspaceError.notFound(entity: "Card", id: input.itemID) }
        item.title = input.title
        item.details = input.details
        item.columnID = input.columnID
        item.kind = input.kind
        item.priority = input.priority
        item.tags = input.tags
        if let taskID = item.taskID, var task = tasks[taskID] {
            task.title = input.title
            task.subjectID = input.subjectID
            task.dueDate = input.dueDate
            task.plannedMinutes = input.plannedMinutes
            task.priority = input.priority
            tasks[taskID] = task
        }
        items[item.id] = item
        return hydratedItem(item)
    }

    func moveCard(itemID: UUID, toColumnID: UUID?, targetSortOrder: Double?) async throws -> StudyItemDTO {
        try checkError()
        guard var item = items[itemID] else { throw StudyWorkspaceError.notFound(entity: "Card", id: itemID) }
        let prevDone = item.columnID.flatMap { columns[$0]?.isDoneColumn } ?? false
        let nextDone = toColumnID.flatMap { columns[$0]?.isDoneColumn } ?? false
        item.columnID = toColumnID
        if let targetSortOrder { item.sortOrder = targetSortOrder }
        items[itemID] = item
        if let taskID = item.taskID, var task = tasks[taskID] {
            if nextDone { task.isCompleted = true } else if prevDone { task.isCompleted = false }
            tasks[taskID] = task
        }
        return hydratedItem(item)
    }

    func reorderCards(boardID: UUID, columnID: UUID?, orderedItemIDs: [UUID]) async throws {
        try checkError()
        for (index, id) in orderedItemIDs.enumerated() {
            if var item = items[id], item.boardID == boardID, item.columnID == columnID {
                item.sortOrder = Double(index + 1) * 100
                items[id] = item
            }
        }
    }

    func setTaskCompleted(taskID: UUID, isCompleted: Bool) async throws -> StudyTaskDTO {
        try checkError()
        guard var task = tasks[taskID] else { throw StudyWorkspaceError.notFound(entity: "Task", id: taskID) }
        task.isCompleted = isCompleted
        tasks[taskID] = task
        if let item = items.values.first(where: { $0.taskID == taskID }) {
            let cols = columns.values.filter { $0.boardID == item.boardID }.sorted { $0.sortOrder < $1.sortOrder }
            if isCompleted, let done = cols.first(where: \.isDoneColumn) {
                items[item.id]?.columnID = done.id
            } else if !isCompleted, let open = cols.first(where: { !$0.isDoneColumn }) {
                items[item.id]?.columnID = open.id
            }
        }
        return task
    }

    func addSubtask(parentTaskID: UUID, title: String) async throws -> StudyTaskDTO {
        try checkError()
        let subtask = StudyTaskDTO(
            parentTaskID: parentTaskID,
            title: title,
            sortOrder: SortOrderCalculator.nextOrder(after: tasks.values.map(\.sortOrder).max()),
            metadata: nextMeta()
        )
        tasks[subtask.id] = subtask
        return subtask
    }

    func deleteSubtask(id: UUID) async throws {
        try checkError()
        tasks.removeValue(forKey: id)
    }

    func deleteCard(itemID: UUID, deleteUnderlyingTask: Bool) async throws {
        try checkError()
        if deleteUnderlyingTask, let taskID = items[itemID]?.taskID {
            tasks.removeValue(forKey: taskID)
        }
        items.removeValue(forKey: itemID)
    }

    private func hydratedItem(_ item: StudyItemDTO) -> StudyItemDTO {
        var copy = item
        if let taskID = item.taskID {
            copy.task = tasks[taskID]
            copy.subtasks = tasks.values.filter { $0.parentTaskID == taskID }.sorted { $0.sortOrder < $1.sortOrder }
        }
        return copy
    }
}

@MainActor
final class StudyWorkspaceViewModelTests: XCTestCase {
    func testSubjectsViewModelCreatePresetArchiveAndDelete() async {
        let repo = MockStudyWorkspaceRepository()
        let viewModel = SubjectsViewModel(repository: repo)

        await viewModel.load()
        XCTAssertTrue(viewModel.summaries.isEmpty)
        XCTAssertEqual(viewModel.availablePresets.count, SubjectsViewModel.presetSubjects.count)

        await viewModel.createPresetSubject(name: "Operating Systems", symbolName: "cpu", colorToken: "blue")
        XCTAssertEqual(viewModel.summaries.count, 1)
        XCTAssertEqual(viewModel.availablePresets.count, SubjectsViewModel.presetSubjects.count - 1)

        let subject = viewModel.summaries[0].subject
        await viewModel.toggleArchived(subject)
        XCTAssertTrue(viewModel.summaries.isEmpty)

        await viewModel.setShowArchived(true)
        XCTAssertEqual(viewModel.summaries.count, 1)
        XCTAssertTrue(viewModel.summaries[0].subject.isArchived)

        await viewModel.deleteSubject(id: subject.id)
        XCTAssertTrue(viewModel.summaries.isEmpty)
    }

    func testSubjectsViewModelSurfacesRepositoryErrorsExplicitly() async {
        let repo = MockStudyWorkspaceRepository()
        await repo.setInjectedError(StudyWorkspaceError.persistenceFailed("disk full"))
        let viewModel = SubjectsViewModel(repository: repo)

        await viewModel.load()
        XCTAssertNotNil(viewModel.errorMessage)
        XCTAssertTrue(viewModel.errorMessage?.contains("disk full") == true)

        viewModel.dismissError()
        XCTAssertNil(viewModel.errorMessage)
    }

    func testBoardsHubViewModelTracksCountsAndCreatesScopedBoards() async throws {
        let repo = MockStudyWorkspaceRepository()
        let subject = try await repo.createSubject(CreateSubjectInput(name: "DSA"))
        let hub = BoardsHubViewModel(repository: repo, scopedSubject: subject)

        await hub.load()
        XCTAssertTrue(hub.boards.isEmpty)

        let board = await hub.createBoard(title: "DSA Preparation", subjectID: nil, defaultView: .list)
        XCTAssertNotNil(board)
        XCTAssertEqual(board?.subjectID, subject.id)
        XCTAssertEqual(hub.cardSummary(for: board!.id), "No cards")

        let detail = hub.makeBoardDetailViewModel(for: board!)
        await detail.load()
        _ = await detail.createCard(CreateCardInput(boardID: board!.id, columnID: detail.columns.first?.id, title: "Two Sum"))
        await hub.load()
        XCTAssertEqual(hub.cardSummary(for: board!.id), "0/1 completed")
    }

    func testBoardDetailViewModelKanbanListFilteringAndSubtasks() async throws {
        let repo = MockStudyWorkspaceRepository()
        let os = try await repo.createSubject(CreateSubjectInput(name: "Operating Systems"))
        let board = try await repo.createBoard(title: "CS Fundamentals", subjectID: os.id, defaultView: .kanban)
        let detail = BoardDetailViewModel(board: board, repository: repo)

        await detail.load()
        XCTAssertEqual(detail.columns.count, 5)
        XCTAssertEqual(detail.viewMode, .kanban)

        let planned = try XCTUnwrap(detail.columns.first { $0.kind == .planned })
        let created = await detail.createCard(
            CreateCardInput(
                boardID: board.id,
                columnID: planned.id,
                subjectID: os.id,
                title: "Deadlocks Lecture",
                priority: .high,
                tags: ["os", "sync"]
            ),
            initialSubtaskTitles: ["Banker's Algorithm"]
        )
        XCTAssertTrue(created)
        XCTAssertEqual(detail.totalItemCount, 1)
        XCTAssertEqual(detail.allItems.first?.subtasks.count, 1)

        // Toggle view mode persists on board.
        await detail.updateViewMode(.list)
        XCTAssertEqual(detail.viewMode, .list)
        XCTAssertEqual(detail.board.defaultView, .list)

        // Toggle subtask and card completion.
        let subtask = try XCTUnwrap(detail.allItems.first?.subtasks.first)
        _ = await detail.toggleSubtask(subtask)
        XCTAssertEqual(detail.allItems.first?.subtasks.first?.isCompleted, true)

        let card = try XCTUnwrap(detail.allItems.first)
        await detail.toggleCompletion(for: card)
        XCTAssertEqual(detail.completedItemCount, 1)

        // Search filter matches tag and completion filter works.
        detail.filter.searchQuery = "sync"
        detail.filter.completion = .completed
        XCTAssertEqual(detail.filteredItems.count, 1)

        detail.filter.completion = .active
        XCTAssertEqual(detail.filteredItems.count, 0)

        detail.clearFilters()
        XCTAssertEqual(detail.filteredItems.count, 1)
    }
}
