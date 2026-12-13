import FocusCore
import Foundation
import SwiftData

/// SwiftData-backed repository for YouTube lectures, manual progress, structured note blocks, and lecture todos.
actor SwiftDataLectureRepository: ModelActor, LectureRepository {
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

    // MARK: - Lectures

    func fetchLectures(subjectID: UUID?) async throws -> [LectureDTO] {
        let records = try fetch(FetchDescriptor<LectureRecord>(predicate: #Predicate { $0.isDeleted == false }))
            .filter { subjectID == nil || $0.subject?.id == subjectID }
            .sorted(by: PersistenceRecordHelpers.sortByOrderThenID)
        return records.map(Self.mapLecture)
    }

    func fetchLecture(id: UUID) async throws -> LectureDTO? {
        try findActiveLecture(id: id).map(Self.mapLecture)
    }

    func createLecture(_ input: CreateLectureInput) async throws -> LectureDTO {
        let title = input.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else {
            throw StudyWorkspaceError.emptyTitle(entity: "Lecture")
        }

        let subject: SubjectRecord?
        if let subjectID = input.subjectID {
            guard let found = try findActiveSubject(id: subjectID) else {
                throw StudyWorkspaceError.notFound(entity: "Subject", id: subjectID)
            }
            subject = found
        } else {
            subject = nil
        }

        let now = clock.now
        let existing = try fetch(FetchDescriptor<LectureRecord>(predicate: #Predicate { $0.isDeleted == false }))
        let maxOrder = existing.map(\.sortOrder).max()

        let lecture = LectureRecord(
            createdAt: now,
            updatedAt: now,
            originDeviceID: originDeviceID,
            canonicalURL: input.canonicalURL.trimmingCharacters(in: .whitespacesAndNewlines),
            originalURL: input.originalURL.trimmingCharacters(in: .whitespacesAndNewlines),
            videoID: input.videoID.trimmingCharacters(in: .whitespacesAndNewlines),
            title: title,
            channelName: input.channelName.trimmingCharacters(in: .whitespacesAndNewlines),
            channelURL: input.channelURL.trimmingCharacters(in: .whitespacesAndNewlines),
            thumbnailURL: input.thumbnailURL.trimmingCharacters(in: .whitespacesAndNewlines),
            durationSeconds: input.durationSeconds.flatMap { $0 > 0 ? $0 : nil },
            priorityRaw: input.priority.rawValue,
            metadataStatusRaw: input.metadataStatus.rawValue,
            metadataFetchedAt: input.metadataFetchedAt,
            sortOrder: SortOrderCalculator.nextOrder(after: maxOrder),
            seriesTitle: input.seriesTitle.trimmingCharacters(in: .whitespacesAndNewlines),
            subject: subject
        )

        let progress = LectureProgressRecord(
            createdAt: now,
            updatedAt: now,
            originDeviceID: originDeviceID,
            lastPositionSeconds: max(0, input.initialPositionSeconds),
            watchedRangesData: Data(),
            watchedSeconds: 0,
            isMarkedComplete: false,
            lastWatchedAt: nil,
            lecture: lecture
        )
        lecture.progress = progress

        modelContext.insert(lecture)
        modelContext.insert(progress)
        try saveContext()
        return Self.mapLecture(lecture)
    }

    func updateLecture(_ input: UpdateLectureInput) async throws -> LectureDTO {
        let title = input.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else {
            throw StudyWorkspaceError.emptyTitle(entity: "Lecture")
        }
        guard let lecture = try findActiveLecture(id: input.id) else {
            throw StudyWorkspaceError.notFound(entity: "Lecture", id: input.id)
        }

        if let subjectID = input.subjectID {
            guard let found = try findActiveSubject(id: subjectID) else {
                throw StudyWorkspaceError.notFound(entity: "Subject", id: subjectID)
            }
            lecture.subject = found
        } else {
            lecture.subject = nil
        }

        let now = clock.now
        lecture.title = title
        lecture.channelName = input.channelName.trimmingCharacters(in: .whitespacesAndNewlines)
        lecture.durationSeconds = input.durationSeconds.flatMap { $0 > 0 ? $0 : nil }
        lecture.priorityRaw = input.priority.rawValue
        lecture.seriesTitle = input.seriesTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        PersistenceRecordHelpers.touch(lecture, at: now, originDeviceID: originDeviceID)

        if let progress = lecture.progress, !progress.isDeleted {
            let merged = LectureProgressCalculator.mergeRanges(
                LectureProgressCalculator.decodeRanges(from: progress.watchedRangesData),
                maxDurationSeconds: lecture.durationSeconds
            )
            progress.watchedRangesData = try LectureProgressCalculator.encodeRanges(merged)
            progress.watchedSeconds = LectureProgressCalculator.totalWatchedSeconds(from: merged)
            if let cap = lecture.durationSeconds, progress.lastPositionSeconds > cap {
                progress.lastPositionSeconds = cap
            }
            PersistenceRecordHelpers.touch(progress, at: now, originDeviceID: originDeviceID)
        }

        try saveContext()
        return Self.mapLecture(lecture)
    }

    func deleteLecture(id: UUID) async throws {
        guard let lecture = try findActiveLecture(id: id) else {
            throw StudyWorkspaceError.notFound(entity: "Lecture", id: id)
        }
        PersistenceRecordHelpers.tombstoneLectureTree(lecture, at: clock.now, originDeviceID: originDeviceID)
        try saveContext()
    }

    // MARK: - Lecture Progress

    func updateLectureProgress(_ input: UpdateLectureProgressInput) async throws -> LectureProgressDTO {
        guard let lecture = try findActiveLecture(id: input.lectureID) else {
            throw StudyWorkspaceError.notFound(entity: "Lecture", id: input.lectureID)
        }
        let now = clock.now
        let progress = ensureProgressRecord(for: lecture, at: now)

        if let pos = input.lastPositionSeconds {
            let clamped = lecture.durationSeconds.map { min(max(0, pos), $0) } ?? max(0, pos)
            progress.lastPositionSeconds = clamped
            progress.lastWatchedAt = now
        }
        if let complete = input.isMarkedComplete {
            progress.isMarkedComplete = complete
            progress.lastWatchedAt = now
        }
        PersistenceRecordHelpers.touch(progress, at: now, originDeviceID: originDeviceID)
        try saveContext()
        return Self.mapProgress(progress)
    }

    func addWatchedRange(
        lectureID: UUID,
        range: WatchedRange,
        updateLastPosition: Bool
    ) async throws -> LectureProgressDTO {
        guard let lecture = try findActiveLecture(id: lectureID) else {
            throw StudyWorkspaceError.notFound(entity: "Lecture", id: lectureID)
        }
        let now = clock.now
        let progress = ensureProgressRecord(for: lecture, at: now)

        var current = LectureProgressCalculator.decodeRanges(from: progress.watchedRangesData)
        current.append(range)
        let merged = LectureProgressCalculator.mergeRanges(current, maxDurationSeconds: lecture.durationSeconds)

        progress.watchedRangesData = try LectureProgressCalculator.encodeRanges(merged)
        progress.watchedSeconds = LectureProgressCalculator.totalWatchedSeconds(from: merged)
        if updateLastPosition {
            let cap = lecture.durationSeconds.map { min(range.endSeconds, $0) } ?? range.endSeconds
            progress.lastPositionSeconds = cap
        }
        progress.lastWatchedAt = now
        PersistenceRecordHelpers.touch(progress, at: now, originDeviceID: originDeviceID)

        try saveContext()
        return Self.mapProgress(progress)
    }

    func removeWatchedRange(lectureID: UUID, range: WatchedRange) async throws -> LectureProgressDTO {
        guard let lecture = try findActiveLecture(id: lectureID) else {
            throw StudyWorkspaceError.notFound(entity: "Lecture", id: lectureID)
        }
        let now = clock.now
        let progress = ensureProgressRecord(for: lecture, at: now)

        let current = LectureProgressCalculator.decodeRanges(from: progress.watchedRangesData)
        let updated = LectureProgressCalculator.removeRange(range, from: current)
        progress.watchedRangesData = try LectureProgressCalculator.encodeRanges(updated)
        progress.watchedSeconds = LectureProgressCalculator.totalWatchedSeconds(from: updated)
        PersistenceRecordHelpers.touch(progress, at: now, originDeviceID: originDeviceID)

        try saveContext()
        return Self.mapProgress(progress)
    }

    // MARK: - Structured Notes

    func fetchNotes(lectureID: UUID) async throws -> [NoteDTO] {
        let notes = try fetch(FetchDescriptor<NoteRecord>(predicate: #Predicate { $0.isDeleted == false }))
            .filter { $0.lecture?.id == lectureID }
            .sorted(by: PersistenceRecordHelpers.sortByOrderThenID)
        return notes.map(Self.mapNote)
    }

    func fetchAllNotes(subjectID: UUID? = nil) async throws -> [NoteDTO] {
        let notes = try fetch(FetchDescriptor<NoteRecord>(predicate: #Predicate { $0.isDeleted == false }))
            .filter { subjectID == nil || $0.subject?.id == subjectID }
            .sorted { lhs, rhs in
                if lhs.isPinned != rhs.isPinned { return lhs.isPinned && !rhs.isPinned }
                if lhs.updatedAt != rhs.updatedAt { return lhs.updatedAt > rhs.updatedAt }
                return lhs.id.uuidString < rhs.id.uuidString
            }
        return notes.map(Self.mapNote)
    }

    func fetchNote(id: UUID) async throws -> NoteDTO? {
        try findActiveNote(id: id).map(Self.mapNote)
    }

    func updateNoteDetails(
        noteID: UUID,
        title: String? = nil,
        isPinned: Bool? = nil,
        subjectID: UUID? = nil,
        clearSubject: Bool = false
    ) async throws -> NoteDTO {
        guard let note = try findActiveNote(id: noteID) else {
            throw StudyWorkspaceError.notFound(entity: "Note", id: noteID)
        }
        if let title {
            let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                throw StudyWorkspaceError.emptyTitle(entity: "Note")
            }
            note.title = trimmed
        }
        if let isPinned {
            note.isPinned = isPinned
        }
        if clearSubject {
            note.subject = nil
        } else if let subjectID {
            guard let found = try findActiveSubject(id: subjectID) else {
                throw StudyWorkspaceError.notFound(entity: "Subject", id: subjectID)
            }
            note.subject = found
        }
        PersistenceRecordHelpers.touch(note, at: clock.now, originDeviceID: originDeviceID)
        try saveContext()
        return Self.mapNote(note)
    }

    func createNote(lectureID: UUID?, subjectID: UUID?, title: String) async throws -> NoteDTO {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw StudyWorkspaceError.emptyTitle(entity: "Note")
        }

        let lecture: LectureRecord?
        if let lectureID {
            guard let found = try findActiveLecture(id: lectureID) else {
                throw StudyWorkspaceError.notFound(entity: "Lecture", id: lectureID)
            }
            lecture = found
        } else {
            lecture = nil
        }

        let subject: SubjectRecord?
        if let subjectID {
            guard let found = try findActiveSubject(id: subjectID) else {
                throw StudyWorkspaceError.notFound(entity: "Subject", id: subjectID)
            }
            subject = found
        } else {
            subject = lecture?.subject
        }

        let now = clock.now
        let existing = try fetch(FetchDescriptor<NoteRecord>(predicate: #Predicate { $0.isDeleted == false }))
        let maxOrder = existing.map(\.sortOrder).max()
        let note = NoteRecord(
            createdAt: now,
            updatedAt: now,
            originDeviceID: originDeviceID,
            title: trimmed,
            sortOrder: SortOrderCalculator.nextOrder(after: maxOrder),
            subject: subject,
            lecture: lecture
        )
        modelContext.insert(note)
        try saveContext()
        return Self.mapNote(note)
    }

    func updateNoteTitle(noteID: UUID, title: String) async throws -> NoteDTO {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw StudyWorkspaceError.emptyTitle(entity: "Note")
        }
        guard let note = try findActiveNote(id: noteID) else {
            throw StudyWorkspaceError.notFound(entity: "Note", id: noteID)
        }
        note.title = trimmed
        PersistenceRecordHelpers.touch(note, at: clock.now, originDeviceID: originDeviceID)
        try saveContext()
        return Self.mapNote(note)
    }

    func deleteNote(id: UUID) async throws {
        guard let note = try findActiveNote(id: id) else {
            throw StudyWorkspaceError.notFound(entity: "Note", id: id)
        }
        PersistenceRecordHelpers.tombstoneNoteTree(note, at: clock.now, originDeviceID: originDeviceID)
        try saveContext()
    }

    func addNoteBlock(noteID: UUID, input: CreateNoteBlockInput) async throws -> NoteBlockDTO {
        guard let note = try findActiveNote(id: noteID) else {
            throw StudyWorkspaceError.notFound(entity: "Note", id: noteID)
        }
        let now = clock.now
        let activeBlocks = (note.blocks ?? []).filter { !$0.isDeleted }
        let maxOrder = activeBlocks.map(\.sortOrder).max()

        let block = NoteBlockRecord(
            createdAt: now,
            updatedAt: now,
            originDeviceID: originDeviceID,
            kindRaw: input.kind.rawValue,
            text: input.text,
            isChecked: input.isChecked,
            indentLevel: max(0, input.indentLevel),
            lectureTimestampSeconds: input.lectureTimestampSeconds.map { max(0, $0) },
            sortOrder: SortOrderCalculator.nextOrder(after: maxOrder),
            note: note
        )
        modelContext.insert(block)
        refreshPreviewText(for: note, at: now)
        try saveContext()
        return Self.mapNoteBlock(block)
    }

    func updateNoteBlock(_ input: UpdateNoteBlockInput) async throws -> NoteBlockDTO {
        guard let block = try findActiveNoteBlock(id: input.blockID) else {
            throw StudyWorkspaceError.notFound(entity: "NoteBlock", id: input.blockID)
        }
        let now = clock.now
        block.kindRaw = input.kind.rawValue
        block.text = input.text
        block.isChecked = input.isChecked
        block.indentLevel = max(0, input.indentLevel)
        block.lectureTimestampSeconds = input.lectureTimestampSeconds.map { max(0, $0) }
        PersistenceRecordHelpers.touch(block, at: now, originDeviceID: originDeviceID)

        if let note = block.note, !note.isDeleted {
            refreshPreviewText(for: note, at: now)
        }
        try saveContext()
        return Self.mapNoteBlock(block)
    }

    func deleteNoteBlock(id: UUID) async throws {
        guard let block = try findActiveNoteBlock(id: id) else {
            throw StudyWorkspaceError.notFound(entity: "NoteBlock", id: id)
        }
        let now = clock.now
        let note = block.note
        PersistenceRecordHelpers.tombstone(block, at: now, originDeviceID: originDeviceID)
        if let note, !note.isDeleted {
            refreshPreviewText(for: note, at: now)
        }
        try saveContext()
    }

    // MARK: - Lecture Todos & Board Promotion

    func fetchLectureTasks(lectureID: UUID) async throws -> [StudyTaskDTO] {
        let tasks = try fetch(FetchDescriptor<StudyTaskRecord>(predicate: #Predicate { $0.isDeleted == false }))
            .filter { $0.lecture?.id == lectureID && $0.parent == nil }
            .sorted(by: PersistenceRecordHelpers.sortByOrderThenID)
        return tasks.map(PersistenceRecordHelpers.mapTask)
    }

    func createLectureTask(
        lectureID: UUID,
        title: String,
        priority: StudyPriority,
        dueDate: Date?
    ) async throws -> StudyTaskDTO {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw StudyWorkspaceError.emptyTitle(entity: "Task")
        }
        guard let lecture = try findActiveLecture(id: lectureID) else {
            throw StudyWorkspaceError.notFound(entity: "Lecture", id: lectureID)
        }

        let now = clock.now
        let maxOrder = (lecture.tasks ?? []).filter { !$0.isDeleted }.map(\.sortOrder).max()
        let task = StudyTaskRecord(
            createdAt: now,
            updatedAt: now,
            originDeviceID: originDeviceID,
            title: trimmed,
            dueDate: dueDate,
            priorityRaw: priority.rawValue,
            sortOrder: SortOrderCalculator.nextOrder(after: maxOrder),
            subject: lecture.subject,
            lecture: lecture
        )
        modelContext.insert(task)
        try saveContext()
        return PersistenceRecordHelpers.mapTask(task)
    }

    func toggleLectureTask(taskID: UUID) async throws -> StudyTaskDTO {
        guard let task = try findActiveTask(id: taskID) else {
            throw StudyWorkspaceError.notFound(entity: "Task", id: taskID)
        }
        try PersistenceRecordHelpers.syncTaskCompletionAndBoardPlacement(
            task: task,
            isCompleted: !task.isCompleted,
            at: clock.now,
            originDeviceID: originDeviceID,
            modelContext: modelContext
        )
        try saveContext()
        return PersistenceRecordHelpers.mapTask(task)
    }

    func deleteLectureTask(taskID: UUID) async throws {
        guard let task = try findActiveTask(id: taskID) else {
            throw StudyWorkspaceError.notFound(entity: "Task", id: taskID)
        }
        let now = clock.now
        if let card = task.card, !card.isDeleted {
            card.task = nil
            PersistenceRecordHelpers.tombstone(card, at: now, originDeviceID: originDeviceID)
            task.card = nil
        }
        for subtask in (task.subtasks ?? []) where !subtask.isDeleted {
            PersistenceRecordHelpers.tombstone(subtask, at: now, originDeviceID: originDeviceID)
        }
        PersistenceRecordHelpers.tombstone(task, at: now, originDeviceID: originDeviceID)
        try saveContext()
    }

    func promoteTaskToBoard(
        taskID: UUID,
        boardID: UUID,
        columnID: UUID?
    ) async throws -> StudyItemDTO {
        guard let task = try findActiveTask(id: taskID) else {
            throw StudyWorkspaceError.notFound(entity: "Task", id: taskID)
        }
        guard let board = try findActiveBoard(id: boardID) else {
            throw StudyWorkspaceError.notFound(entity: "Board", id: boardID)
        }

        // Single source of truth: if already placed on a board, return existing card without duplicating.
        if let existingCard = task.card, !existingCard.isDeleted {
            if existingCard.board?.id == boardID {
                return PersistenceRecordHelpers.mapItem(existingCard)
            }
            throw StudyWorkspaceError.invalidOperation("This task is already linked to board \"\(existingCard.board?.title ?? "another board")\".")
        }

        let columns = try fetch(FetchDescriptor<BoardColumnRecord>(predicate: #Predicate { $0.isDeleted == false }))
            .filter { $0.board?.id == boardID }
            .sorted(by: PersistenceRecordHelpers.sortByOrderThenID)

        let targetColumn: BoardColumnRecord?
        if let columnID {
            guard let found = columns.first(where: { $0.id == columnID }) else {
                throw StudyWorkspaceError.notFound(entity: "Column", id: columnID)
            }
            targetColumn = found
        } else if task.isCompleted {
            targetColumn = columns.first(where: \.isDoneColumn) ?? columns.first
        } else {
            targetColumn = columns.first(where: { !$0.isDoneColumn }) ?? columns.first
        }

        let allItems = try fetch(FetchDescriptor<StudyItemRecord>(predicate: #Predicate { $0.isDeleted == false }))
        let maxOrder = allItems
            .filter { $0.board?.id == boardID && $0.column?.id == targetColumn?.id }
            .map(\.sortOrder)
            .max()

        let now = clock.now
        let item = StudyItemRecord(
            createdAt: now,
            updatedAt: now,
            originDeviceID: originDeviceID,
            title: task.title,
            details: task.lecture?.title ?? "",
            kindRaw: StudyItemKind.lecture.rawValue,
            priorityRaw: task.priorityRaw,
            tagsText: "",
            sortOrder: SortOrderCalculator.nextOrder(after: maxOrder),
            board: board,
            column: targetColumn,
            task: task
        )
        task.card = item
        if let targetColumn, targetColumn.isDoneColumn != task.isCompleted {
            task.isCompleted = targetColumn.isDoneColumn
            task.completedAt = targetColumn.isDoneColumn ? now : nil
        }
        PersistenceRecordHelpers.touch(task, at: now, originDeviceID: originDeviceID)
        modelContext.insert(item)
        try saveContext()
        return PersistenceRecordHelpers.mapItem(item)
    }

    // MARK: - Private Helpers

    private func ensureProgressRecord(for lecture: LectureRecord, at now: Date) -> LectureProgressRecord {
        if let existing = lecture.progress, !existing.isDeleted {
            return existing
        }
        let record = LectureProgressRecord(
            createdAt: now,
            updatedAt: now,
            originDeviceID: originDeviceID,
            lecture: lecture
        )
        lecture.progress = record
        modelContext.insert(record)
        return record
    }

    private func refreshPreviewText(for note: NoteRecord, at now: Date) {
        let preview = (note.blocks ?? [])
            .filter { !$0.isDeleted }
            .sorted(by: PersistenceRecordHelpers.sortByOrderThenID)
            .map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        note.previewText = String(preview.prefix(140))
        PersistenceRecordHelpers.touch(note, at: now, originDeviceID: originDeviceID)
    }

    private func findActiveSubject(id: UUID) throws -> SubjectRecord? {
        try fetch(FetchDescriptor<SubjectRecord>(predicate: #Predicate { $0.id == id && $0.isDeleted == false })).first
    }

    private func findActiveBoard(id: UUID) throws -> StudyBoardRecord? {
        try fetch(FetchDescriptor<StudyBoardRecord>(predicate: #Predicate { $0.id == id && $0.isDeleted == false })).first
    }

    private func findActiveLecture(id: UUID) throws -> LectureRecord? {
        try fetch(FetchDescriptor<LectureRecord>(predicate: #Predicate { $0.id == id && $0.isDeleted == false })).first
    }

    private func findActiveNote(id: UUID) throws -> NoteRecord? {
        try fetch(FetchDescriptor<NoteRecord>(predicate: #Predicate { $0.id == id && $0.isDeleted == false })).first
    }

    private func findActiveNoteBlock(id: UUID) throws -> NoteBlockRecord? {
        try fetch(FetchDescriptor<NoteBlockRecord>(predicate: #Predicate { $0.id == id && $0.isDeleted == false })).first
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

    // MARK: - Mappers

    private static func mapProgress(_ record: LectureProgressRecord) -> LectureProgressDTO {
        let ranges = LectureProgressCalculator.decodeRanges(from: record.watchedRangesData)
        return LectureProgressDTO(
            id: record.id,
            lectureID: record.lecture?.id ?? UUID(),
            lastPositionSeconds: record.lastPositionSeconds,
            watchedRanges: ranges,
            watchedSeconds: record.watchedSeconds,
            isMarkedComplete: record.isMarkedComplete,
            lastWatchedAt: record.lastWatchedAt,
            metadata: PersistenceRecordHelpers.mapMetadata(record)
        )
    }

    private static func mapLecture(_ record: LectureRecord) -> LectureDTO {
        let activeProgress = record.progress.flatMap { $0.isDeleted ? nil : $0 }
        return LectureDTO(
            id: record.id,
            subjectID: record.subject?.isDeleted == false ? record.subject?.id : nil,
            canonicalURL: record.canonicalURL,
            originalURL: record.originalURL,
            videoID: record.videoID,
            title: record.title,
            channelName: record.channelName,
            channelURL: record.channelURL,
            thumbnailURL: record.thumbnailURL,
            durationSeconds: record.durationSeconds,
            priority: StudyPriority.fromRaw(record.priorityRaw),
            metadataStatus: LectureMetadataStatus.fromRaw(record.metadataStatusRaw),
            metadataFetchedAt: record.metadataFetchedAt,
            sortOrder: record.sortOrder,
            seriesTitle: record.seriesTitle,
            progress: activeProgress.map(mapProgress),
            metadata: PersistenceRecordHelpers.mapMetadata(record)
        )
    }

    private static func mapNoteBlock(_ record: NoteBlockRecord) -> NoteBlockDTO {
        NoteBlockDTO(
            id: record.id,
            noteID: record.note?.id ?? UUID(),
            kind: NoteBlockKind.fromRaw(record.kindRaw),
            text: record.text,
            isChecked: record.isChecked,
            indentLevel: record.indentLevel,
            lectureTimestampSeconds: record.lectureTimestampSeconds,
            sortOrder: record.sortOrder,
            metadata: PersistenceRecordHelpers.mapMetadata(record)
        )
    }

    private static func mapNote(_ record: NoteRecord) -> NoteDTO {
        let blocks = (record.blocks ?? [])
            .filter { !$0.isDeleted }
            .sorted(by: PersistenceRecordHelpers.sortByOrderThenID)
            .map(mapNoteBlock)
        return NoteDTO(
            id: record.id,
            subjectID: record.subject?.isDeleted == false ? record.subject?.id : nil,
            lectureID: record.lecture?.isDeleted == false ? record.lecture?.id : nil,
            title: record.title,
            isPinned: record.isPinned,
            previewText: record.previewText,
            sortOrder: record.sortOrder,
            blocks: blocks,
            metadata: PersistenceRecordHelpers.mapMetadata(record)
        )
    }
}
