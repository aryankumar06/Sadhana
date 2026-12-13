import FocusCore
import Foundation
import XCTest
@testable import FocusiOS

private actor MockMetadataFetcher: YouTubeMetadataFetching {
    var result: Result<YouTubeOEmbedMetadata, any Error>

    init(result: Result<YouTubeOEmbedMetadata, any Error>) {
        self.result = result
    }

    func setResult(_ newResult: Result<YouTubeOEmbedMetadata, any Error>) {
        result = newResult
    }

    func fetchMetadata(for rawURL: String) async throws -> YouTubeOEmbedMetadata {
        try result.get()
    }
}

private actor MockLectureRepository: LectureRepository {
    var lectures: [UUID: LectureDTO] = [:]
    var notes: [UUID: NoteDTO] = [:]
    var tasks: [UUID: StudyTaskDTO] = [:]
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    private func meta() -> RecordMetadata {
        RecordMetadata(createdAt: now, updatedAt: now, originDeviceID: "mock")
    }

    func fetchLectures(subjectID: UUID?) async throws -> [LectureDTO] {
        lectures.values.filter { subjectID == nil || $0.subjectID == subjectID }.sorted { $0.sortOrder < $1.sortOrder }
    }

    func fetchLecture(id: UUID) async throws -> LectureDTO? {
        lectures[id]
    }

    func createLecture(_ input: CreateLectureInput) async throws -> LectureDTO {
        let lectureID = UUID()
        let progress = LectureProgressDTO(
            lectureID: lectureID,
            lastPositionSeconds: input.initialPositionSeconds,
            metadata: meta()
        )
        let lecture = LectureDTO(
            id: lectureID,
            subjectID: input.subjectID,
            canonicalURL: input.canonicalURL,
            originalURL: input.originalURL,
            videoID: input.videoID,
            title: input.title,
            channelName: input.channelName,
            channelURL: input.channelURL,
            thumbnailURL: input.thumbnailURL,
            durationSeconds: input.durationSeconds,
            priority: input.priority,
            metadataStatus: input.metadataStatus,
            metadataFetchedAt: input.metadataFetchedAt,
            sortOrder: Double(lectures.count + 1) * 100,
            seriesTitle: input.seriesTitle,
            progress: progress,
            metadata: meta()
        )
        lectures[lectureID] = lecture
        return lecture
    }

    func updateLecture(_ input: UpdateLectureInput) async throws -> LectureDTO {
        guard var lecture = lectures[input.id] else { throw StudyWorkspaceError.notFound(entity: "Lecture", id: input.id) }
        lecture.subjectID = input.subjectID
        lecture.title = input.title
        lecture.channelName = input.channelName
        lecture.durationSeconds = input.durationSeconds
        lecture.priority = input.priority
        lecture.seriesTitle = input.seriesTitle
        lectures[input.id] = lecture
        return lecture
    }

    func deleteLecture(id: UUID) async throws {
        lectures.removeValue(forKey: id)
    }

    func updateLectureProgress(_ input: UpdateLectureProgressInput) async throws -> LectureProgressDTO {
        guard var lecture = lectures[input.lectureID], var progress = lecture.progress else {
            throw StudyWorkspaceError.notFound(entity: "Lecture", id: input.lectureID)
        }
        if let pos = input.lastPositionSeconds { progress.lastPositionSeconds = pos }
        if let complete = input.isMarkedComplete { progress.isMarkedComplete = complete }
        lecture.progress = progress
        lectures[input.lectureID] = lecture
        return progress
    }

    func addWatchedRange(lectureID: UUID, range: WatchedRange, updateLastPosition: Bool) async throws -> LectureProgressDTO {
        guard var lecture = lectures[lectureID], var progress = lecture.progress else {
            throw StudyWorkspaceError.notFound(entity: "Lecture", id: lectureID)
        }
        let merged = LectureProgressCalculator.mergeRanges(progress.watchedRanges + [range], maxDurationSeconds: lecture.durationSeconds)
        progress.watchedRanges = merged
        progress.watchedSeconds = LectureProgressCalculator.totalWatchedSeconds(from: merged)
        if updateLastPosition { progress.lastPositionSeconds = range.endSeconds }
        lecture.progress = progress
        lectures[lectureID] = lecture
        return progress
    }

    func removeWatchedRange(lectureID: UUID, range: WatchedRange) async throws -> LectureProgressDTO {
        guard var lecture = lectures[lectureID], var progress = lecture.progress else {
            throw StudyWorkspaceError.notFound(entity: "Lecture", id: lectureID)
        }
        let updated = LectureProgressCalculator.removeRange(range, from: progress.watchedRanges)
        progress.watchedRanges = updated
        progress.watchedSeconds = LectureProgressCalculator.totalWatchedSeconds(from: updated)
        lecture.progress = progress
        lectures[lectureID] = lecture
        return progress
    }

    func fetchNotes(lectureID: UUID) async throws -> [NoteDTO] {
        notes.values.filter { $0.lectureID == lectureID }.sorted { $0.sortOrder < $1.sortOrder }
    }

    func createNote(lectureID: UUID?, subjectID: UUID?, title: String) async throws -> NoteDTO {
        let note = NoteDTO(subjectID: subjectID, lectureID: lectureID, title: title, metadata: meta())
        notes[note.id] = note
        return note
    }

    func updateNoteTitle(noteID: UUID, title: String) async throws -> NoteDTO {
        guard var note = notes[noteID] else { throw StudyWorkspaceError.notFound(entity: "Note", id: noteID) }
        note.title = title
        notes[noteID] = note
        return note
    }

    func deleteNote(id: UUID) async throws {
        notes.removeValue(forKey: id)
    }

    func addNoteBlock(noteID: UUID, input: CreateNoteBlockInput) async throws -> NoteBlockDTO {
        guard var note = notes[noteID] else { throw StudyWorkspaceError.notFound(entity: "Note", id: noteID) }
        let block = NoteBlockDTO(
            noteID: noteID,
            kind: input.kind,
            text: input.text,
            isChecked: input.isChecked,
            indentLevel: input.indentLevel,
            lectureTimestampSeconds: input.lectureTimestampSeconds,
            sortOrder: Double(note.blocks.count + 1) * 100,
            metadata: meta()
        )
        note.blocks.append(block)
        notes[noteID] = note
        return block
    }

    func updateNoteBlock(_ input: UpdateNoteBlockInput) async throws -> NoteBlockDTO {
        for (noteID, var note) in notes {
            if let index = note.blocks.firstIndex(where: { $0.id == input.blockID }) {
                var block = note.blocks[index]
                block.kind = input.kind
                block.text = input.text
                block.isChecked = input.isChecked
                block.indentLevel = input.indentLevel
                block.lectureTimestampSeconds = input.lectureTimestampSeconds
                note.blocks[index] = block
                notes[noteID] = note
                return block
            }
        }
        throw StudyWorkspaceError.notFound(entity: "NoteBlock", id: input.blockID)
    }

    func deleteNoteBlock(id: UUID) async throws {
        for (noteID, var note) in notes {
            note.blocks.removeAll { $0.id == id }
            notes[noteID] = note
        }
    }

    func fetchLectureTasks(lectureID: UUID) async throws -> [StudyTaskDTO] {
        tasks.values.filter { $0.lectureID == lectureID }.sorted { $0.sortOrder < $1.sortOrder }
    }

    func createLectureTask(lectureID: UUID, title: String, priority: StudyPriority, dueDate: Date?) async throws -> StudyTaskDTO {
        let task = StudyTaskDTO(
            lectureID: lectureID,
            title: title,
            dueDate: dueDate,
            priority: priority,
            sortOrder: Double(tasks.count + 1) * 100,
            metadata: meta()
        )
        tasks[task.id] = task
        return task
    }

    func toggleLectureTask(taskID: UUID) async throws -> StudyTaskDTO {
        guard var task = tasks[taskID] else { throw StudyWorkspaceError.notFound(entity: "Task", id: taskID) }
        task.isCompleted.toggle()
        tasks[taskID] = task
        return task
    }

    func deleteLectureTask(taskID: UUID) async throws {
        tasks.removeValue(forKey: taskID)
    }

    func promoteTaskToBoard(taskID: UUID, boardID: UUID, columnID: UUID?) async throws -> StudyItemDTO {
        guard var task = tasks[taskID] else { throw StudyWorkspaceError.notFound(entity: "Task", id: taskID) }
        let cardID = task.linkedCardID ?? UUID()
        task.linkedCardID = cardID
        task.linkedBoardID = boardID
        tasks[taskID] = task
        return StudyItemDTO(
            id: cardID,
            boardID: boardID,
            columnID: columnID,
            taskID: taskID,
            title: task.title,
            kind: .lecture,
            metadata: meta(),
            task: task
        )
    }
}

