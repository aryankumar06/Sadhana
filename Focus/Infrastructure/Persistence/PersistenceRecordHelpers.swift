import FocusCore
import Foundation
import SwiftData

/// Shared soft-deletion, sorting, DTO mapping, and task-to-board synchronization helpers across SwiftData repositories.
protocol WorkspaceModelRecord: AnyObject {
    var id: UUID { get }
    var createdAt: Date { get }
    var updatedAt: Date { get set }
    var schemaVersion: Int { get }
    var isDeleted: Bool { get set }
    var deletedAt: Date? { get set }
    var originDeviceID: String { get set }
    var sortOrder: Double { get }
}

extension SubjectRecord: WorkspaceModelRecord {}
extension StudyBoardRecord: WorkspaceModelRecord {}
extension BoardColumnRecord: WorkspaceModelRecord {}
extension StudyItemRecord: WorkspaceModelRecord {}
extension StudyTaskRecord: WorkspaceModelRecord {}
extension LectureRecord: WorkspaceModelRecord {}
extension LectureProgressRecord: WorkspaceModelRecord {}
extension NoteRecord: WorkspaceModelRecord {}
extension NoteBlockRecord: WorkspaceModelRecord {}
extension DSASheetRecord: WorkspaceModelRecord {}
extension DSATopicRecord: WorkspaceModelRecord {}
extension DSAProblemRecord: WorkspaceModelRecord {}
extension RevisionRecordEntity: WorkspaceModelRecord {}

enum PersistenceRecordHelpers {
    static func sortByOrderThenID<T: WorkspaceModelRecord>(_ lhs: T, _ rhs: T) -> Bool {
        lhs.sortOrder != rhs.sortOrder ? lhs.sortOrder < rhs.sortOrder : lhs.id.uuidString < rhs.id.uuidString
    }

    static func touch(_ record: any WorkspaceModelRecord, at date: Date, originDeviceID: String) {
        record.updatedAt = date
        record.originDeviceID = originDeviceID
    }

    static func tombstone(_ record: any WorkspaceModelRecord, at date: Date, originDeviceID: String) {
        record.isDeleted = true
        record.deletedAt = date
        touch(record, at: date, originDeviceID: originDeviceID)
    }

    static func tombstoneBoardTree(_ board: StudyBoardRecord, at now: Date, originDeviceID: String) {
        for column in (board.columns ?? []) where !column.isDeleted {
            tombstone(column, at: now, originDeviceID: originDeviceID)
        }
        for item in (board.items ?? []) where !item.isDeleted {
            if let task = item.task, !task.isDeleted {
                task.card = nil
                touch(task, at: now, originDeviceID: originDeviceID)
            }
            tombstone(item, at: now, originDeviceID: originDeviceID)
        }
        tombstone(board, at: now, originDeviceID: originDeviceID)
    }

    static func tombstoneNoteTree(_ note: NoteRecord, at now: Date, originDeviceID: String) {
        for block in (note.blocks ?? []) where !block.isDeleted {
            tombstone(block, at: now, originDeviceID: originDeviceID)
        }
        tombstone(note, at: now, originDeviceID: originDeviceID)
    }

    static func tombstoneLectureTree(_ lecture: LectureRecord, at now: Date, originDeviceID: String) {
        if let progress = lecture.progress, !progress.isDeleted {
            tombstone(progress, at: now, originDeviceID: originDeviceID)
        }
        for task in (lecture.tasks ?? []) where !task.isDeleted {
            task.lecture = nil
            touch(task, at: now, originDeviceID: originDeviceID)
        }
        for note in (lecture.notes ?? []) where !note.isDeleted {
            note.lecture = nil
            touch(note, at: now, originDeviceID: originDeviceID)
        }
        tombstone(lecture, at: now, originDeviceID: originDeviceID)
    }

    static func tombstoneDSAProblemTree(_ problem: DSAProblemRecord, at now: Date, originDeviceID: String) {
        for revision in (problem.revisions ?? []) where !revision.isDeleted {
            tombstone(revision, at: now, originDeviceID: originDeviceID)
        }
        tombstone(problem, at: now, originDeviceID: originDeviceID)
    }

    static func tombstoneDSASheetTree(_ sheet: DSASheetRecord, at now: Date, originDeviceID: String) {
        for topic in (sheet.topics ?? []) where !topic.isDeleted {
            tombstone(topic, at: now, originDeviceID: originDeviceID)
        }
        for problem in (sheet.problems ?? []) where !problem.isDeleted {
            tombstoneDSAProblemTree(problem, at: now, originDeviceID: originDeviceID)
        }
        tombstone(sheet, at: now, originDeviceID: originDeviceID)
    }

