import Foundation
import SwiftData

/// Versioned SwiftData schema for Milestone 2 (Study Workspace foundation).
///
/// Every model conforms to CloudKit compatibility rules:
/// - No `@Attribute(.unique)` constraints.
/// - Every non-optional stored property has a default value.
/// - Every relationship is optional with `deleteRule: .nullify` and an explicit inverse.
/// - Logical deletion uses soft-delete tombstones (`isDeleted`, `deletedAt`).
enum FocusSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)

    static var models: [any PersistentModel.Type] {
        [
            SubjectRecord.self,
            StudyBoardRecord.self,
            BoardColumnRecord.self,
            StudyItemRecord.self,
            StudyTaskRecord.self,
            LectureRecord.self,
            LectureProgressRecord.self,
            NoteRecord.self,
            NoteBlockRecord.self,
            DSASheetRecord.self,
            DSATopicRecord.self,
            DSAProblemRecord.self,
            RevisionRecordEntity.self,
            StudySessionRecord.self,
            FocusSettingsRecord.self,
            FocusScheduleRecord.self,
            ProgressEventRecord.self,
        ]
    }

    @Model
    final class SubjectRecord {
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var schemaVersion: Int = 1
        var isDeleted: Bool = false
        var deletedAt: Date?
        var originDeviceID: String = ""

        var name: String = ""
        var details: String = ""
        var colorToken: String = "blue"
        var symbolName: String = "book"
        var priorityRaw: String = "medium"
        var targetCompletionDate: Date?
        var targetStudyHours: Double?
        var sortOrder: Double = 0
        var isArchived: Bool = false

        @Relationship(deleteRule: .nullify, inverse: \StudyBoardRecord.subject)
        var boards: [StudyBoardRecord]?

        @Relationship(deleteRule: .nullify, inverse: \StudyTaskRecord.subject)
        var tasks: [StudyTaskRecord]?

        @Relationship(deleteRule: .nullify, inverse: \LectureRecord.subject)
        var lectures: [LectureRecord]?

        @Relationship(deleteRule: .nullify, inverse: \NoteRecord.subject)
        var notes: [NoteRecord]?

        @Relationship(deleteRule: .nullify, inverse: \DSASheetRecord.subject)
        var dsaSheets: [DSASheetRecord]?

        init(
            id: UUID = UUID(),
            createdAt: Date = Date(),
            updatedAt: Date = Date(),
            schemaVersion: Int = 1,
            isDeleted: Bool = false,
            deletedAt: Date? = nil,
            originDeviceID: String = "",
            name: String = "",
            details: String = "",
            colorToken: String = "blue",
            symbolName: String = "book",
            priorityRaw: String = "medium",
            targetCompletionDate: Date? = nil,
            targetStudyHours: Double? = nil,
            sortOrder: Double = 0,
            isArchived: Bool = false
        ) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.schemaVersion = schemaVersion
            self.isDeleted = isDeleted
            self.deletedAt = deletedAt
            self.originDeviceID = originDeviceID
            self.name = name
            self.details = details
            self.colorToken = colorToken
            self.symbolName = symbolName
            self.priorityRaw = priorityRaw
            self.targetCompletionDate = targetCompletionDate
            self.targetStudyHours = targetStudyHours
            self.sortOrder = sortOrder
            self.isArchived = isArchived
        }
    }

    @Model
    final class StudyBoardRecord {
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var schemaVersion: Int = 1
        var isDeleted: Bool = false
        var deletedAt: Date?
        var originDeviceID: String = ""

        var title: String = ""
        var defaultViewRaw: String = "kanban"
        var sortOrder: Double = 0
        var isArchived: Bool = false

        var subject: SubjectRecord?

        @Relationship(deleteRule: .nullify, inverse: \BoardColumnRecord.board)
        var columns: [BoardColumnRecord]?

        @Relationship(deleteRule: .nullify, inverse: \StudyItemRecord.board)
        var items: [StudyItemRecord]?

        init(
            id: UUID = UUID(),
            createdAt: Date = Date(),
            updatedAt: Date = Date(),
            schemaVersion: Int = 1,
            isDeleted: Bool = false,
            deletedAt: Date? = nil,
            originDeviceID: String = "",
            title: String = "",
            defaultViewRaw: String = "kanban",
            sortOrder: Double = 0,
            isArchived: Bool = false,
            subject: SubjectRecord? = nil
        ) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.schemaVersion = schemaVersion
            self.isDeleted = isDeleted
            self.deletedAt = deletedAt
            self.originDeviceID = originDeviceID
            self.title = title
            self.defaultViewRaw = defaultViewRaw
            self.sortOrder = sortOrder
            self.isArchived = isArchived
            self.subject = subject
        }
    }

    @Model
    final class BoardColumnRecord {
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var schemaVersion: Int = 1
        var isDeleted: Bool = false
        var deletedAt: Date?
        var originDeviceID: String = ""

        var title: String = ""
        var kindRaw: String = "custom"
        var isDoneColumn: Bool = false
        var sortOrder: Double = 0

        var board: StudyBoardRecord?

        @Relationship(deleteRule: .nullify, inverse: \StudyItemRecord.column)
        var items: [StudyItemRecord]?

        init(
            id: UUID = UUID(),
            createdAt: Date = Date(),
            updatedAt: Date = Date(),
            schemaVersion: Int = 1,
            isDeleted: Bool = false,
            deletedAt: Date? = nil,
            originDeviceID: String = "",
            title: String = "",
            kindRaw: String = "custom",
            isDoneColumn: Bool = false,
            sortOrder: Double = 0,
            board: StudyBoardRecord? = nil
        ) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.schemaVersion = schemaVersion
            self.isDeleted = isDeleted
            self.deletedAt = deletedAt
            self.originDeviceID = originDeviceID
            self.title = title
            self.kindRaw = kindRaw
            self.isDoneColumn = isDoneColumn
            self.sortOrder = sortOrder
            self.board = board
        }
    }

    @Model
    final class StudyItemRecord {
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var schemaVersion: Int = 1
        var isDeleted: Bool = false
        var deletedAt: Date?
        var originDeviceID: String = ""

        var title: String = ""
        var details: String = ""
        var kindRaw: String = "general"
        var priorityRaw: String = "none"
        var tagsText: String = ""
        var sortOrder: Double = 0

        var board: StudyBoardRecord?
        var column: BoardColumnRecord?

        @Relationship(deleteRule: .nullify, inverse: \StudyTaskRecord.card)
        var task: StudyTaskRecord?

        init(
            id: UUID = UUID(),
            createdAt: Date = Date(),
            updatedAt: Date = Date(),
            schemaVersion: Int = 1,
            isDeleted: Bool = false,
            deletedAt: Date? = nil,
            originDeviceID: String = "",
            title: String = "",
            details: String = "",
            kindRaw: String = "general",
            priorityRaw: String = "none",
            tagsText: String = "",
            sortOrder: Double = 0,
            board: StudyBoardRecord? = nil,
            column: BoardColumnRecord? = nil,
            task: StudyTaskRecord? = nil
        ) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.schemaVersion = schemaVersion
            self.isDeleted = isDeleted
            self.deletedAt = deletedAt
            self.originDeviceID = originDeviceID
            self.title = title
            self.details = details
            self.kindRaw = kindRaw
            self.priorityRaw = priorityRaw
            self.tagsText = tagsText
            self.sortOrder = sortOrder
            self.board = board
            self.column = column
            self.task = task
        }
    }

    @Model
    final class StudyTaskRecord {
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var schemaVersion: Int = 1
        var isDeleted: Bool = false
        var deletedAt: Date?
        var originDeviceID: String = ""

        var title: String = ""
        var isCompleted: Bool = false
        var completedAt: Date?
        var dueDate: Date?
        var plannedMinutes: Int = 0
        var priorityRaw: String = "none"
        var sortOrder: Double = 0

        var subject: SubjectRecord?
        var card: StudyItemRecord?
        var parent: StudyTaskRecord?
        var lecture: LectureRecord?

        @Relationship(deleteRule: .nullify, inverse: \StudyTaskRecord.parent)
        var subtasks: [StudyTaskRecord]?

        init(
            id: UUID = UUID(),
            createdAt: Date = Date(),
            updatedAt: Date = Date(),
            schemaVersion: Int = 1,
            isDeleted: Bool = false,
            deletedAt: Date? = nil,
            originDeviceID: String = "",
            title: String = "",
            isCompleted: Bool = false,
            completedAt: Date? = nil,
            dueDate: Date? = nil,
            plannedMinutes: Int = 0,
            priorityRaw: String = "none",
            sortOrder: Double = 0,
            subject: SubjectRecord? = nil,
            card: StudyItemRecord? = nil,
            parent: StudyTaskRecord? = nil,
            lecture: LectureRecord? = nil
        ) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.schemaVersion = schemaVersion
            self.isDeleted = isDeleted
            self.deletedAt = deletedAt
            self.originDeviceID = originDeviceID
            self.title = title
            self.isCompleted = isCompleted
            self.completedAt = completedAt
            self.dueDate = dueDate
            self.plannedMinutes = plannedMinutes
            self.priorityRaw = priorityRaw
            self.sortOrder = sortOrder
            self.subject = subject
            self.card = card
            self.parent = parent
            self.lecture = lecture
        }
    }

    @Model
    final class LectureRecord {
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var schemaVersion: Int = 1
        var isDeleted: Bool = false
        var deletedAt: Date?
        var originDeviceID: String = ""

        var canonicalURL: String = ""
        var originalURL: String = ""
        var videoID: String = ""
        var title: String = ""
        var channelName: String = ""
        var channelURL: String = ""
        var thumbnailURL: String = ""
        var durationSeconds: Int?
        var priorityRaw: String = "medium"
        var metadataStatusRaw: String = "manual"
        var metadataFetchedAt: Date?
        var sortOrder: Double = 0
        var seriesTitle: String = ""

        var subject: SubjectRecord?

        @Relationship(deleteRule: .nullify, inverse: \LectureProgressRecord.lecture)
        var progress: LectureProgressRecord?

        @Relationship(deleteRule: .nullify, inverse: \StudyTaskRecord.lecture)
        var tasks: [StudyTaskRecord]?

        @Relationship(deleteRule: .nullify, inverse: \NoteRecord.lecture)
        var notes: [NoteRecord]?

        init(
            id: UUID = UUID(),
            createdAt: Date = Date(),
            updatedAt: Date = Date(),
            schemaVersion: Int = 1,
            isDeleted: Bool = false,
            deletedAt: Date? = nil,
            originDeviceID: String = "",
            canonicalURL: String = "",
            originalURL: String = "",
            videoID: String = "",
            title: String = "",
            channelName: String = "",
            channelURL: String = "",
            thumbnailURL: String = "",
            durationSeconds: Int? = nil,
            priorityRaw: String = "medium",
            metadataStatusRaw: String = "manual",
            metadataFetchedAt: Date? = nil,
            sortOrder: Double = 0,
            seriesTitle: String = "",
            subject: SubjectRecord? = nil
        ) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.schemaVersion = schemaVersion
            self.isDeleted = isDeleted
            self.deletedAt = deletedAt
            self.originDeviceID = originDeviceID
            self.canonicalURL = canonicalURL
            self.originalURL = originalURL
            self.videoID = videoID
            self.title = title
            self.channelName = channelName
            self.channelURL = channelURL
            self.thumbnailURL = thumbnailURL
            self.durationSeconds = durationSeconds
            self.priorityRaw = priorityRaw
            self.metadataStatusRaw = metadataStatusRaw
            self.metadataFetchedAt = metadataFetchedAt
            self.sortOrder = sortOrder
            self.seriesTitle = seriesTitle
            self.subject = subject
        }
    }

    @Model
    final class LectureProgressRecord {
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var schemaVersion: Int = 1
        var isDeleted: Bool = false
        var deletedAt: Date?
        var originDeviceID: String = ""

        var lastPositionSeconds: Int = 0
        var watchedRangesData: Data = Data()
        var watchedSeconds: Int = 0
        var isMarkedComplete: Bool = false
        var lastWatchedAt: Date?
        var sortOrder: Double = 0

        var lecture: LectureRecord?

        init(
            id: UUID = UUID(),
            createdAt: Date = Date(),
            updatedAt: Date = Date(),
            schemaVersion: Int = 1,
            isDeleted: Bool = false,
            deletedAt: Date? = nil,
            originDeviceID: String = "",
            lastPositionSeconds: Int = 0,
            watchedRangesData: Data = Data(),
            watchedSeconds: Int = 0,
            isMarkedComplete: Bool = false,
            lastWatchedAt: Date? = nil,
            sortOrder: Double = 0,
            lecture: LectureRecord? = nil
        ) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.schemaVersion = schemaVersion
            self.isDeleted = isDeleted
            self.deletedAt = deletedAt
            self.originDeviceID = originDeviceID
            self.lastPositionSeconds = lastPositionSeconds
            self.watchedRangesData = watchedRangesData
            self.watchedSeconds = watchedSeconds
            self.isMarkedComplete = isMarkedComplete
            self.lastWatchedAt = lastWatchedAt
            self.sortOrder = sortOrder
            self.lecture = lecture
        }
    }

    @Model
    final class NoteRecord {
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var schemaVersion: Int = 1
        var isDeleted: Bool = false
        var deletedAt: Date?
        var originDeviceID: String = ""

        var title: String = ""
        var isPinned: Bool = false
        var previewText: String = ""
        var sortOrder: Double = 0

        var subject: SubjectRecord?
        var lecture: LectureRecord?

        @Relationship(deleteRule: .nullify, inverse: \NoteBlockRecord.note)
        var blocks: [NoteBlockRecord]?

        init(
            id: UUID = UUID(),
            createdAt: Date = Date(),
            updatedAt: Date = Date(),
            schemaVersion: Int = 1,
            isDeleted: Bool = false,
            deletedAt: Date? = nil,
            originDeviceID: String = "",
            title: String = "",
            isPinned: Bool = false,
            previewText: String = "",
            sortOrder: Double = 0,
            subject: SubjectRecord? = nil,
            lecture: LectureRecord? = nil
        ) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.schemaVersion = schemaVersion
            self.isDeleted = isDeleted
            self.deletedAt = deletedAt
            self.originDeviceID = originDeviceID
            self.title = title
            self.isPinned = isPinned
            self.previewText = previewText
            self.sortOrder = sortOrder
            self.subject = subject
            self.lecture = lecture
        }
    }

    @Model
    final class NoteBlockRecord {
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var schemaVersion: Int = 1
        var isDeleted: Bool = false
        var deletedAt: Date?
        var originDeviceID: String = ""

        var kindRaw: String = "paragraph"
        var text: String = ""
        var isChecked: Bool = false
        var indentLevel: Int = 0
        var lectureTimestampSeconds: Int?
        var sortOrder: Double = 0

        var note: NoteRecord?

        init(
            id: UUID = UUID(),
            createdAt: Date = Date(),
            updatedAt: Date = Date(),
            schemaVersion: Int = 1,
            isDeleted: Bool = false,
            deletedAt: Date? = nil,
            originDeviceID: String = "",
            kindRaw: String = "paragraph",
            text: String = "",
            isChecked: Bool = false,
            indentLevel: Int = 0,
            lectureTimestampSeconds: Int? = nil,
            sortOrder: Double = 0,
            note: NoteRecord? = nil
        ) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.schemaVersion = schemaVersion
            self.isDeleted = isDeleted
            self.deletedAt = deletedAt
            self.originDeviceID = originDeviceID
            self.kindRaw = kindRaw
            self.text = text
            self.isChecked = isChecked
            self.indentLevel = indentLevel
            self.lectureTimestampSeconds = lectureTimestampSeconds
            self.sortOrder = sortOrder
            self.note = note
        }
    }

    @Model
    final class DSASheetRecord {
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var schemaVersion: Int = 1
        var isDeleted: Bool = false
        var deletedAt: Date?
        var originDeviceID: String = ""

        var name: String = ""
        var details: String = ""
        var sourceLabel: String = ""
        var targetCompletionDate: Date?
        var importedAt: Date?
        var sortOrder: Double = 0
        var isArchived: Bool = false

        var subject: SubjectRecord?

        @Relationship(deleteRule: .nullify, inverse: \DSATopicRecord.sheet)
        var topics: [DSATopicRecord]?

        @Relationship(deleteRule: .nullify, inverse: \DSAProblemRecord.sheet)
        var problems: [DSAProblemRecord]?

        init(
            id: UUID = UUID(),
            createdAt: Date = Date(),
            updatedAt: Date = Date(),
            schemaVersion: Int = 1,
            isDeleted: Bool = false,
            deletedAt: Date? = nil,
            originDeviceID: String = "",
            name: String = "",
            details: String = "",
            sourceLabel: String = "",
            targetCompletionDate: Date? = nil,
            importedAt: Date? = nil,
            sortOrder: Double = 0,
            isArchived: Bool = false,
            subject: SubjectRecord? = nil
        ) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.schemaVersion = schemaVersion
            self.isDeleted = isDeleted
            self.deletedAt = deletedAt
            self.originDeviceID = originDeviceID
            self.name = name
            self.details = details
            self.sourceLabel = sourceLabel
            self.targetCompletionDate = targetCompletionDate
            self.importedAt = importedAt
            self.sortOrder = sortOrder
            self.isArchived = isArchived
            self.subject = subject
        }
    }

    @Model
    final class DSATopicRecord {
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var schemaVersion: Int = 1
        var isDeleted: Bool = false
        var deletedAt: Date?
        var originDeviceID: String = ""

        var name: String = ""
        var sortOrder: Double = 0

        var sheet: DSASheetRecord?

        @Relationship(deleteRule: .nullify, inverse: \DSAProblemRecord.topic)
        var problems: [DSAProblemRecord]?

        init(
            id: UUID = UUID(),
            createdAt: Date = Date(),
            updatedAt: Date = Date(),
            schemaVersion: Int = 1,
            isDeleted: Bool = false,
            deletedAt: Date? = nil,
            originDeviceID: String = "",
            name: String = "",
            sortOrder: Double = 0,
            sheet: DSASheetRecord? = nil
        ) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.schemaVersion = schemaVersion
            self.isDeleted = isDeleted
            self.deletedAt = deletedAt
            self.originDeviceID = originDeviceID
            self.name = name
            self.sortOrder = sortOrder
            self.sheet = sheet
        }
    }

    @Model
    final class DSAProblemRecord {
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var schemaVersion: Int = 1
        var isDeleted: Bool = false
        var deletedAt: Date?
        var originDeviceID: String = ""

        var title: String = ""
        var urlString: String = ""
        var platformRaw: String = "other"
        var difficultyRaw: String = "unrated"
        var statusRaw: String = "notStarted"
        var notesText: String = ""
        var solutionApproach: String = ""
        var timeSpentSeconds: Int = 0
        var attemptCount: Int = 0
        var lastAttemptedAt: Date?
        var solvedAt: Date?
        var nextRevisionDate: Date?
        var tagsText: String = ""
        var importKey: String = ""
        var sortOrder: Double = 0

        var sheet: DSASheetRecord?
        var topic: DSATopicRecord?

        @Relationship(deleteRule: .nullify, inverse: \RevisionRecordEntity.problem)
        var revisions: [RevisionRecordEntity]?

        init(
            id: UUID = UUID(),
            createdAt: Date = Date(),
            updatedAt: Date = Date(),
            schemaVersion: Int = 1,
            isDeleted: Bool = false,
            deletedAt: Date? = nil,
            originDeviceID: String = "",
            title: String = "",
            urlString: String = "",
            platformRaw: String = "other",
            difficultyRaw: String = "unrated",
            statusRaw: String = "notStarted",
            notesText: String = "",
            solutionApproach: String = "",
            timeSpentSeconds: Int = 0,
            attemptCount: Int = 0,
            lastAttemptedAt: Date? = nil,
            solvedAt: Date? = nil,
            nextRevisionDate: Date? = nil,
            tagsText: String = "",
            importKey: String = "",
            sortOrder: Double = 0,
            sheet: DSASheetRecord? = nil,
            topic: DSATopicRecord? = nil
        ) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.schemaVersion = schemaVersion
            self.isDeleted = isDeleted
            self.deletedAt = deletedAt
            self.originDeviceID = originDeviceID
            self.title = title
            self.urlString = urlString
            self.platformRaw = platformRaw
            self.difficultyRaw = difficultyRaw
            self.statusRaw = statusRaw
            self.notesText = notesText
            self.solutionApproach = solutionApproach
            self.timeSpentSeconds = timeSpentSeconds
            self.attemptCount = attemptCount
            self.lastAttemptedAt = lastAttemptedAt
            self.solvedAt = solvedAt
            self.nextRevisionDate = nextRevisionDate
            self.tagsText = tagsText
            self.importKey = importKey
            self.sortOrder = sortOrder
            self.sheet = sheet
            self.topic = topic
        }
    }

    @Model
    final class RevisionRecordEntity {
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var schemaVersion: Int = 1
        var isDeleted: Bool = false
        var deletedAt: Date?
        var originDeviceID: String = ""

        var sequenceNumber: Int = 1
        var scheduledFor: Date = Date()
        var completedAt: Date?
        var outcomeRaw: String = "pending"
        var intervalDays: Int = 1
        var sortOrder: Double = 0

        var problem: DSAProblemRecord?

        init(
            id: UUID = UUID(),
            createdAt: Date = Date(),
            updatedAt: Date = Date(),
            schemaVersion: Int = 1,
            isDeleted: Bool = false,
            deletedAt: Date? = nil,
            originDeviceID: String = "",
            sequenceNumber: Int = 1,
            scheduledFor: Date = Date(),
            completedAt: Date? = nil,
            outcomeRaw: String = "pending",
            intervalDays: Int = 1,
            sortOrder: Double = 0,
            problem: DSAProblemRecord? = nil
        ) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.schemaVersion = schemaVersion
            self.isDeleted = isDeleted
            self.deletedAt = deletedAt
            self.originDeviceID = originDeviceID
            self.sequenceNumber = sequenceNumber
            self.scheduledFor = scheduledFor
            self.completedAt = completedAt
            self.outcomeRaw = outcomeRaw
            self.intervalDays = intervalDays
            self.sortOrder = sortOrder
            self.problem = problem
        }
    }

    @Model
    final class StudySessionRecord {
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var schemaVersion: Int = 1
        var isDeleted: Bool = false
        var deletedAt: Date?
        var originDeviceID: String = ""
        var sortOrder: Double = 0

        var title: String = ""
        var modeRaw: String = "deep_study"
        var stateRaw: String = "starting"
        var startedAt: Date = Date()
        var endedAt: Date?
        var plannedBlockSeconds: Int = 5400
        var plannedBreakSeconds: Int = 900
        var plannedFocusSeconds: Int = 5400
        var targetCycles: Int = 1
        var completedCycles: Int = 0
        var currentIntervalStartedAt: Date?
        var currentIntervalEndsAt: Date?
        var focusedSeconds: Int = 0
        var breakSeconds: Int = 0
        var intervalsData: Data = Data()
        var blockDistractions: Bool = true
        var breakShieldPolicyRaw: String = "lift_session_shields"
        var sourceRaw: String = "iphone"
        var subjectID: UUID?
        var lectureID: UUID?
        var dsaProblemID: UUID?
        var studyTaskID: UUID?
        var failureReason: String?

        init(
            id: UUID = UUID(),
            createdAt: Date = Date(),
            updatedAt: Date = Date(),
            schemaVersion: Int = 1,
            isDeleted: Bool = false,
            deletedAt: Date? = nil,
            originDeviceID: String = "",
            sortOrder: Double = 0,
            title: String = "",
            modeRaw: String = "deep_study",
            stateRaw: String = "starting",
            startedAt: Date = Date(),
            endedAt: Date? = nil,
            plannedBlockSeconds: Int = 5400,
            plannedBreakSeconds: Int = 900,
            plannedFocusSeconds: Int = 5400,
            targetCycles: Int = 1,
            completedCycles: Int = 0,
            currentIntervalStartedAt: Date? = nil,
            currentIntervalEndsAt: Date? = nil,
            focusedSeconds: Int = 0,
            breakSeconds: Int = 0,
            intervalsData: Data = Data(),
            blockDistractions: Bool = true,
            breakShieldPolicyRaw: String = "lift_session_shields",
            sourceRaw: String = "iphone",
            subjectID: UUID? = nil,
            lectureID: UUID? = nil,
            dsaProblemID: UUID? = nil,
            studyTaskID: UUID? = nil,
            failureReason: String? = nil
        ) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.schemaVersion = schemaVersion
            self.isDeleted = isDeleted
            self.deletedAt = deletedAt
            self.originDeviceID = originDeviceID
            self.sortOrder = sortOrder
            self.title = title
            self.modeRaw = modeRaw
            self.stateRaw = stateRaw
            self.startedAt = startedAt
            self.endedAt = endedAt
            self.plannedBlockSeconds = plannedBlockSeconds
            self.plannedBreakSeconds = plannedBreakSeconds
            self.plannedFocusSeconds = plannedFocusSeconds
            self.targetCycles = targetCycles
            self.completedCycles = completedCycles
            self.currentIntervalStartedAt = currentIntervalStartedAt
            self.currentIntervalEndsAt = currentIntervalEndsAt
            self.focusedSeconds = focusedSeconds
            self.breakSeconds = breakSeconds
            self.intervalsData = intervalsData
            self.blockDistractions = blockDistractions
            self.breakShieldPolicyRaw = breakShieldPolicyRaw
            self.sourceRaw = sourceRaw
            self.subjectID = subjectID
            self.lectureID = lectureID
            self.dsaProblemID = dsaProblemID
            self.studyTaskID = studyTaskID
            self.failureReason = failureReason
        }
    }

    @Model
    final class FocusSettingsRecord {
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var schemaVersion: Int = 1
        var isDeleted: Bool = false
        var deletedAt: Date?
        var originDeviceID: String = ""
        var sortOrder: Double = 0

        var dailyFocusGoalSeconds: Int = 21600
        var defaultSessionMinutes: Int = 90
        var defaultBreakMinutes: Int = 15
        var breakShieldPolicyRaw: String = "lift_session_shields"
        var strictMode: Bool = false
        var notificationsEnabled: Bool = true
        var calendarDayResetHour: Int = 0
        var appearanceModeRaw: String = "system"
        var themeColorRaw: String = "blue"
        var fontScaleRaw: String = "standard"
        var showTimerSeconds: Bool = true
        var hapticsEnabled: Bool = true
        var autoBlockOnFocusStart: Bool = false
        var revisionPresetRaw: String = "standard"

        init(
            id: UUID = UUID(),
            createdAt: Date = Date(),
            updatedAt: Date = Date(),
            schemaVersion: Int = 1,
            isDeleted: Bool = false,
            deletedAt: Date? = nil,
            originDeviceID: String = "",
            sortOrder: Double = 0,
            dailyFocusGoalSeconds: Int = 21600,
            defaultSessionMinutes: Int = 90,
            defaultBreakMinutes: Int = 15,
            breakShieldPolicyRaw: String = "lift_session_shields",
            strictMode: Bool = false,
            notificationsEnabled: Bool = true,
            calendarDayResetHour: Int = 0,
            appearanceModeRaw: String = "system",
            themeColorRaw: String = "blue",
            fontScaleRaw: String = "standard",
            showTimerSeconds: Bool = true,
            hapticsEnabled: Bool = true,
            autoBlockOnFocusStart: Bool = false,
            revisionPresetRaw: String = "standard"
        ) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.schemaVersion = schemaVersion
            self.isDeleted = isDeleted
            self.deletedAt = deletedAt
            self.originDeviceID = originDeviceID
            self.sortOrder = sortOrder
            self.dailyFocusGoalSeconds = dailyFocusGoalSeconds
            self.defaultSessionMinutes = defaultSessionMinutes
            self.defaultBreakMinutes = defaultBreakMinutes
            self.breakShieldPolicyRaw = breakShieldPolicyRaw
            self.strictMode = strictMode
            self.notificationsEnabled = notificationsEnabled
            self.calendarDayResetHour = calendarDayResetHour
            self.appearanceModeRaw = appearanceModeRaw
            self.themeColorRaw = themeColorRaw
            self.fontScaleRaw = fontScaleRaw
            self.showTimerSeconds = showTimerSeconds
            self.hapticsEnabled = hapticsEnabled
            self.autoBlockOnFocusStart = autoBlockOnFocusStart
            self.revisionPresetRaw = revisionPresetRaw
        }
    }

    @Model
    final class FocusScheduleRecord {
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var schemaVersion: Int = 1
        var isDeleted: Bool = false
        var deletedAt: Date?
        var originDeviceID: String = ""
        var sortOrder: Double = 0

        var title: String = ""
        var modeRaw: String = "deep_study"
        var startHour: Int = 9
        var startMinute: Int = 0
        var endHour: Int = 12
        var endMinute: Int = 0
        var weekdaysMask: Int = 127
        var isEnabled: Bool = true
        var subjectID: UUID?
        var lectureID: UUID?
        var dsaProblemID: UUID?

        init(
            id: UUID = UUID(),
            createdAt: Date = Date(),
            updatedAt: Date = Date(),
            schemaVersion: Int = 1,
            isDeleted: Bool = false,
            deletedAt: Date? = nil,
            originDeviceID: String = "",
            sortOrder: Double = 0,
            title: String = "",
            modeRaw: String = "deep_study",
            startHour: Int = 9,
            startMinute: Int = 0,
            endHour: Int = 12,
            endMinute: Int = 0,
            weekdaysMask: Int = 127,
            isEnabled: Bool = true,
            subjectID: UUID? = nil,
            lectureID: UUID? = nil,
            dsaProblemID: UUID? = nil
        ) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.schemaVersion = schemaVersion
            self.isDeleted = isDeleted
            self.deletedAt = deletedAt
            self.originDeviceID = originDeviceID
            self.sortOrder = sortOrder
            self.title = title
            self.modeRaw = modeRaw
            self.startHour = startHour
            self.startMinute = startMinute
            self.endHour = endHour
            self.endMinute = endMinute
            self.weekdaysMask = weekdaysMask
            self.isEnabled = isEnabled
            self.subjectID = subjectID
            self.lectureID = lectureID
            self.dsaProblemID = dsaProblemID
        }
    }

    @Model
    final class ProgressEventRecord {
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var schemaVersion: Int = 1
        var isDeleted: Bool = false
        var deletedAt: Date?
        var originDeviceID: String = ""
        var sortOrder: Double = 0

        var kindRaw: String = "focus_block_completed"
        var occurredAt: Date = Date()
        var calendarDayKey: String = ""
        var durationSeconds: Int = 0
        var modeRaw: String?
        var sessionID: UUID?
        var subjectID: UUID?
        var lectureID: UUID?
        var dsaProblemID: UUID?
        var studyTaskID: UUID?

        init(
            id: UUID = UUID(),
            createdAt: Date = Date(),
            updatedAt: Date = Date(),
            schemaVersion: Int = 1,
            isDeleted: Bool = false,
            deletedAt: Date? = nil,
            originDeviceID: String = "",
            sortOrder: Double = 0,
            kindRaw: String = "focus_block_completed",
            occurredAt: Date = Date(),
            calendarDayKey: String = "",
            durationSeconds: Int = 0,
            modeRaw: String? = nil,
            sessionID: UUID? = nil,
            subjectID: UUID? = nil,
            lectureID: UUID? = nil,
            dsaProblemID: UUID? = nil,
            studyTaskID: UUID? = nil
        ) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.schemaVersion = schemaVersion
            self.isDeleted = isDeleted
            self.deletedAt = deletedAt
            self.originDeviceID = originDeviceID
            self.sortOrder = sortOrder
            self.kindRaw = kindRaw
            self.occurredAt = occurredAt
            self.calendarDayKey = calendarDayKey
            self.durationSeconds = durationSeconds
            self.modeRaw = modeRaw
            self.sessionID = sessionID
            self.subjectID = subjectID
            self.lectureID = lectureID
            self.dsaProblemID = dsaProblemID
            self.studyTaskID = studyTaskID
        }
    }
}