private actor StubWorkspaceRepositoryForLectureTests: StudyWorkspaceRepository {
    var boards: [StudyBoardDTO] = []
    var subjects: [SubjectSummary] = []

    func setBoards(_ newBoards: [StudyBoardDTO]) { boards = newBoards }

    func fetchSubjectSummaries(includeArchived: Bool) async throws -> [SubjectSummary] { subjects }
    func createSubject(_ input: CreateSubjectInput) async throws -> SubjectDTO { fatalError() }
    func updateSubject(_ subject: SubjectDTO) async throws -> SubjectDTO { fatalError() }
    func deleteSubject(id: UUID) async throws {}
    func fetchBoards(subjectID: UUID?, includeArchived: Bool) async throws -> [StudyBoardDTO] { boards }
    func createBoard(title: String, subjectID: UUID?, defaultView: BoardViewMode) async throws -> StudyBoardDTO { fatalError() }
    func updateBoard(_ board: StudyBoardDTO) async throws -> StudyBoardDTO { fatalError() }
    func deleteBoard(id: UUID) async throws {}
    func fetchColumns(boardID: UUID) async throws -> [BoardColumnDTO] { [] }
    func createColumn(boardID: UUID, title: String, kind: BoardColumnKind, isDoneColumn: Bool) async throws -> BoardColumnDTO { fatalError() }
    func renameColumn(id: UUID, title: String) async throws -> BoardColumnDTO { fatalError() }
    func reorderColumns(boardID: UUID, orderedIDs: [UUID]) async throws {}
    func deleteColumn(id: UUID) async throws {}
    func fetchItems(boardID: UUID) async throws -> [StudyItemDTO] { [] }
    func fetchAllItems() async throws -> [StudyItemDTO] { [] }
    func fetchTasks(subjectID: UUID?) async throws -> [StudyTaskDTO] { [] }
    func createCard(_ input: CreateCardInput) async throws -> StudyItemDTO { fatalError() }
    func updateCard(_ input: UpdateCardInput) async throws -> StudyItemDTO { fatalError() }
    func moveCard(itemID: UUID, toColumnID: UUID?, targetSortOrder: Double?) async throws -> StudyItemDTO { fatalError() }
    func reorderCards(boardID: UUID, columnID: UUID?, orderedItemIDs: [UUID]) async throws {}
    func setTaskCompleted(taskID: UUID, isCompleted: Bool) async throws -> StudyTaskDTO { fatalError() }
    func addSubtask(parentTaskID: UUID, title: String) async throws -> StudyTaskDTO { fatalError() }
    func deleteSubtask(id: UUID) async throws {}
    func deleteCard(itemID: UUID, deleteUnderlyingTask: Bool) async throws {}
}