    static func syncTaskCompletionAndBoardPlacement(
        task: StudyTaskRecord,
        isCompleted: Bool,
        at now: Date,
        originDeviceID: String,
        modelContext: ModelContext
    ) throws {
        task.isCompleted = isCompleted
        task.completedAt = isCompleted ? now : nil
        touch(task, at: now, originDeviceID: originDeviceID)

        guard task.parent == nil, let card = task.card, !card.isDeleted, let boardID = card.board?.id else {
            return
        }

        let allColumns = try modelContext.fetch(
            FetchDescriptor<BoardColumnRecord>(predicate: #Predicate { $0.isDeleted == false })
        )
        let columns = allColumns.filter { $0.board?.id == boardID }.sorted(by: sortByOrderThenID)

        let allItems = try modelContext.fetch(
            FetchDescriptor<StudyItemRecord>(predicate: #Predicate { $0.isDeleted == false })
        )
        let boardItems = allItems.filter { $0.board?.id == boardID }

        if isCompleted {
            if let doneColumn = columns.first(where: \.isDoneColumn), card.column?.id != doneColumn.id {
                let maxOrder = boardItems
                    .filter { $0.column?.id == doneColumn.id && $0.id != card.id }
                    .map(\.sortOrder)
                    .max()
                card.column = doneColumn
                card.sortOrder = SortOrderCalculator.nextOrder(after: maxOrder)
                touch(card, at: now, originDeviceID: originDeviceID)
            }
        } else if card.column?.isDoneColumn == true {
            if let reopenColumn = columns.first(where: { !$0.isDoneColumn }) {
                let maxOrder = boardItems
                    .filter { $0.column?.id == reopenColumn.id && $0.id != card.id }
                    .map(\.sortOrder)
                    .max()
                card.column = reopenColumn
                card.sortOrder = SortOrderCalculator.nextOrder(after: maxOrder)
                touch(card, at: now, originDeviceID: originDeviceID)
            }
        }
    }

    static func mapMetadata(_ record: any WorkspaceModelRecord) -> RecordMetadata {
        RecordMetadata(
            createdAt: record.createdAt,
            updatedAt: record.updatedAt,
            schemaVersion: record.schemaVersion,
            isDeleted: record.isDeleted,
            deletedAt: record.deletedAt,
            originDeviceID: record.originDeviceID
        )
    }

    static func mapTask(_ record: StudyTaskRecord) -> StudyTaskDTO {
        let activeCard = record.card.flatMap { $0.isDeleted ? nil : $0 }
        let activeBoard = activeCard?.board.flatMap { $0.isDeleted ? nil : $0 }
        return StudyTaskDTO(
            id: record.id,
            subjectID: record.subject?.isDeleted == false ? record.subject?.id : nil,
            parentTaskID: record.parent?.isDeleted == false ? record.parent?.id : nil,
            lectureID: record.lecture?.isDeleted == false ? record.lecture?.id : nil,
            linkedCardID: activeCard?.id,
            linkedBoardID: activeBoard?.id,
            title: record.title,
            isCompleted: record.isCompleted,
            completedAt: record.completedAt,
            dueDate: record.dueDate,
            plannedMinutes: record.plannedMinutes,
            priority: StudyPriority.fromRaw(record.priorityRaw),
            sortOrder: record.sortOrder,
            metadata: mapMetadata(record)
        )
    }

    static func mapItem(_ record: StudyItemRecord) -> StudyItemDTO {
        let activeTask = record.task.flatMap { $0.isDeleted ? nil : $0 }
        let activeSubtasks = (activeTask?.subtasks ?? [])
            .filter { !$0.isDeleted }
            .sorted(by: sortByOrderThenID)
            .map(mapTask)

        return StudyItemDTO(
            id: record.id,
            boardID: record.board?.id ?? UUID(),
            columnID: record.column?.isDeleted == false ? record.column?.id : nil,
            taskID: activeTask?.id,
            title: record.title,
            details: record.details,
            kind: StudyItemKind.fromRaw(record.kindRaw),
            priority: StudyPriority.fromRaw(record.priorityRaw),
            tags: SortOrderCalculator.parseTags(record.tagsText),
            sortOrder: record.sortOrder,
            metadata: mapMetadata(record),
            task: activeTask.map(mapTask),
            subtasks: activeSubtasks
        )
    }
}
