import FocusCore
import Foundation
import Observation

@MainActor
@Observable
final class SubjectsViewModel {
    static let presetSubjects: [(name: String, symbol: String, color: String)] = [
        ("Operating Systems", "cpu", "blue"),
        ("Database Management Systems", "cylinder.split.1x2", "teal"),
        ("Computer Networks", "network", "indigo"),
        ("Object-Oriented Programming", "cube", "green"),
        ("Computer Architecture", "memorychip", "orange"),
        ("Data Structures & Algorithms", "point.3.connected.trianglepath.dotted", "red"),
        ("System Design", "square.stack.3d.up", "gray"),
    ]

    private(set) var summaries: [SubjectSummary] = []
    private(set) var isLoading = false
    private(set) var showArchived = false
    private(set) var errorMessage: String?

    @ObservationIgnored private let repository: any StudyWorkspaceRepository

    init(repository: any StudyWorkspaceRepository) {
        self.repository = repository
    }

    var availablePresets: [(name: String, symbol: String, color: String)] {
        let existingNames = Set(summaries.map { $0.subject.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
        return Self.presetSubjects.filter { !existingNames.contains($0.name.lowercased()) }
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            summaries = try await repository.fetchSubjectSummaries(includeArchived: showArchived)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func setShowArchived(_ value: Bool) async {
        showArchived = value
        await load()
    }

    @discardableResult
    func createSubject(_ input: CreateSubjectInput) async -> Bool {
        do {
            _ = try await repository.createSubject(input)
            errorMessage = nil
            await load()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func createPresetSubject(name: String, symbolName: String, colorToken: String) async {
        await createSubject(
            CreateSubjectInput(
                name: name,
                colorToken: colorToken,
                symbolName: symbolName,
                priority: .medium
            )
        )
    }

    @discardableResult
    func updateSubject(_ subject: SubjectDTO) async -> Bool {
        do {
            _ = try await repository.updateSubject(subject)
            errorMessage = nil
            await load()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func toggleArchived(_ subject: SubjectDTO) async {
        var updated = subject
        updated.isArchived.toggle()
        _ = await updateSubject(updated)
    }

    func deleteSubject(id: UUID) async {
        do {
            try await repository.deleteSubject(id: id)
            errorMessage = nil
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func makeBoardsHubViewModel(for subject: SubjectDTO) -> BoardsHubViewModel {
        BoardsHubViewModel(repository: repository, scopedSubject: subject)
    }

    func dismissError() {
        errorMessage = nil
    }
}
