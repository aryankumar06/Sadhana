import FocusCore
import Foundation
import SwiftData
import XCTest
@testable import FocusiOS

final class SwiftDataLecturePersistenceTests: XCTestCase {
    private var tempDirectory: URL!
    private var storeURL: URL!

    override func setUpWithError() throws {
        tempDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("FocusLectureTests-\(UUID().uuidString)", isDirectory: true)
        storeURL = tempDirectory.appendingPathComponent("StudyWorkspace.sqlite")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempDirectory)
    }

    private func makeRepositories() throws -> (SwiftDataStudyWorkspaceRepository, SwiftDataLectureRepository) {
        let container = try FocusModelContainerFactory.atURL(storeURL)
        let workspace = SwiftDataStudyWorkspaceRepository(
            modelContainer: container,
            originDeviceID: "lecture-integration-device"
        )
        let lectures = SwiftDataLectureRepository(
            modelContainer: container,
            originDeviceID: "lecture-integration-device"
        )
        return (workspace, lectures)
    }

    func testLectureProgressMergesWatchedRangesAndPersistsAcrossRelaunch() async throws {
        let lectureID: UUID
        do {
            let (workspace, lectures) = try makeRepositories()
            let subject = try await workspace.createSubject(CreateSubjectInput(name: "Operating Systems"))
            let lecture = try await lectures.createLecture(
                CreateLectureInput(
                    subjectID: subject.id,
                    originalURL: "https://youtu.be/dQw4w9WgXcQ",
                    canonicalURL: "https://www.youtube.com/watch?v=dQw4w9WgXcQ",
                    videoID: "dQw4w9WgXcQ",
                    title: "Operating Systems - Complete Course",
                    channelName: "Systems Academy",
                    thumbnailURL: "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg",
                    durationSeconds: 36_000,
                    priority: .high,
                    metadataStatus: .fetched
                )
            )
            lectureID = lecture.id

            let r1 = try XCTUnwrap(WatchedRange(startSeconds: 0, endSeconds: 5400))
            let r2 = try XCTUnwrap(WatchedRange(startSeconds: 5400, endSeconds: 10800))
            let r3 = try XCTUnwrap(WatchedRange(startSeconds: 10800, endSeconds: 13500))
            _ = try await lectures.addWatchedRange(lectureID: lectureID, range: r1, updateLastPosition: true)
            _ = try await lectures.addWatchedRange(lectureID: lectureID, range: r2, updateLastPosition: true)
            _ = try await lectures.addWatchedRange(lectureID: lectureID, range: r3, updateLastPosition: true)

            let note = try await lectures.createNote(lectureID: lectureID, subjectID: subject.id, title: "Process Scheduling")
            _ = try await lectures.addNoteBlock(
                noteID: note.id,
                input: CreateNoteBlockInput(kind: .heading, text: "CPU Scheduling")
            )
            let check = try await lectures.addNoteBlock(
                noteID: note.id,
                input: CreateNoteBlockInput(
                    kind: .checklist,
                    text: "Understand starvation",
                    lectureTimestampSeconds: 5070
                )
            )
            _ = try await lectures.updateNoteBlock(
                UpdateNoteBlockInput(
                    blockID: check.id,
                    kind: check.kind,
                    text: check.text,
                    isChecked: true,
                    lectureTimestampSeconds: 5070
                )
            )
        }

        // Reopen brand-new ModelContainer and repository from the same SQLite store.
        let (_, lecturesAfterRelaunch) = try makeRepositories()
        let fetched = try await lecturesAfterRelaunch.fetchLecture(id: lectureID)
        let loaded = try XCTUnwrap(fetched)
        XCTAssertEqual(loaded.title, "Operating Systems - Complete Course")
        XCTAssertEqual(loaded.watchedSeconds, 13_500)
        XCTAssertEqual(loaded.lastPositionSeconds, 13_500)
        XCTAssertEqual(loaded.remainingSeconds, 22_500)
        XCTAssertEqual(loaded.progress?.watchedRanges.count, 1)
        XCTAssertEqual(
            loaded.resumeURL?.absoluteString,
            "https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=13500s"
        )

        let notes = try await lecturesAfterRelaunch.fetchNotes(lectureID: lectureID)
        XCTAssertEqual(notes.count, 1)
        XCTAssertEqual(notes[0].blocks.count, 2)
        XCTAssertEqual(notes[0].blocks[0].kind, .heading)
        XCTAssertEqual(notes[0].blocks[1].lectureTimestampSeconds, 5070)
        XCTAssertTrue(notes[0].blocks[1].isChecked)
    }

    func testPromotingLectureTodoToBoardSharesSingleCanonicalTask() async throws {
        let (workspace, lectures) = try makeRepositories()
        let subject = try await workspace.createSubject(CreateSubjectInput(name: "DBMS"))
        let board = try await workspace.createBoard(title: "CS Fundamentals", subjectID: subject.id, defaultView: .kanban)
        let lecture = try await lectures.createLecture(
            CreateLectureInput(
                subjectID: subject.id,
                originalURL: "https://www.youtube.com/watch?v=dQw4w9WgXcQ",
                title: "Transactions & Concurrency"
            )
        )

        let todo = try await lectures.createLectureTask(
            lectureID: lecture.id,
            title: "Revisit 2PL at 01:24:30",
            priority: .high,
            dueDate: nil
        )

        let firstPromotion = try await lectures.promoteTaskToBoard(taskID: todo.id, boardID: board.id, columnID: nil)
        let secondPromotion = try await lectures.promoteTaskToBoard(taskID: todo.id, boardID: board.id, columnID: nil)
        XCTAssertEqual(firstPromotion.id, secondPromotion.id, "Promoting twice on the same board must not duplicate.")

        let boardItems = try await workspace.fetchItems(boardID: board.id)
        XCTAssertEqual(boardItems.count, 1)
        XCTAssertEqual(boardItems[0].taskID, todo.id)

        // Completing the task via the board repository completes the lecture todo as well.
        _ = try await workspace.setTaskCompleted(taskID: todo.id, isCompleted: true)
        let lectureTasks = try await lectures.fetchLectureTasks(lectureID: lecture.id)
        XCTAssertEqual(lectureTasks.count, 1)
        XCTAssertTrue(lectureTasks[0].isCompleted)
    }

    func testDeletingLectureNullifiesNotesAndTasksInsteadOfDestroyingThem() async throws {
        let (workspace, lectures) = try makeRepositories()
        let subject = try await workspace.createSubject(CreateSubjectInput(name: "Networks"))
        let lecture = try await lectures.createLecture(
            CreateLectureInput(
                subjectID: subject.id,
                originalURL: "https://www.youtube.com/watch?v=dQw4w9WgXcQ",
                title: "TCP Internals"
            )
        )
        let note = try await lectures.createNote(lectureID: lecture.id, subjectID: subject.id, title: "TCP Notes")
        let todo = try await lectures.createLectureTask(
            lectureID: lecture.id,
            title: "Solve socket exercises",
            priority: .medium,
            dueDate: nil
        )

        try await lectures.deleteLecture(id: lecture.id)

        let fetchedLecture = try await lectures.fetchLecture(id: lecture.id)
        XCTAssertNil(fetchedLecture)

        // Task remains accessible under its subject.
        let subjectTasks = try await workspace.fetchTasks(subjectID: subject.id)
        XCTAssertEqual(subjectTasks.map(\.id), [todo.id])
        XCTAssertNil(subjectTasks.first?.lectureID)

        // Lecture-scoped notes query no longer surfaces it under the deleted lecture,
        // while workspace-wide notes preserve it under the subject.
        let lectureNotes = try await lectures.fetchNotes(lectureID: lecture.id)
        XCTAssertTrue(lectureNotes.isEmpty)
        let subjectNotes = try await lectures.fetchAllNotes(subjectID: subject.id)
        XCTAssertEqual(subjectNotes.map(\.id), [note.id])
    }

    func testStandaloneNotesSupportPinningAndSubjectFilteringAcrossRelaunch() async throws {
        let noteOneID: UUID
        let noteTwoID: UUID
        let subjectID: UUID

        do {
            let (workspace, lectures) = try makeRepositories()
            let subject = try await workspace.createSubject(CreateSubjectInput(name: "Algorithms"))
            subjectID = subject.id

            let first = try await lectures.createNote(lectureID: nil, subjectID: nil, title: "Scratchpad")
            let second = try await lectures.createNote(lectureID: nil, subjectID: subject.id, title: "Graph Templates")
            noteOneID = first.id
            noteTwoID = second.id

            _ = try await lectures.updateNoteDetails(
                noteID: noteOneID,
                title: "Pinned Scratchpad",
                isPinned: true,
                subjectID: subject.id,
                clearSubject: false
            )
        }

        let (_, lecturesAfterRelaunch) = try makeRepositories()
        let allNotes = try await lecturesAfterRelaunch.fetchAllNotes(subjectID: nil)
        XCTAssertEqual(allNotes.map(\.id), [noteOneID, noteTwoID])
        XCTAssertEqual(allNotes[0].title, "Pinned Scratchpad")
        XCTAssertTrue(allNotes[0].isPinned)
        XCTAssertEqual(allNotes[0].subjectID, subjectID)

        let filtered = try await lecturesAfterRelaunch.fetchAllNotes(subjectID: subjectID)
        XCTAssertEqual(filtered.count, 2)
    }
}