@MainActor
final class LectureViewModelTests: XCTestCase {
    func testLookupMetadataReturnsPreviewAndFallsBackCleanlyOnFailure() async {
        let lectureRepo = MockLectureRepository()
        let workspaceRepo = StubWorkspaceRepositoryForLectureTests()
        let fetcher = MockMetadataFetcher(
            result: .success(
                YouTubeOEmbedMetadata(
                    videoID: "dQw4w9WgXcQ",
                    canonicalURL: "https://www.youtube.com/watch?v=dQw4w9WgXcQ",
                    title: "OS Complete Course",
                    channelName: "Systems Channel",
                    channelURL: "https://www.youtube.com/@systems",
                    thumbnailURL: "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg"
                )
            )
        )
        let vm = LecturesViewModel(
            lectureRepository: lectureRepo,
            workspaceRepository: workspaceRepo,
            metadataFetcher: fetcher,
            thumbnailCache: LocalThumbnailCache()
        )

        let successResult = await vm.lookupMetadata(for: "https://youtu.be/dQw4w9WgXcQ?t=90")
        XCTAssertEqual(successResult.metadata?.title, "OS Complete Course")
        XCTAssertEqual(successResult.initialTimestampSeconds, 90)
        XCTAssertNil(successResult.warningMessage)

        await fetcher.setResult(.failure(YouTubeMetadataError.unavailableVideo(statusCode: 404)))
        let failureResult = await vm.lookupMetadata(for: "https://www.youtube.com/watch?v=dQw4w9WgXcQ")
        XCTAssertNil(failureResult.metadata)
        XCTAssertEqual(failureResult.videoID, "dQw4w9WgXcQ")
        XCTAssertNotNil(failureResult.warningMessage)

        // Manual entry still creates the lecture when metadata lookup failed.
        let created = await vm.createLecture(
            CreateLectureInput(
                originalURL: "https://www.youtube.com/watch?v=dQw4w9WgXcQ",
                canonicalURL: failureResult.canonicalURL,
                videoID: failureResult.videoID,
                title: "Manual Fallback Lecture Title",
                metadataStatus: .manual
            )
        )
        XCTAssertNotNil(created)
        XCTAssertEqual(vm.lectures.count, 1)
    }

