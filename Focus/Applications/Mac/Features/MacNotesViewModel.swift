import FocusCore
import Foundation
import Observation

@MainActor
@Observable
final class MacNotesViewModel {
    private(set) var notes: [NoteDTO] = []
    private(set) var subjects: [SubjectDTO] = []
    private(set) var lecturesByID: [UUID: LectureDTO] = [:]
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    var searchQuery = ""
    var selectedSubjectID: UUID?

    @ObservationIgnored private let lectureRepository: SwiftDataLectureRepository
    @ObservationIgnored private let workspaceRepository: any StudyWorkspaceRepository
    @ObservationIgnored private var pendingTitleSaves: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var pendingBlockSaves: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var pendingBlockPayloads: [UUID: UpdateNoteBlockInput] = [:]

    init(
        lectureRepository: SwiftDataLectureRepository,
        workspaceRepository: any StudyWorkspaceRepository
    ) {
        self.lectureRepository = lectureRepository
        self.workspaceRepository = workspaceRepository
    }

    var filteredNotes: [NoteDTO] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        return notes.filter { note in
            if let selectedSubjectID, note.subjectID != selectedSubjectID {
                return false
            }
            guard !query.isEmpty else { return true }
            if note.title.localizedCaseInsensitiveContains(query) || note.previewText.localizedCaseInsensitiveContains(query) {
                return true
            }
            return note.blocks.contains { $0.text.localizedCaseInsensitiveContains(query) }
        }
    }

    var pinnedNotes: [NoteDTO] {
        filteredNotes.filter(\.isPinned)
    }

    var unpinnedNotes: [NoteDTO] {
        filteredNotes.filter { !$0.isPinned }
    }

    func subjectName(for subjectID: UUID?) -> String? {
        guard let subjectID else { return nil }
        return subjects.first(where: { $0.id == subjectID })?.name
    }

    func lectureTitle(for lectureID: UUID?) -> String? {
        guard let lectureID else { return nil }
        return lecturesByID[lectureID]?.title
    }

    func lecture(for lectureID: UUID?) -> LectureDTO? {
        guard let lectureID else { return nil }
        return lecturesByID[lectureID]
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            async let loadedNotes = lectureRepository.fetchAllNotes(subjectID: nil)
            async let loadedSubjects = workspaceRepository.fetchSubjectSummaries(includeArchived: false)
            async let loadedLectures = lectureRepository.fetchLectures(subjectID: nil)

            let (fetchedNotes, fetchedSummaries, fetchedLectures) = try await (
                loadedNotes,
                loadedSubjects,
                loadedLectures
            )
            notes = fetchedNotes
            subjects = fetchedSummaries.map(\.subject)
            lecturesByID = Dictionary(uniqueKeysWithValues: fetchedLectures.map { ($0.id, $0) })
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @discardableResult
    func createNote(title: String = "Untitled Note", subjectID: UUID? = nil) async -> NoteDTO? {
        do {
            let resolvedSubjectID = subjectID ?? selectedSubjectID
            let created = try await lectureRepository.createNote(
                lectureID: nil,
                subjectID: resolvedSubjectID,
                title: title
            )
            _ = try? await lectureRepository.addNoteBlock(
                noteID: created.id,
                input: CreateNoteBlockInput(kind: .paragraph, text: "")
            )
            let reloaded = (try? await lectureRepository.fetchNote(id: created.id)) ?? created
            notes.insert(reloaded, at: notes.firstIndex(where: { !$0.isPinned }) ?? notes.count)
            errorMessage = nil
            return reloaded
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func scheduleTitleAutosave(noteID: UUID, newTitle: String) {
        if let idx = notes.firstIndex(where: { $0.id == noteID }) {
            notes[idx].title = newTitle
        }
        pendingTitleSaves[noteID]?.cancel()
        pendingTitleSaves[noteID] = Task { [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(350))
            } catch {
                return
            }
            guard let self else { return }
            self.pendingTitleSaves.removeValue(forKey: noteID)
            let resolved = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !resolved.isEmpty else { return }
            do {
                let updated = try await self.lectureRepository.updateNoteDetails(noteID: noteID, title: resolved)
                if let idx = self.notes.firstIndex(where: { $0.id == noteID }) {
                    self.notes[idx] = updated
                }
                self.errorMessage = nil
            } catch {
                self.errorMessage = error.localizedDescription
            }
        }
    }

    func togglePin(noteID: UUID) async {
        guard let current = notes.first(where: { $0.id == noteID }) else { return }
        do {
            let updated = try await lectureRepository.updateNoteDetails(
                noteID: noteID,
                isPinned: !current.isPinned
            )
            if let idx = notes.firstIndex(where: { $0.id == noteID }) {
                notes[idx] = updated
            }
            sortNotesInMemory()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func assignSubject(noteID: UUID, subjectID: UUID?) async {
        do {
            let updated = try await lectureRepository.updateNoteDetails(
                noteID: noteID,
                subjectID: subjectID,
                clearSubject: subjectID == nil
            )
            if let idx = notes.firstIndex(where: { $0.id == noteID }) {
                notes[idx] = updated
            }
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func deleteNote(id: UUID) async {
        pendingTitleSaves[id]?.cancel()
        pendingTitleSaves.removeValue(forKey: id)
        do {
            try await lectureRepository.deleteNote(id: id)
            notes.removeAll { $0.id == id }
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @discardableResult
    func addBlock(
        to noteID: UUID,
        kind: NoteBlockKind,
        text: String = "",
        timestampSeconds: Int? = nil
    ) async -> NoteBlockDTO? {
        do {
            let block = try await lectureRepository.addNoteBlock(
                noteID: noteID,
                input: CreateNoteBlockInput(
                    kind: kind,
                    text: text,
                    lectureTimestampSeconds: timestampSeconds
                )
            )
            if let refreshed = try? await lectureRepository.fetchNote(id: noteID),
               let idx = notes.firstIndex(where: { $0.id == noteID }) {
                notes[idx] = refreshed
            }
            errorMessage = nil
            return block
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func scheduleBlockAutosave(_ block: NoteBlockDTO, debounce: Duration = .milliseconds(250)) {
        applyLocalBlockMutation(block)
        pendingBlockSaves[block.id]?.cancel()
        let input = UpdateNoteBlockInput(
            blockID: block.id,
            kind: block.kind,
            text: block.text,
            isChecked: block.isChecked,
            indentLevel: block.indentLevel,
            lectureTimestampSeconds: block.lectureTimestampSeconds
        )
        pendingBlockPayloads[block.id] = input

        pendingBlockSaves[block.id] = Task { [weak self] in
            do {
                try await Task.sleep(for: debounce)
            } catch {
                return
            }
            guard let self else { return }
            self.pendingBlockPayloads.removeValue(forKey: block.id)
            self.pendingBlockSaves.removeValue(forKey: block.id)
            await self.commitBlockInput(input)
        }
    }

    func updateBlockImmediately(_ block: NoteBlockDTO) async {
        pendingBlockSaves[block.id]?.cancel()
        pendingBlockSaves.removeValue(forKey: block.id)
        pendingBlockPayloads.removeValue(forKey: block.id)
        applyLocalBlockMutation(block)
        await commitBlockInput(
            UpdateNoteBlockInput(
                blockID: block.id,
                kind: block.kind,
                text: block.text,
                isChecked: block.isChecked,
                indentLevel: block.indentLevel,
                lectureTimestampSeconds: block.lectureTimestampSeconds
            )
        )
    }

    func deleteBlock(id: UUID, noteID: UUID) async {
        pendingBlockSaves[id]?.cancel()
        pendingBlockSaves.removeValue(forKey: id)
        pendingBlockPayloads.removeValue(forKey: id)
        do {
            try await lectureRepository.deleteNoteBlock(id: id)
            if let refreshed = try? await lectureRepository.fetchNote(id: noteID),
               let idx = notes.firstIndex(where: { $0.id == noteID }) {
                notes[idx] = refreshed
            }
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func flushPendingSaves() async {
        for task in pendingBlockSaves.values { task.cancel() }
        pendingBlockSaves.removeAll()
        let payloads = Array(pendingBlockPayloads.values)
        pendingBlockPayloads.removeAll()
        for input in payloads {
            await commitBlockInput(input)
        }
    }

    private func commitBlockInput(_ input: UpdateNoteBlockInput) async {
        do {
            let saved = try await lectureRepository.updateNoteBlock(input)
            applyLocalBlockMutation(saved)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func applyLocalBlockMutation(_ block: NoteBlockDTO) {
        for noteIdx in notes.indices {
            if let blockIdx = notes[noteIdx].blocks.firstIndex(where: { $0.id == block.id }) {
                notes[noteIdx].blocks[blockIdx] = block
                notes[noteIdx].previewText = notes[noteIdx].blocks
                    .map(\.text)
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                    .joined(separator: " · ")
                return
            }
        }
    }

    private func sortNotesInMemory() {
        notes.sort { lhs, rhs in
            if lhs.isPinned != rhs.isPinned { return lhs.isPinned && !rhs.isPinned }
            if lhs.metadata.updatedAt != rhs.metadata.updatedAt {
                return lhs.metadata.updatedAt > rhs.metadata.updatedAt
            }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }
}
