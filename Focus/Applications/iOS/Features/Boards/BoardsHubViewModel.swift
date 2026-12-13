import FocusCore
import Foundation
import Observation

@MainActor
@Observable
final class BoardsHubViewModel {
    static let presetBoardTitles: [String] = [
        "CS Fundamentals",
        "DSA Preparation",
        "Interview Preparation",
        "Revision",
        "Personal Learning",
    ]

    let scopedSubject: SubjectDTO?

    private(set) var boards: [StudyBoardDTO] = []
    private(set) var subjects: [SubjectDTO] = []
    private(set) var subjectsByID: [UUID: SubjectDTO] = [:]
    private(set) var cardCountsByBoardID: [UUID: (total: Int, completed: Int)] = [:]
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    @ObservationIgnored private let repository: any StudyWorkspaceRepository

    init(repository: any StudyWorkspaceRepository, scopedSubject: SubjectDTO? = nil) {
        self.repository = repository
        self.scopedSubject = scopedSubject
    }

    var availablePresetTitles: [String] {
        let existing = Set(boards.map { $0.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
        return Self.presetBoardTitles.filter { !existing.contains($0.lowercased()) }
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            async let loadedBoards = repository.fetchBoards(subjectID: scopedSubject?.id, includeArchived: false)
            async let loadedSummaries = repository.fetchSubjectSummaries(includeArchived: false)
            async let loadedItems = repository.fetchAllItems()

            let (fetchedBoards, fetchedSummaries, fetchedItems) = try await (loadedBoards, loadedSummaries, loadedItems)
            boards = fetchedBoards
            subjects = fetchedSummaries.map(\.subject)
            subjectsByID = Dictionary(uniqueKeysWithValues: subjects.map { ($0.id, $0) })

            var counts: [UUID: (total: Int, completed: Int)] = [:]
            for item in fetchedItems {
                var current = counts[item.boardID] ?? (0, 0)
                current.total += 1
                if item.isCompleted {
                    current.completed += 1
                }
                counts[item.boardID] = current
            }
            cardCountsByBoardID = counts
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @discardableResult
    func createBoard(
        title: String,
        subjectID: UUID?,
        defaultView: BoardViewMode = .kanban
    ) async -> StudyBoardDTO? {
        do {
            let resolvedSubjectID = subjectID ?? scopedSubject?.id
            let board = try await repository.createBoard(
                title: title,
                subjectID: resolvedSubjectID,
                defaultView: defaultView
            )
            errorMessage = nil
            await load()
            return board
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func deleteBoard(id: UUID) async {
        do {
            try await repository.deleteBoard(id: id)
            errorMessage = nil
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func subjectName(for board: StudyBoardDTO) -> String? {
        guard let subjectID = board.subjectID else { return nil }
        return subjectsByID[subjectID]?.name
    }

    func cardSummary(for boardID: UUID) -> String {
        let counts = cardCountsByBoardID[boardID] ?? (0, 0)
        guard counts.total > 0 else { return "No cards" }
        return "\(counts.completed)/\(counts.total) completed"
    }

    func makeBoardDetailViewModel(for board: StudyBoardDTO) -> BoardDetailViewModel {
        BoardDetailViewModel(board: board, repository: repository)
    }

    func dismissError() {
        errorMessage = nil
    }
}