    func testLectureDetailTracksManualRangesNotesAutosaveAndBoardPromotion() async throws {
        let lectureRepo = MockLectureRepository()
        let workspaceRepo = StubWorkspaceRepositoryForLectureTests()
        let board = StudyBoardDTO(
            title: "CS Fundamentals",
            metadata: RecordMetadata(createdAt: Date(), updatedAt: Date(), originDeviceID: "mock")
        )
        await workspaceRepo.setBoards([board])

        let lecture = try await lectureRepo.createLecture(
            CreateLectureInput(
                originalURL: "https://www.youtube.com/watch?v=dQw4w9WgXcQ",
                canonicalURL: "https://www.youtube.com/watch?v=dQw4w9WgXcQ",
                videoID: "dQw4w9WgXcQ",
                title: "Operating Systems",
                durationSeconds: 36_000
            )
        )
        let detail = LectureDetailViewModel(
            lecture: lecture,
            lectureRepository: lectureRepo,
            workspaceRepository: workspaceRepo,
            thumbnailCache: LocalThumbnailCache()
        )
        await detail.load()

        // Progress ranges merge cleanly and update last position + resume URL.
        let addedRange1 = await detail.addWatchedRange(startText: "00:00", endText: "01:30:00")
        let addedRange2 = await detail.addWatchedRange(startText: "01:30:00", endText: "03:45:00")
        XCTAssertTrue(addedRange1)
        XCTAssertTrue(addedRange2)
        XCTAssertEqual(detail.watchedRanges.count, 1)
        XCTAssertEqual(detail.lecture.watchedSeconds, 13_500)
        XCTAssertEqual(detail.lecture.lastPositionSeconds, 13_500)
        XCTAssertEqual(
            detail.lecture.resumeURL?.absoluteString,
            "https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=13500s"
        )

        // Notes: add block with timestamp, then autosave text edit + flush.
        let addedBlock = await detail.addNoteBlock(kind: .bullet, text: "FCFS is non-preemptive.", timestampText: "01:24:30")
        let block = try XCTUnwrap(addedBlock)
        XCTAssertEqual(block.lectureTimestampSeconds, 5070)

        var edited = block
        edited.text = "FCFS is non-preemptive; watch convoy effect."
        detail.scheduleBlockAutosave(edited, debounce: .seconds(5))
        await detail.flushPendingBlockSaves()
        let storedNotes = try await lectureRepo.fetchNotes(lectureID: lecture.id)
        XCTAssertEqual(storedNotes.first?.blocks.first?.text, "FCFS is non-preemptive; watch convoy effect.")

        // Todo creation & promotion.
        let addedTodo = await detail.addTodo(title: "Revise context switching")
        XCTAssertTrue(addedTodo)
        let todo = try XCTUnwrap(detail.tasks.first)
        let card = await detail.promoteTodoToBoard(taskID: todo.id, boardID: board.id)
        XCTAssertNotNil(card)
        XCTAssertEqual(detail.tasks.first?.linkedBoardID, board.id)
    }
}
