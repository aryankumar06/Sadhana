import FocusCore
import Foundation
import Observation

@MainActor
@Observable
final class BoardDetailViewModel {
    private(set) var board: StudyBoardDTO
    private(set) var columns: [BoardColumnDTO] = []
    private(set) var allItems: [StudyItemDTO] = []
    private(set) var subjects: [SubjectDTO] = []
    private(set) var subjectsByID: [UUID: SubjectDTO] = [:]

    var viewMode: BoardViewMode
    var filter = StudyWorkspaceFilter()

    private(set) var isLoading = false
    private(set) var errorMessage: String?

    @ObservationIgnored private let repository: any StudyWorkspaceRepository

    init(board: StudyBoardDTO, repository: any StudyWorkspaceRepository) {
        self.board = board
        self.viewMode = board.defaultView
        self.repository = repository
    }

    var filteredItems: [StudyItemDTO] {
        StudyWorkspaceFilterEngine.filterAndSort(allItems, using: filter)
    }

    var inboxItems: [StudyItemDTO] {
        filteredItems.filter { $0.columnID == nil }
    }

    var totalItemCount: Int { allItems.count }
    var completedItemCount: Int { allItems.filter(\.isCompleted).count }

    func items(in columnID: UUID?) -> [StudyItemDTO] {
        filteredItems.filter { $0.columnID == columnID }
    }

    func subjectName(for subjectID: UUID?) -> String? {
        guard let subjectID else { return nil }
        return subjectsByID[subjectID]?.name
    }

    func columnTitle(for columnID: UUID?) -> String {
        guard let columnID else { return "Unassigned" }
        return columns.first(where: { $0.id == columnID })?.title ?? "Unassigned"
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            async let fetchedColumns = repository.fetchColumns(boardID: board.id)
            async let fetchedItems = repository.fetchItems(boardID: board.id)
            async let fetchedSummaries = repository.fetchSubjectSummaries(includeArchived: false)

            let (cols, items, summaries) = try await (fetchedColumns, fetchedItems, fetchedSummaries)
            columns = cols
            allItems = items
            subjects = summaries.map(\.subject)
            subjectsByID = Dictionary(uniqueKeysWithValues: subjects.map { ($0.id, $0) })
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func updateViewMode(_ mode: BoardViewMode) async {
        viewMode = mode
        var updated = board
        updated.defaultView = mode
        do {
            board = try await repository.updateBoard(updated)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @discardableResult
    func createColumn(title: String) async -> Bool {
        do {
            _ = try await repository.createColumn(
                boardID: board.id,
                title: title,
                kind: .custom,
                isDoneColumn: false
            )
            errorMessage = nil
            await load()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    @discardableResult
    func renameColumn(id: UUID, title: String) async -> Bool {
        do {
            _ = try await repository.renameColumn(id: id, title: title)
            errorMessage = nil
            await load()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func deleteColumn(id: UUID) async {
        do {
            try await repository.deleteColumn(id: id)
            if filter.columnID == id {
                filter.columnID = nil
            }
            errorMessage = nil
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @discardableResult
    func createCard(_ input: CreateCardInput, initialSubtaskTitles: [String] = []) async -> Bool {
        do {
            let created = try await repository.createCard(input)
            if let taskID = created.taskID {
                for title in initialSubtaskTitles {
                    let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else { continue }
                    _ = try await repository.addSubtask(parentTaskID: taskID, title: trimmed)
                }
            }
            errorMessage = nil
            await load()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    @discardableResult
    func updateCard(_ input: UpdateCardInput) async -> Bool {
        do {
            _ = try await repository.updateCard(input)
            errorMessage = nil
            await load()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func moveCard(itemID: UUID, toColumnID: UUID?) async {
        do {
            _ = try await repository.moveCard(itemID: itemID, toColumnID: toColumnID, targetSortOrder: nil)
            errorMessage = nil
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func toggleCompletion(for item: StudyItemDTO) async {
        guard let taskID = item.taskID else { return }
        do {
            _ = try await repository.setTaskCompleted(taskID: taskID, isCompleted: !item.isCompleted)
            errorMessage = nil
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @discardableResult
    func addSubtask(parentTaskID: UUID, title: String) async -> StudyTaskDTO? {
        do {
            let created = try await repository.addSubtask(parentTaskID: parentTaskID, title: title)
            errorMessage = nil
            await load()
            return created
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    @discardableResult
    func toggleSubtask(_ subtask: StudyTaskDTO) async -> StudyTaskDTO? {
        do {
            let updated = try await repository.setTaskCompleted(taskID: subtask.id, isCompleted: !subtask.isCompleted)
            errorMessage = nil
            await load()
            return updated
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func deleteSubtask(id: UUID) async {
        do {
            try await repository.deleteSubtask(id: id)
            errorMessage = nil
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func deleteCard(itemID: UUID, deleteUnderlyingTask: Bool = true) async {
        do {
            try await repository.deleteCard(itemID: itemID, deleteUnderlyingTask: deleteUnderlyingTask)
            errorMessage = nil
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func clearFilters() {
        filter = StudyWorkspaceFilter()
    }
}
