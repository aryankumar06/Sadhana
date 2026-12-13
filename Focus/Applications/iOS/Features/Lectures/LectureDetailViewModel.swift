import FocusCore
import Foundation
import Observation

@MainActor
@Observable
final class LectureDetailViewModel {
    private(set) var lecture: LectureDTO
    private(set) var subjects: [SubjectDTO] = []
    private(set) var boards: [StudyBoardDTO] = []
    private(set) var notes: [NoteDTO] = []
    private(set) var tasks: [StudyTaskDTO] = []
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    @ObservationIgnored let thumbnailCache: LocalThumbnailCache
    @ObservationIgnored private let lectureRepository: any LectureRepository
    @ObservationIgnored private let workspaceRepository: any StudyWorkspaceRepository
    @ObservationIgnored private var pendingBlockSaves: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var pendingBlockPayloads: [UUID: UpdateNoteBlockInput] = [:]

    init(
        lecture: LectureDTO,
        lectureRepository: any LectureRepository,
        workspaceRepository: any StudyWorkspaceRepository,
        thumbnailCache: LocalThumbnailCache
    ) {
        self.lecture = lecture
        self.lectureRepository = lectureRepository
        self.workspaceRepository = workspaceRepository
        self.thumbnailCache = thumbnailCache
    }

    var primaryNote: NoteDTO? {
        notes.first
    }

    var watchedRanges: [WatchedRange] {
        lecture.progress?.watchedRanges ?? []
    }

    var progressSummaryText: String {
        let watchedText = LectureProgressCalculator.formatDurationSummary(lecture.watchedSeconds)
        if let durationSeconds = lecture.durationSeconds {
            let totalText = LectureProgressCalculator.formatDurationSummary(durationSeconds)
            if let fraction = lecture.completionFraction {
                let percent = Int((fraction * 100).rounded())
                return "\(watchedText) / \(totalText) (\(percent)%)"
            }
            return "\(watchedText) / \(totalText)"
        }
        return "Watched: \(watchedText) (manual)"
    }

    func subjectName(for subjectID: UUID?) -> String? {
        guard let subjectID else { return nil }
        return subjects.first(where: { $0.id == subjectID })?.name
    }