typealias SubjectRecord = FocusSchemaV1.SubjectRecord
typealias StudyBoardRecord = FocusSchemaV1.StudyBoardRecord
typealias BoardColumnRecord = FocusSchemaV1.BoardColumnRecord
typealias StudyItemRecord = FocusSchemaV1.StudyItemRecord
typealias StudyTaskRecord = FocusSchemaV1.StudyTaskRecord
typealias LectureRecord = FocusSchemaV1.LectureRecord
typealias LectureProgressRecord = FocusSchemaV1.LectureProgressRecord
typealias NoteRecord = FocusSchemaV1.NoteRecord
typealias NoteBlockRecord = FocusSchemaV1.NoteBlockRecord
typealias DSASheetRecord = FocusSchemaV1.DSASheetRecord
typealias DSATopicRecord = FocusSchemaV1.DSATopicRecord
typealias DSAProblemRecord = FocusSchemaV1.DSAProblemRecord
typealias RevisionRecordEntity = FocusSchemaV1.RevisionRecordEntity
typealias StudySessionRecord = FocusSchemaV1.StudySessionRecord
typealias FocusSettingsRecord = FocusSchemaV1.FocusSettingsRecord
typealias FocusScheduleRecord = FocusSchemaV1.FocusScheduleRecord
typealias ProgressEventRecord = FocusSchemaV1.ProgressEventRecord

enum FocusMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [FocusSchemaV1.self]
    }

    static var stages: [MigrationStage] {
        []
    }
}
