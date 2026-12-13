import Foundation

/// Persistence boundary for the Milestone 2 Study Workspace (Subjects, Boards, Columns, Cards, and canonical Tasks).
public protocol StudyWorkspaceRepository: Sendable {
    // MARK: - Subjects

    func fetchSubjectSummaries(includeArchived: Bool) async throws -> [SubjectSummary]
    func createSubject(_ input: CreateSubjectInput) async throws -> SubjectDTO
    func updateSubject(_ subject: SubjectDTO) async throws -> SubjectDTO
    func deleteSubject(id: UUID) async throws

    // MARK: - Boards

    func fetchBoards(subjectID: UUID?, includeArchived: Bool) async throws -> [StudyBoardDTO]
    func createBoard(title: String, subjectID: UUID?, defaultView: BoardViewMode) async throws -> StudyBoardDTO
    func updateBoard(_ board: StudyBoardDTO) async throws -> StudyBoardDTO
    func deleteBoard(id: UUID) async throws

    // MARK: - Columns

    func fetchColumns(boardID: UUID) async throws -> [BoardColumnDTO]
    func createColumn(
        boardID: UUID,
        title: String,
        kind: BoardColumnKind,
        isDoneColumn: Bool
    ) async throws -> BoardColumnDTO
    func renameColumn(id: UUID, title: String) async throws -> BoardColumnDTO
    func reorderColumns(boardID: UUID, orderedIDs: [UUID]) async throws
    func deleteColumn(id: UUID) async throws

    // MARK: - Cards & Canonical Tasks

    func fetchItems(boardID: UUID) async throws -> [StudyItemDTO]
    func fetchAllItems() async throws -> [StudyItemDTO]
    func fetchTasks(subjectID: UUID?) async throws -> [StudyTaskDTO]
    func createCard(_ input: CreateCardInput) async throws -> StudyItemDTO
    func updateCard(_ input: UpdateCardInput) async throws -> StudyItemDTO
    func moveCard(itemID: UUID, toColumnID: UUID?, targetSortOrder: Double?) async throws -> StudyItemDTO
    func reorderCards(boardID: UUID, columnID: UUID?, orderedItemIDs: [UUID]) async throws
    func setTaskCompleted(taskID: UUID, isCompleted: Bool) async throws -> StudyTaskDTO
    func addSubtask(parentTaskID: UUID, title: String) async throws -> StudyTaskDTO
    func deleteSubtask(id: UUID) async throws
    func deleteCard(itemID: UUID, deleteUnderlyingTask: Bool) async throws
}