    func boardTitle(for boardID: UUID?) -> String? {
        guard let boardID else { return nil }
        return boards.first(where: { $0.id == boardID })?.title
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            async let refreshedLecture = lectureRepository.fetchLecture(id: lecture.id)
            async let loadedNotes = lectureRepository.fetchNotes(lectureID: lecture.id)
            async let loadedTasks = lectureRepository.fetchLectureTasks(lectureID: lecture.id)
            async let loadedSubjects = workspaceRepository.fetchSubjectSummaries(includeArchived: false)
            async let loadedBoards = workspaceRepository.fetchBoards(subjectID: nil, includeArchived: false)

            let (fetchedLecture, fetchedNotes, fetchedTasks, fetchedSubjects, fetchedBoards) = try await (
                refreshedLecture,
                loadedNotes,
                loadedTasks,
                loadedSubjects,
                loadedBoards
            )
            if let fetchedLecture {
                lecture = fetchedLecture
            }
            notes = fetchedNotes
            tasks = fetchedTasks
            subjects = fetchedSubjects.map(\.subject)
            boards = fetchedBoards
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Lecture Metadata

    @discardableResult
    func updateLectureMetadata(
        title: String,
        channelName: String,
        subjectID: UUID?,
        priority: StudyPriority,
        durationSeconds: Int?,
        seriesTitle: String
    ) async -> Bool {
        do {
            lecture = try await lectureRepository.updateLecture(
                UpdateLectureInput(
                    id: lecture.id,
                    subjectID: subjectID,
                    title: title,
                    channelName: channelName,
                    durationSeconds: durationSeconds,
                    priority: priority,
                    seriesTitle: seriesTitle
                )
            )
            errorMessage = nil
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    // MARK: - Progress

    @discardableResult
    func updateLastPosition(timestampText: String) async -> Bool {
        guard let seconds = LectureProgressCalculator.parseTimestamp(timestampText) else {
            errorMessage = "Enter timestamp as HH:MM:SS, MM:SS, or seconds."
            return false
        }
        return await applyProgressUpdate(UpdateLectureProgressInput(lectureID: lecture.id, lastPositionSeconds: seconds))
    }

    func setMarkedComplete(_ isComplete: Bool) async {
        _ = await applyProgressUpdate(UpdateLectureProgressInput(lectureID: lecture.id, isMarkedComplete: isComplete))
    }

    @discardableResult
    func addWatchedRange(startText: String, endText: String, updateLastPosition: Bool = true) async -> Bool {
        guard let start = LectureProgressCalculator.parseTimestamp(startText),
              let end = LectureProgressCalculator.parseTimestamp(endText),
              let range = WatchedRange(startSeconds: start, endSeconds: end) else {
            errorMessage = "Enter a valid start and end timestamp where end is after start."
            return false
        }

        do {
            let progress = try await lectureRepository.addWatchedRange(
                lectureID: lecture.id,
                range: range,
                updateLastPosition: updateLastPosition
            )
            lecture.progress = progress
            errorMessage = nil
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func removeWatchedRange(_ range: WatchedRange) async {
        do {
            let progress = try await lectureRepository.removeWatchedRange(lectureID: lecture.id, range: range)
            lecture.progress = progress
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func applyProgressUpdate(_ input: UpdateLectureProgressInput) async -> Bool {
        do {
            let progress = try await lectureRepository.updateLectureProgress(input)
            lecture.progress = progress
            errorMessage = nil
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    // MARK: - Structured Notes & Autosave

    @discardableResult
    func ensurePrimaryNote() async -> NoteDTO? {
        if let existing = notes.first {
            return existing
        }
        do {
            let created = try await lectureRepository.createNote(
                lectureID: lecture.id,
                subjectID: lecture.subjectID,
                title: "Lecture Notes"
            )
            notes = try await lectureRepository.fetchNotes(lectureID: lecture.id)
            errorMessage = nil
            return created
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    @discardableResult
    func addNoteBlock(
        kind: NoteBlockKind,
        text: String,
        timestampText: String? = nil
    ) async -> NoteBlockDTO? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = "Note block text cannot be empty."
            return nil
        }

        var timestampSeconds: Int?
        if let timestampText, !timestampText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            guard let parsed = LectureProgressCalculator.parseTimestamp(timestampText) else {
                errorMessage = "Enter note timestamp as HH:MM:SS, MM:SS, or seconds."
                return nil
            }
            timestampSeconds = parsed
        }

        guard let note = await ensurePrimaryNote() else { return nil }
        do {
            let created = try await lectureRepository.addNoteBlock(
                noteID: note.id,
                input: CreateNoteBlockInput(
                    kind: kind,
                    text: trimmed,
                    lectureTimestampSeconds: timestampSeconds
                )
            )
            notes = try await lectureRepository.fetchNotes(lectureID: lecture.id)
            errorMessage = nil
            return created
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func updateBlockImmediately(_ block: NoteBlockDTO) async {
        pendingBlockSaves[block.id]?.cancel()
        pendingBlockSaves.removeValue(forKey: block.id)
        let input = UpdateNoteBlockInput(
            blockID: block.id,
            kind: block.kind,
            text: block.text,
            isChecked: block.isChecked,
            indentLevel: block.indentLevel,
            lectureTimestampSeconds: block.lectureTimestampSeconds
        )
        pendingBlockPayloads.removeValue(forKey: block.id)
        await commitBlockInput(input)
    }

    /// Autosaves block text edits after a short debounce so typing remains responsive offline.
    func scheduleBlockAutosave(_ block: NoteBlockDTO, debounce: Duration = .milliseconds(300)) {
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
        applyLocalBlockMutation(block)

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

    func flushPendingBlockSaves() async {
        let tasksToCancel = pendingBlockSaves.values
        for task in tasksToCancel {
            task.cancel()
        }
        pendingBlockSaves.removeAll()

        let payloads = Array(pendingBlockPayloads.values)
        pendingBlockPayloads.removeAll()
        for input in payloads {
            await commitBlockInput(input)
        }
    }

    func toggleChecklistBlock(_ block: NoteBlockDTO) async {
        var updated = block
        updated.isChecked.toggle()
        applyLocalBlockMutation(updated)
        await updateBlockImmediately(updated)
    }

    func deleteBlock(id: UUID) async {
        pendingBlockSaves[id]?.cancel()
        pendingBlockSaves.removeValue(forKey: id)
        pendingBlockPayloads.removeValue(forKey: id)
        do {
            try await lectureRepository.deleteNoteBlock(id: id)
            notes = try await lectureRepository.fetchNotes(lectureID: lecture.id)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func commitBlockInput(_ input: UpdateNoteBlockInput) async {
        do {
            let saved = try await lectureRepository.updateNoteBlock(input)
            updateLocalBlock(saved)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func applyLocalBlockMutation(_ block: NoteBlockDTO) {
        updateLocalBlock(block)
    }

    private func updateLocalBlock(_ block: NoteBlockDTO) {
        for noteIdx in notes.indices {
            if let blockIdx = notes[noteIdx].blocks.firstIndex(where: { $0.id == block.id }) {
                notes[noteIdx].blocks[blockIdx] = block
                return
            }
        }
    }

    // MARK: - Lecture Todos & Board Promotion

    @discardableResult
    func addTodo(title: String, priority: StudyPriority = .medium, dueDate: Date? = nil) async -> Bool {
        do {
            _ = try await lectureRepository.createLectureTask(
                lectureID: lecture.id,
                title: title,
                priority: priority,
                dueDate: dueDate
            )
            tasks = try await lectureRepository.fetchLectureTasks(lectureID: lecture.id)
            errorMessage = nil
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func toggleTodo(taskID: UUID) async {
        do {
            _ = try await lectureRepository.toggleLectureTask(taskID: taskID)
            tasks = try await lectureRepository.fetchLectureTasks(lectureID: lecture.id)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func deleteTodo(taskID: UUID) async {
        do {
            try await lectureRepository.deleteLectureTask(taskID: taskID)
            tasks = try await lectureRepository.fetchLectureTasks(lectureID: lecture.id)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @discardableResult
    func promoteTodoToBoard(taskID: UUID, boardID: UUID) async -> StudyItemDTO? {
        do {
            let item = try await lectureRepository.promoteTaskToBoard(taskID: taskID, boardID: boardID, columnID: nil)
            tasks = try await lectureRepository.fetchLectureTasks(lectureID: lecture.id)
            errorMessage = nil
            return item
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }
}
