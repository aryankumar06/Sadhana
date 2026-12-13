import Foundation

/// Abstraction over YouTube oEmbed metadata lookup (kept network-testable via URLProtocol injection).
public protocol YouTubeMetadataFetching: Sendable {
    func fetchMetadata(for rawURL: String) async throws -> YouTubeOEmbedMetadata
}

/// Persistence boundary for Milestone 3 YouTube Lectures, manual progress, structured notes, and lecture todos.
public protocol LectureRepository: Sendable {
    // MARK: - Lectures

    func fetchLectures(subjectID: UUID?) async throws -> [LectureDTO]
    func fetchLecture(id: UUID) async throws -> LectureDTO?
    func createLecture(_ input: CreateLectureInput) async throws -> LectureDTO
    func updateLecture(_ input: UpdateLectureInput) async throws -> LectureDTO
    func deleteLecture(id: UUID) async throws

    // MARK: - Lecture Progress

    func updateLectureProgress(_ input: UpdateLectureProgressInput) async throws -> LectureProgressDTO
    func addWatchedRange(
        lectureID: UUID,
        range: WatchedRange,
        updateLastPosition: Bool
    ) async throws -> LectureProgressDTO
    func removeWatchedRange(lectureID: UUID, range: WatchedRange) async throws -> LectureProgressDTO

    // MARK: - Structured Notes

    func fetchNotes(lectureID: UUID) async throws -> [NoteDTO]
    func createNote(lectureID: UUID?, subjectID: UUID?, title: String) async throws -> NoteDTO
    func updateNoteTitle(noteID: UUID, title: String) async throws -> NoteDTO
    func deleteNote(id: UUID) async throws
    func addNoteBlock(noteID: UUID, input: CreateNoteBlockInput) async throws -> NoteBlockDTO
    func updateNoteBlock(_ input: UpdateNoteBlockInput) async throws -> NoteBlockDTO
    func deleteNoteBlock(id: UUID) async throws

    // MARK: - Lecture Todos & Board Promotion (Single Source of Truth)

    func fetchLectureTasks(lectureID: UUID) async throws -> [StudyTaskDTO]
    func createLectureTask(
        lectureID: UUID,
        title: String,
        priority: StudyPriority,
        dueDate: Date?
    ) async throws -> StudyTaskDTO
    func toggleLectureTask(taskID: UUID) async throws -> StudyTaskDTO
    func deleteLectureTask(taskID: UUID) async throws
    func promoteTaskToBoard(
        taskID: UUID,
        boardID: UUID,
        columnID: UUID?
    ) async throws -> StudyItemDTO
}
