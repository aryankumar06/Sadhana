import FocusCore
import Foundation
import SwiftData

/// SwiftData-backed local-first repository for the Milestone 2 Study Workspace.
///
/// Conforms to `ModelActor` with a custom initializer so clock and origin device ID can be injected cleanly
/// under Swift 6 strict concurrency. Never exposes `@Model` instances outside this actor.
actor SwiftDataStudyWorkspaceRepository: ModelActor, StudyWorkspaceRepository {
    nonisolated let modelContainer: ModelContainer
    nonisolated let modelExecutor: any ModelExecutor

    private let clock: any FocusClock
    private let originDeviceID: String

    init(
        modelContainer: ModelContainer,
        clock: any FocusClock = SystemFocusClock(),
        originDeviceID: String = OriginDeviceIdentifier.current()
    ) {
        self.modelContainer = modelContainer
        let context = ModelContext(modelContainer)
        self.modelExecutor = DefaultSerialModelExecutor(modelContext: context)
        self.clock = clock
        self.originDeviceID = originDeviceID
    }

    // MARK: - Subjects

    func fetchSubjectSummaries(includeArchived: Bool) async throws -> [SubjectSummary] {
        let subjects = try fetchActiveSubjects()
            .filter { includeArchived || !$0.isArchived }
            .sorted(by: Self.sortByOrderThenID)
        let boards = try fetchActiveBoards()
        let tasks = try fetchActiveTasks()

        return subjects.map { subject in
            let subjectBoards = boards.filter { $0.subject?.id == subject.id && !$0.isArchived }
            let subjectTasks = tasks.filter { $0.subject?.id == subject.id && $0.parent == nil }
            let completedCount = subjectTasks.filter(\.isCompleted).count
            return SubjectSummary(
                subject: Self.mapSubject(subject),
                boardCount: subjectBoards.count,
                totalTaskCount: subjectTasks.count,
                completedTaskCount: completedCount
            )
        }
    }

    func createSubject(_ input: CreateSubjectInput) async throws -> SubjectDTO {
        let name = input.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            throw StudyWorkspaceError.emptyTitle(entity: "Subject")
        }

        let now = clock.now
        let maxOrder = try fetchActiveSubjects().map(\.sortOrder).max()
        let record = SubjectRecord(
            createdAt: now,
            updatedAt: now,
            originDeviceID: originDeviceID,
            name: name,
            details: input.details.trimmingCharacters(in: .whitespacesAndNewlines),
            colorToken: input.colorToken,
            symbolName: input.symbolName,
            priorityRaw: input.priority.rawValue,
            targetCompletionDate: input.targetCompletionDate,
            targetStudyHours: input.targetStudyHours,
            sortOrder: SortOrderCalculator.nextOrder(after: maxOrder)
        )
        modelContext.insert(record)
        try saveContext()
        return Self.mapSubject(record)
    }

    func updateSubject(_ subject: SubjectDTO) async throws -> SubjectDTO {
        let name = subject.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            throw StudyWorkspaceError.emptyTitle(entity: "Subject")
        }
        guard let record = try findActiveSubject(id: subject.id) else {
            throw StudyWorkspaceError.notFound(entity: "Subject", id: subject.id)
        }

        record.name = name
        record.details = subject.details.trimmingCharacters(in: .whitespacesAndNewlines)
        record.colorToken = subject.colorToken
        record.symbolName = subject.symbolName
        record.priorityRaw = subject.priority.rawValue
        record.targetCompletionDate = subject.targetCompletionDate
        record.targetStudyHours = subject.targetStudyHours
        record.sortOrder = subject.sortOrder
        record.isArchived = subject.isArchived
        touch(record)

        try saveContext()
        return Self.mapSubject(record)
    }

    func deleteSubject(id: UUID) async throws {
        guard let subject = try findActiveSubject(id: id) else {
            throw StudyWorkspaceError.notFound(entity: "Subject", id: id)
        }
        let now = clock.now

        for board in (subject.boards ?? []) where !board.isDeleted {
            PersistenceRecordHelpers.tombstoneBoardTree(board, at: now, originDeviceID: originDeviceID)
        }
        for lecture in (subject.lectures ?? []) where !lecture.isDeleted {
            PersistenceRecordHelpers.tombstoneLectureTree(lecture, at: now, originDeviceID: originDeviceID)
        }
        for note in (subject.notes ?? []) where !note.isDeleted {
            PersistenceRecordHelpers.tombstoneNoteTree(note, at: now, originDeviceID: originDeviceID)
        }
        for task in (subject.tasks ?? []) where !task.isDeleted {
            task.subject = nil
            touch(task, at: now)
        }
        for sheet in (subject.dsaSheets ?? []) where !sheet.isDeleted {
            sheet.subject = nil
            touch(sheet, at: now)
        }
        tombstone(subject, at: now)
        try saveContext()
    }

    // MARK: - Boards

    func fetchBoards(subjectID: UUID?, includeArchived: Bool) async throws -> [StudyBoardDTO] {
        let boards = try fetchActiveBoards()
            .filter { board in
                if !includeArchived, board.isArchived { return false }
                if let subjectID, board.subject?.id != subjectID { return false }
                return true
            }
            .sorted(by: Self.sortByOrderThenID)
        return boards.map(Self.mapBoard)
    }

    func createBoard(
        title: String,
        subjectID: UUID?,
        defaultView: BoardViewMode
    ) async throws -> StudyBoardDTO {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw StudyWorkspaceError.emptyTitle(entity: "Board")
        }

        let subject: SubjectRecord?
        if let subjectID {
            guard let found = try findActiveSubject(id: subjectID) else {
                throw StudyWorkspaceError.notFound(entity: "Subject", id: subjectID)
            }
            subject = found
        } else {
            subject = nil
        }

        let now = clock.now
        let maxOrder = try fetchActiveBoards().map(\.sortOrder).max()
        let board = StudyBoardRecord(
            createdAt: now,
            updatedAt: now,
            originDeviceID: originDeviceID,
            title: trimmed,
            defaultViewRaw: defaultView.rawValue,
            sortOrder: SortOrderCalculator.nextOrder(after: maxOrder),
            subject: subject
        )
        modelContext.insert(board)

        let defaults: [(BoardColumnKind, Bool)] = [
            (.backlog, false),
            (.planned, false),
            (.inProgress, false),
            (.review, false),
            (.done, true),
        ]
        for (index, entry) in defaults.enumerated() {
            let column = BoardColumnRecord(
                createdAt: now,
                updatedAt: now,
                originDeviceID: originDeviceID,
                title: entry.0.defaultTitle,
                kindRaw: entry.0.rawValue,
                isDoneColumn: entry.1,
                sortOrder: Double(index + 1) * SortOrderCalculator.defaultStep,
                board: board
            )
            modelContext.insert(column)
        }

        try saveContext()
        return Self.mapBoard(board)
    }

    func updateBoard(_ board: StudyBoardDTO) async throws -> StudyBoardDTO {
        let trimmed = board.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw StudyWorkspaceError.emptyTitle(entity: "Board")
        }
        guard let record = try findActiveBoard(id: board.id) else {
            throw StudyWorkspaceError.notFound(entity: "Board", id: board.id)
        }

        if let subjectID = board.subjectID {
            guard let subject = try findActiveSubject(id: subjectID) else {
                throw StudyWorkspaceError.notFound(entity: "Subject", id: subjectID)
            }
            record.subject = subject
        } else {
            record.subject = nil
        }

        record.title = trimmed
        record.defaultViewRaw = board.defaultView.rawValue
        record.sortOrder = board.sortOrder
        record.isArchived = board.isArchived
        touch(record)

        try saveContext()
        return Self.mapBoard(record)
    }

    func deleteBoard(id: UUID) async throws {
        guard let board = try findActiveBoard(id: id) else {
            throw StudyWorkspaceError.notFound(entity: "Board", id: id)
        }
        tombstoneBoardTree(board, at: clock.now)
        try saveContext()
    }

    // MARK: - Columns

    func fetchColumns(boardID: UUID) async throws -> [BoardColumnDTO] {
        let columns = try fetchActiveColumns(boardID: boardID)
            .sorted(by: Self.sortByOrderThenID)
        return columns.map(Self.mapColumn)
    }

    func createColumn(
        boardID: UUID,
        title: String,
        kind: BoardColumnKind,
        isDoneColumn: Bool
    ) async throws -> BoardColumnDTO {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw StudyWorkspaceError.emptyTitle(entity: "Column")
        }
        guard let board = try findActiveBoard(id: boardID) else {
            throw StudyWorkspaceError.notFound(entity: "Board", id: boardID)
        }

        let existing = try fetchActiveColumns(boardID: boardID)
        if isDoneColumn, existing.contains(where: \.isDoneColumn) {
            throw StudyWorkspaceError.invalidOperation("A board can only have one Completed column.")
        }

        let now = clock.now
        let maxOrder = existing.map(\.sortOrder).max()
        let column = BoardColumnRecord(
            createdAt: now,
            updatedAt: now,
            originDeviceID: originDeviceID,
            title: trimmed,
            kindRaw: kind.rawValue,
            isDoneColumn: isDoneColumn,
            sortOrder: SortOrderCalculator.nextOrder(after: maxOrder),
            board: board
        )
        modelContext.insert(column)
        try saveContext()
        return Self.mapColumn(column)
    }

    func renameColumn(id: UUID, title: String) async throws -> BoardColumnDTO {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw StudyWorkspaceError.emptyTitle(entity: "Column")
        }
        guard let column = try findActiveColumn(id: id) else {
            throw StudyWorkspaceError.notFound(entity: "Column", id: id)
        }
        column.title = trimmed
        touch(column)
        try saveContext()
        return Self.mapColumn(column)
    }

    func reorderColumns(boardID: UUID, orderedIDs: [UUID]) async throws {
        let columns = try fetchActiveColumns(boardID: boardID)
        let byID = Dictionary(uniqueKeysWithValues: columns.map { ($0.id, $0) })
        let orders = SortOrderCalculator.rebalancedOrders(count: orderedIDs.count)
        let now = clock.now

        for (index, id) in orderedIDs.enumerated() {
            guard let column = byID[id] else { continue }
            column.sortOrder = orders[index]
            touch(column, at: now)
        }
        try saveContext()
    }

    func deleteColumn(id: UUID) async throws {
        guard let column = try findActiveColumn(id: id) else {
            throw StudyWorkspaceError.notFound(entity: "Column", id: id)
        }
        let now = clock.now

        let fallbackColumn: BoardColumnRecord?
        if let boardID = column.board?.id {
            let siblings = try fetchActiveColumns(boardID: boardID).sorted(by: Self.sortByOrderThenID)
            if let idx = siblings.firstIndex(where: { $0.id == id }) {
                if idx > 0 {
                    fallbackColumn = siblings[idx - 1]
                } else if idx + 1 < siblings.count {
                    fallbackColumn = siblings[idx + 1]
                } else {
                    fallbackColumn = nil
                }
            } else {
                fallbackColumn = nil
            }
        } else {
            fallbackColumn = nil
        }

        let items = (column.items ?? []).filter { !$0.isDeleted }.sorted(by: Self.sortByOrderThenID)
        var nextOrder = (fallbackColumn?.items?.filter { !$0.isDeleted }.map(\.sortOrder).max())
        for item in items {
            item.column = fallbackColumn
            let order = SortOrderCalculator.nextOrder(after: nextOrder)
            item.sortOrder = order
            nextOrder = order
            touch(item, at: now)

            if let task = item.task, !task.isDeleted {
                let targetDone = fallbackColumn?.isDoneColumn ?? false
                if targetDone != task.isCompleted {
                    task.isCompleted = targetDone
                    task.completedAt = targetDone ? now : nil
                    touch(task, at: now)
                }
            }
        }

        tombstone(column, at: now)
        try saveContext()
    }

    // MARK: - Cards & Canonical Tasks

    func fetchItems(boardID: UUID) async throws -> [StudyItemDTO] {
        let items = try fetchActiveItems(boardID: boardID).sorted(by: Self.sortByOrderThenID)
        return items.map(Self.mapItem)
    }

    func fetchAllItems() async throws -> [StudyItemDTO] {
        let items = try fetchActiveItems(boardID: nil).sorted(by: Self.sortByOrderThenID)
        return items.map(Self.mapItem)
    }

    func fetchTasks(subjectID: UUID?) async throws -> [StudyTaskDTO] {
        let tasks = try fetchActiveTasks()
            .filter { task in
                if let subjectID, task.subject?.id != subjectID { return false }
                return true
            }
            .sorted(by: Self.sortByOrderThenID)
        return tasks.map(Self.mapTask)
    }

    func createCard(_ input: CreateCardInput) async throws -> StudyItemDTO {
        let title = input.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else {
            throw StudyWorkspaceError.emptyTitle(entity: "Card")
        }
        guard let board = try findActiveBoard(id: input.boardID) else {
            throw StudyWorkspaceError.notFound(entity: "Board", id: input.boardID)
        }

        let column: BoardColumnRecord?
        if let columnID = input.columnID {
            guard let found = try findActiveColumn(id: columnID), found.board?.id == board.id else {
                throw StudyWorkspaceError.notFound(entity: "Column", id: columnID)
            }
            column = found
        } else {
            column = try fetchActiveColumns(boardID: board.id).sorted(by: Self.sortByOrderThenID).first
        }

        let resolvedSubject: SubjectRecord?
        if let subjectID = input.subjectID {
            guard let found = try findActiveSubject(id: subjectID) else {
                throw StudyWorkspaceError.notFound(entity: "Subject", id: subjectID)
            }
            resolvedSubject = found
        } else {
            resolvedSubject = board.subject
        }

        let now = clock.now
        let maxOrder = try fetchActiveItems(boardID: board.id)
            .filter { $0.column?.id == column?.id }
            .map(\.sortOrder)
            .max()
        let nextOrder = SortOrderCalculator.nextOrder(after: maxOrder)
        let isCompleted = column?.isDoneColumn ?? false

        let task = StudyTaskRecord(
            createdAt: now,
            updatedAt: now,
            originDeviceID: originDeviceID,
            title: title,
            isCompleted: isCompleted,
            completedAt: isCompleted ? now : nil,
            dueDate: input.dueDate,
            plannedMinutes: max(0, input.plannedMinutes),
            priorityRaw: input.priority.rawValue,
            sortOrder: nextOrder,
            subject: resolvedSubject
        )
        let item = StudyItemRecord(
            createdAt: now,
            updatedAt: now,
            originDeviceID: originDeviceID,
            title: title,
            details: input.details.trimmingCharacters(in: .whitespacesAndNewlines),
            kindRaw: input.kind.rawValue,
            priorityRaw: input.priority.rawValue,
            tagsText: SortOrderCalculator.formatTags(input.tags),
            sortOrder: nextOrder,
            board: board,
            column: column,
            task: task
        )
        task.card = item

        modelContext.insert(task)
        modelContext.insert(item)
        try saveContext()
        return Self.mapItem(item)
    }

    func updateCard(_ input: UpdateCardInput) async throws -> StudyItemDTO {
        let title = input.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else {
            throw StudyWorkspaceError.emptyTitle(entity: "Card")
        }
        guard let item = try findActiveItem(id: input.itemID) else {
            throw StudyWorkspaceError.notFound(entity: "Card", id: input.itemID)
        }

        let resolvedSubject: SubjectRecord?
        if let subjectID = input.subjectID {
            guard let found = try findActiveSubject(id: subjectID) else {
                throw StudyWorkspaceError.notFound(entity: "Subject", id: subjectID)
            }
            resolvedSubject = found
        } else {
            resolvedSubject = nil
        }

        let targetColumn: BoardColumnRecord?
        if let columnID = input.columnID {
            guard let found = try findActiveColumn(id: columnID), found.board?.id == item.board?.id else {
                throw StudyWorkspaceError.notFound(entity: "Column", id: columnID)
            }
            targetColumn = found
        } else {
            targetColumn = nil
        }

        let now = clock.now
        let previousDone = item.column?.isDoneColumn ?? false
        let targetDone = targetColumn?.isDoneColumn ?? false

        item.title = title
        item.details = input.details.trimmingCharacters(in: .whitespacesAndNewlines)
        item.kindRaw = input.kind.rawValue
        item.priorityRaw = input.priority.rawValue
        item.tagsText = SortOrderCalculator.formatTags(input.tags)
        if item.column?.id != targetColumn?.id {
            let maxOrder = try fetchActiveItems(boardID: item.board?.id)
                .filter { $0.column?.id == targetColumn?.id }
                .map(\.sortOrder)
                .max()
            item.column = targetColumn
            item.sortOrder = SortOrderCalculator.nextOrder(after: maxOrder)
        }
        touch(item, at: now)

        if let task = item.task, !task.isDeleted {
            task.title = title
            task.subject = resolvedSubject
            task.dueDate = input.dueDate
            task.plannedMinutes = max(0, input.plannedMinutes)
            task.priorityRaw = input.priority.rawValue
            if targetDone && !task.isCompleted {
                task.isCompleted = true
                task.completedAt = now
            } else if previousDone && !targetDone && task.isCompleted {
                task.isCompleted = false
                task.completedAt = nil
            }
            touch(task, at: now)
        }

        try saveContext()
        return Self.mapItem(item)
    }

    func moveCard(itemID: UUID, toColumnID: UUID?, targetSortOrder: Double?) async throws -> StudyItemDTO {
        guard let item = try findActiveItem(id: itemID) else {
            throw StudyWorkspaceError.notFound(entity: "Card", id: itemID)
        }

        let destinationColumn: BoardColumnRecord?
        if let toColumnID {
            guard let column = try findActiveColumn(id: toColumnID), column.board?.id == item.board?.id else {
                throw StudyWorkspaceError.notFound(entity: "Column", id: toColumnID)
            }
            destinationColumn = column
        } else {
            destinationColumn = nil
        }

        let now = clock.now
        let previousDone = item.column?.isDoneColumn ?? false
        let destinationDone = destinationColumn?.isDoneColumn ?? false

        item.column = destinationColumn
        if let targetSortOrder {
            item.sortOrder = targetSortOrder
        } else {
            let maxOrder = try fetchActiveItems(boardID: item.board?.id)
                .filter { $0.column?.id == destinationColumn?.id && $0.id != item.id }
                .map(\.sortOrder)
                .max()
            item.sortOrder = SortOrderCalculator.nextOrder(after: maxOrder)
        }
        touch(item, at: now)

        if let task = item.task, !task.isDeleted {
            if destinationDone && !task.isCompleted {
                task.isCompleted = true
                task.completedAt = now
                touch(task, at: now)
            } else if previousDone && !destinationDone && task.isCompleted {
                task.isCompleted = false
                task.completedAt = nil
                touch(task, at: now)
            }
        }

        try saveContext()
        return Self.mapItem(item)
    }

    func reorderCards(boardID: UUID, columnID: UUID?, orderedItemIDs: [UUID]) async throws {
        let items = try fetchActiveItems(boardID: boardID).filter { $0.column?.id == columnID }
        let byID = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        let orders = SortOrderCalculator.rebalancedOrders(count: orderedItemIDs.count)
        let now = clock.now

        for (index, id) in orderedItemIDs.enumerated() {
            guard let item = byID[id] else { continue }
            item.sortOrder = orders[index]
            touch(item, at: now)
        }
        try saveContext()
    }

    func setTaskCompleted(taskID: UUID, isCompleted: Bool) async throws -> StudyTaskDTO {
        guard let task = try findActiveTask(id: taskID) else {
            throw StudyWorkspaceError.notFound(entity: "Task", id: taskID)
        }
        let now = clock.now
        try PersistenceRecordHelpers.syncTaskCompletionAndBoardPlacement(
            task: task,
            isCompleted: isCompleted,
            at: now,
            originDeviceID: originDeviceID,
            modelContext: modelContext
        )
        try saveContext()
        return PersistenceRecordHelpers.mapTask(task)
    }

    func addSubtask(parentTaskID: UUID, title: String) async throws -> StudyTaskDTO {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw StudyWorkspaceError.emptyTitle(entity: "Subtask")
        }
        guard let parent = try findActiveTask(id: parentTaskID) else {
            throw StudyWorkspaceError.notFound(entity: "Task", id: parentTaskID)
        }
        guard parent.parent == nil else {
            throw StudyWorkspaceError.subtaskDepthExceeded
        }

        let now = clock.now
        let maxOrder = (parent.subtasks ?? []).filter { !$0.isDeleted }.map(\.sortOrder).max()
        let subtask = StudyTaskRecord(
            createdAt: now,
            updatedAt: now,
            originDeviceID: originDeviceID,
            title: trimmed,
            sortOrder: SortOrderCalculator.nextOrder(after: maxOrder),
            subject: parent.subject,
            parent: parent
        )
        modelContext.insert(subtask)
        try saveContext()
        return Self.mapTask(subtask)
    }

    func deleteSubtask(id: UUID) async throws {
        guard let task = try findActiveTask(id: id), task.parent != nil else {
            throw StudyWorkspaceError.notFound(entity: "Subtask", id: id)
        }
        tombstone(task, at: clock.now)
        try saveContext()
    }

    func deleteCard(itemID: UUID, deleteUnderlyingTask: Bool) async throws {
        guard let item = try findActiveItem(id: itemID) else {
            throw StudyWorkspaceError.notFound(entity: "Card", id: itemID)
        }
        let now = clock.now
        if let task = item.task {
            task.card = nil
            if deleteUnderlyingTask {
                for subtask in (task.subtasks ?? []) where !subtask.isDeleted {
                    tombstone(subtask, at: now)
                }
                tombstone(task, at: now)
            } else {
                touch(task, at: now)
            }
        }
        tombstone(item, at: now)
        try saveContext()
    }

    // MARK: - Private Fetch & Tombstone Helpers

    private func fetchActiveSubjects() throws -> [SubjectRecord] {
        try fetch(FetchDescriptor<SubjectRecord>(predicate: #Predicate { $0.isDeleted == false }))
    }

    private func fetchActiveBoards() throws -> [StudyBoardRecord] {
        try fetch(FetchDescriptor<StudyBoardRecord>(predicate: #Predicate { $0.isDeleted == false }))
    }

    private func fetchActiveColumns(boardID: UUID) throws -> [BoardColumnRecord] {
        let all = try fetch(FetchDescriptor<BoardColumnRecord>(predicate: #Predicate { $0.isDeleted == false }))
        return all.filter { $0.board?.id == boardID }
    }

    private func fetchActiveItems(boardID: UUID?) throws -> [StudyItemRecord] {
        let all = try fetch(FetchDescriptor<StudyItemRecord>(predicate: #Predicate { $0.isDeleted == false }))
        guard let boardID else { return all }
        return all.filter { $0.board?.id == boardID }
    }

    private func fetchActiveTasks() throws -> [StudyTaskRecord] {
        try fetch(FetchDescriptor<StudyTaskRecord>(predicate: #Predicate { $0.isDeleted == false }))
    }

    private func findActiveSubject(id: UUID) throws -> SubjectRecord? {
        try fetch(FetchDescriptor<SubjectRecord>(predicate: #Predicate { $0.id == id && $0.isDeleted == false })).first
    }

    private func findActiveBoard(id: UUID) throws -> StudyBoardRecord? {
        try fetch(FetchDescriptor<StudyBoardRecord>(predicate: #Predicate { $0.id == id && $0.isDeleted == false })).first
    }

    private func findActiveColumn(id: UUID) throws -> BoardColumnRecord? {
        try fetch(FetchDescriptor<BoardColumnRecord>(predicate: #Predicate { $0.id == id && $0.isDeleted == false })).first
    }

    private func findActiveItem(id: UUID) throws -> StudyItemRecord? {
        try fetch(FetchDescriptor<StudyItemRecord>(predicate: #Predicate { $0.id == id && $0.isDeleted == false })).first
    }

    private func findActiveTask(id: UUID) throws -> StudyTaskRecord? {
        try fetch(FetchDescriptor<StudyTaskRecord>(predicate: #Predicate { $0.id == id && $0.isDeleted == false })).first
    }

    private func fetch<T: PersistentModel>(_ descriptor: FetchDescriptor<T>) throws -> [T] {
        do {
            return try modelContext.fetch(descriptor)
        } catch {
            throw StudyWorkspaceError.persistenceFailed(error.localizedDescription)
        }
    }

    private func saveContext() throws {
        guard modelContext.hasChanges else { return }
        do {
            try modelContext.save()
        } catch {
            throw StudyWorkspaceError.persistenceFailed(error.localizedDescription)
        }
    }

    private func tombstoneBoardTree(_ board: StudyBoardRecord, at now: Date) {
        PersistenceRecordHelpers.tombstoneBoardTree(board, at: now, originDeviceID: originDeviceID)
    }

    private func touch(_ record: any WorkspaceModelRecord, at date: Date? = nil) {
        PersistenceRecordHelpers.touch(record, at: date ?? clock.now, originDeviceID: originDeviceID)
    }

    private func tombstone(_ record: any WorkspaceModelRecord, at now: Date) {
        PersistenceRecordHelpers.tombstone(record, at: now, originDeviceID: originDeviceID)
    }

    // MARK: - Sorting & Mapping

    private static func sortByOrderThenID<T: WorkspaceModelRecord>(_ lhs: T, _ rhs: T) -> Bool {
        PersistenceRecordHelpers.sortByOrderThenID(lhs, rhs)
    }

    private static func mapMetadata(_ record: any WorkspaceModelRecord) -> RecordMetadata {
        PersistenceRecordHelpers.mapMetadata(record)
    }

    private static func mapSubject(_ record: SubjectRecord) -> SubjectDTO {
        SubjectDTO(
            id: record.id,
            name: record.name,
            details: record.details,
            colorToken: record.colorToken,
            symbolName: record.symbolName,
            priority: StudyPriority.fromRaw(record.priorityRaw),
            targetCompletionDate: record.targetCompletionDate,
            targetStudyHours: record.targetStudyHours,
            sortOrder: record.sortOrder,
            isArchived: record.isArchived,
            metadata: mapMetadata(record)
        )
    }

    private static func mapBoard(_ record: StudyBoardRecord) -> StudyBoardDTO {
        StudyBoardDTO(
            id: record.id,
            subjectID: record.subject?.isDeleted == false ? record.subject?.id : nil,
            title: record.title,
            defaultView: BoardViewMode.fromRaw(record.defaultViewRaw),
            sortOrder: record.sortOrder,
            isArchived: record.isArchived,
            metadata: mapMetadata(record)
        )
    }

    private static func mapColumn(_ record: BoardColumnRecord) -> BoardColumnDTO {
        BoardColumnDTO(
            id: record.id,
            boardID: record.board?.id ?? UUID(),
            title: record.title,
            kind: BoardColumnKind.fromRaw(record.kindRaw),
            isDoneColumn: record.isDoneColumn,
            sortOrder: record.sortOrder,
            metadata: mapMetadata(record)
        )
    }

    private static func mapTask(_ record: StudyTaskRecord) -> StudyTaskDTO {
        PersistenceRecordHelpers.mapTask(record)
    }

    private static func mapItem(_ record: StudyItemRecord) -> StudyItemDTO {
        PersistenceRecordHelpers.mapItem(record)
    }
}
