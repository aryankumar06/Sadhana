import Foundation

/// Priority levels shared across subjects, board cards, and tasks.
public enum StudyPriority: String, Sendable, Equatable, Codable, CaseIterable, Comparable {
    case none
    case low
    case medium
    case high

    private var sortRank: Int {
        switch self {
        case .none: 0
        case .low: 1
        case .medium: 2
        case .high: 3
        }
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.sortRank < rhs.sortRank
    }

    public var displayName: String {
        switch self {
        case .none: "None"
        case .low: "Low"
        case .medium: "Medium"
        case .high: "High"
        }
    }

    public static func fromRaw(_ rawValue: String) -> Self {
        Self(rawValue: rawValue) ?? .none
    }
}

/// Default presentation mode for a study board. Both presentations share the exact same underlying data.
public enum BoardViewMode: String, Sendable, Equatable, Codable, CaseIterable {
    case kanban
    case list

    public var displayName: String {
        switch self {
        case .kanban: "Kanban"
        case .list: "List"
        }
    }

    public static func fromRaw(_ rawValue: String) -> Self {
        Self(rawValue: rawValue) ?? .kanban
    }
}

/// Logical category of a column on a study board.
public enum BoardColumnKind: String, Sendable, Equatable, Codable, CaseIterable {
    case backlog
    case planned
    case inProgress
    case review
    case done
    case custom

    public var defaultTitle: String {
        switch self {
        case .backlog: "Backlog"
        case .planned: "Planned"
        case .inProgress: "In Progress"
        case .review: "Review"
        case .done: "Completed"
        case .custom: "Custom"
        }
    }

    public static func fromRaw(_ rawValue: String) -> Self {
        Self(rawValue: rawValue) ?? .custom
    }
}

/// Classification of a study board card.
public enum StudyItemKind: String, Sendable, Equatable, Codable, CaseIterable {
    case general
    case lecture
    case dsa
    case revision

    public var displayName: String {
        switch self {
        case .general: "General"
        case .lecture: "Lecture"
        case .dsa: "DSA"
        case .revision: "Revision"
        }
    }

    public static func fromRaw(_ rawValue: String) -> Self {
        Self(rawValue: rawValue) ?? .general
    }
}

/// Common sync and tombstone metadata carried by persisted entities.
public struct RecordMetadata: Sendable, Equatable, Codable {
    public static let currentSchemaVersion = 1

    public let createdAt: Date
    public let updatedAt: Date
    public let schemaVersion: Int
    public let isDeleted: Bool
    public let deletedAt: Date?
    public let originDeviceID: String

    public init(
        createdAt: Date,
        updatedAt: Date,
        schemaVersion: Int = RecordMetadata.currentSchemaVersion,
        isDeleted: Bool = false,
        deletedAt: Date? = nil,
        originDeviceID: String = ""
    ) {
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.schemaVersion = schemaVersion
        self.isDeleted = isDeleted
        self.deletedAt = deletedAt
        self.originDeviceID = originDeviceID
    }
}

/// Value-type representation of a study subject (e.g. Operating Systems, DBMS, DSA).
public struct SubjectDTO: Sendable, Equatable, Identifiable, Codable {
    public let id: UUID
    public var name: String
    public var details: String
    public var colorToken: String
    public var symbolName: String
    public var priority: StudyPriority
    public var targetCompletionDate: Date?
    public var targetStudyHours: Double?
    public var sortOrder: Double
    public var isArchived: Bool
    public var metadata: RecordMetadata

    public init(
        id: UUID = UUID(),
        name: String,
        details: String = "",
        colorToken: String = "blue",
        symbolName: String = "book",
        priority: StudyPriority = .medium,
        targetCompletionDate: Date? = nil,
        targetStudyHours: Double? = nil,
        sortOrder: Double = 0,
        isArchived: Bool = false,
        metadata: RecordMetadata
    ) {
        self.id = id
        self.name = name
        self.details = details
        self.colorToken = colorToken
        self.symbolName = symbolName
        self.priority = priority
        self.targetCompletionDate = targetCompletionDate
        self.targetStudyHours = targetStudyHours
        self.sortOrder = sortOrder
        self.isArchived = isArchived
        self.metadata = metadata
    }
}

/// Aggregated subject row with board and canonical task completion counts.
public struct SubjectSummary: Sendable, Equatable, Identifiable {
    public var id: UUID { subject.id }
    public let subject: SubjectDTO
    public let boardCount: Int
    public let totalTaskCount: Int
    public let completedTaskCount: Int

    public var completionFraction: Double {
        guard totalTaskCount > 0 else { return 0 }
        return Double(completedTaskCount) / Double(totalTaskCount)
    }

    public init(
        subject: SubjectDTO,
        boardCount: Int,
        totalTaskCount: Int,
        completedTaskCount: Int
    ) {
        self.subject = subject
        self.boardCount = max(0, boardCount)
        self.totalTaskCount = max(0, totalTaskCount)
        self.completedTaskCount = min(max(0, completedTaskCount), max(0, totalTaskCount))
    }
}

/// Value-type representation of a study board.
public struct StudyBoardDTO: Sendable, Equatable, Identifiable, Codable {
    public let id: UUID
    public var subjectID: UUID?
    public var title: String
    public var defaultView: BoardViewMode
    public var sortOrder: Double
    public var isArchived: Bool
    public var metadata: RecordMetadata

    public init(
        id: UUID = UUID(),
        subjectID: UUID? = nil,
        title: String,
        defaultView: BoardViewMode = .kanban,
        sortOrder: Double = 0,
        isArchived: Bool = false,
        metadata: RecordMetadata
    ) {
        self.id = id
        self.subjectID = subjectID
        self.title = title
        self.defaultView = defaultView
        self.sortOrder = sortOrder
        self.isArchived = isArchived
        self.metadata = metadata
    }
}

/// Value-type representation of a column on a `StudyBoard`.
public struct BoardColumnDTO: Sendable, Equatable, Identifiable, Codable {
    public let id: UUID
    public let boardID: UUID
    public var title: String
    public var kind: BoardColumnKind
    public var isDoneColumn: Bool
    public var sortOrder: Double
    public var metadata: RecordMetadata

    public init(
        id: UUID = UUID(),
        boardID: UUID,
        title: String,
        kind: BoardColumnKind,
        isDoneColumn: Bool = false,
        sortOrder: Double = 0,
        metadata: RecordMetadata
    ) {
        self.id = id
        self.boardID = boardID
        self.title = title
        self.kind = kind
        self.isDoneColumn = isDoneColumn
        self.sortOrder = sortOrder
        self.metadata = metadata
    }
}

/// Canonical to-do state (`StudyTask` avoids shadowing `Swift.Task`).
/// Completion state lives solely on `StudyTaskDTO`.
public struct StudyTaskDTO: Sendable, Equatable, Identifiable, Codable {
    public let id: UUID
    public var subjectID: UUID?
    public var parentTaskID: UUID?
    public var lectureID: UUID?
    public var linkedCardID: UUID?
    public var linkedBoardID: UUID?
    public var title: String
    public var isCompleted: Bool
    public var completedAt: Date?
    public var dueDate: Date?
    public var plannedMinutes: Int
    public var priority: StudyPriority
    public var sortOrder: Double
    public var metadata: RecordMetadata

    public init(
        id: UUID = UUID(),
        subjectID: UUID? = nil,
        parentTaskID: UUID? = nil,
        lectureID: UUID? = nil,
        linkedCardID: UUID? = nil,
        linkedBoardID: UUID? = nil,
        title: String,
        isCompleted: Bool = false,
        completedAt: Date? = nil,
        dueDate: Date? = nil,
        plannedMinutes: Int = 0,
        priority: StudyPriority = .none,
        sortOrder: Double = 0,
        metadata: RecordMetadata
    ) {
        self.id = id
        self.subjectID = subjectID
        self.parentTaskID = parentTaskID
        self.lectureID = lectureID
        self.linkedCardID = linkedCardID
        self.linkedBoardID = linkedBoardID
        self.title = title
        self.isCompleted = isCompleted
        self.completedAt = completedAt
        self.dueDate = dueDate
        self.plannedMinutes = max(0, plannedMinutes)
        self.priority = priority
        self.sortOrder = sortOrder
        self.metadata = metadata
    }
}

/// Value-type representation of a board card (`StudyItem`) paired with its canonical task and 1-level subtasks.
public struct StudyItemDTO: Sendable, Equatable, Identifiable, Codable {
    public let id: UUID
    public let boardID: UUID
    public var columnID: UUID?
    public var taskID: UUID?
    public var title: String
    public var details: String
    public var kind: StudyItemKind
    public var priority: StudyPriority
    public var tags: [String]
    public var sortOrder: Double
    public var metadata: RecordMetadata
    public var task: StudyTaskDTO?
    public var subtasks: [StudyTaskDTO]

    public var isCompleted: Bool { task?.isCompleted ?? false }
    public var dueDate: Date? { task?.dueDate }
    public var plannedMinutes: Int { task?.plannedMinutes ?? 0 }
    public var subjectID: UUID? { task?.subjectID }

    public init(
        id: UUID = UUID(),
        boardID: UUID,
        columnID: UUID? = nil,
        taskID: UUID? = nil,
        title: String,
        details: String = "",
        kind: StudyItemKind = .general,
        priority: StudyPriority = .none,
        tags: [String] = [],
        sortOrder: Double = 0,
        metadata: RecordMetadata,
        task: StudyTaskDTO? = nil,
        subtasks: [StudyTaskDTO] = []
    ) {
        self.id = id
        self.boardID = boardID
        self.columnID = columnID
        self.taskID = taskID
        self.title = title
        self.details = details
        self.kind = kind
        self.priority = priority
        self.tags = tags
        self.sortOrder = sortOrder
        self.metadata = metadata
        self.task = task
        self.subtasks = subtasks
    }
}

/// Filter options for viewing active vs completed cards.
public enum CompletionFilter: String, Sendable, Equatable, CaseIterable {
    case all
    case active
    case completed

    public var displayName: String {
        switch self {
        case .all: "All"
        case .active: "Open"
        case .completed: "Completed"
        }
    }
}

/// Deterministic filtering and sorting criteria for board cards.
public struct StudyWorkspaceFilter: Sendable, Equatable {
    public var subjectID: UUID?
    public var columnID: UUID?
    public var priority: StudyPriority?
    public var completion: CompletionFilter
    public var searchQuery: String
    public var sortByPriority: Bool

    public init(
        subjectID: UUID? = nil,
        columnID: UUID? = nil,
        priority: StudyPriority? = nil,
        completion: CompletionFilter = .all,
        searchQuery: String = "",
        sortByPriority: Bool = false
    ) {
        self.subjectID = subjectID
        self.columnID = columnID
        self.priority = priority
        self.completion = completion
        self.searchQuery = searchQuery
        self.sortByPriority = sortByPriority
    }

    public var isFilteringActive: Bool {
        subjectID != nil
            || columnID != nil
            || priority != nil
            || completion != .all
            || !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || sortByPriority
    }
}

/// Explicit input payload for creating a `Subject`.
public struct CreateSubjectInput: Sendable, Equatable {
    public var name: String
    public var details: String
    public var colorToken: String
    public var symbolName: String
    public var priority: StudyPriority
    public var targetCompletionDate: Date?
    public var targetStudyHours: Double?

    public init(
        name: String,
        details: String = "",
        colorToken: String = "blue",
        symbolName: String = "book",
        priority: StudyPriority = .medium,
        targetCompletionDate: Date? = nil,
        targetStudyHours: Double? = nil
    ) {
        self.name = name
        self.details = details
        self.colorToken = colorToken
        self.symbolName = symbolName
        self.priority = priority
        self.targetCompletionDate = targetCompletionDate
        self.targetStudyHours = targetStudyHours
    }
}

/// Explicit input payload for creating a board card and its canonical `StudyTask`.
public struct CreateCardInput: Sendable, Equatable {
    public var boardID: UUID
    public var columnID: UUID?
    public var subjectID: UUID?
    public var title: String
    public var details: String
    public var kind: StudyItemKind
    public var priority: StudyPriority
    public var dueDate: Date?
    public var plannedMinutes: Int
    public var tags: [String]

    public init(
        boardID: UUID,
        columnID: UUID? = nil,
        subjectID: UUID? = nil,
        title: String,
        details: String = "",
        kind: StudyItemKind = .general,
        priority: StudyPriority = .none,
        dueDate: Date? = nil,
        plannedMinutes: Int = 0,
        tags: [String] = []
    ) {
        self.boardID = boardID
        self.columnID = columnID
        self.subjectID = subjectID
        self.title = title
        self.details = details
        self.kind = kind
        self.priority = priority
        self.dueDate = dueDate
        self.plannedMinutes = max(0, plannedMinutes)
        self.tags = tags
    }
}

/// Explicit input payload for updating a board card and its canonical `StudyTask`.
public struct UpdateCardInput: Sendable, Equatable {
    public var itemID: UUID
    public var title: String
    public var details: String
    public var subjectID: UUID?
    public var columnID: UUID?
    public var kind: StudyItemKind
    public var priority: StudyPriority
    public var dueDate: Date?
    public var plannedMinutes: Int
    public var tags: [String]

    public init(
        itemID: UUID,
        title: String,
        details: String = "",
        subjectID: UUID? = nil,
        columnID: UUID? = nil,
        kind: StudyItemKind = .general,
        priority: StudyPriority = .none,
        dueDate: Date? = nil,
        plannedMinutes: Int = 0,
        tags: [String] = []
    ) {
        self.itemID = itemID
        self.title = title
        self.details = details
        self.subjectID = subjectID
        self.columnID = columnID
        self.kind = kind
        self.priority = priority
        self.dueDate = dueDate
        self.plannedMinutes = max(0, plannedMinutes)
        self.tags = tags
    }
}

/// Explicit study-workspace errors surfaced across repositories and view models.
public enum StudyWorkspaceError: Error, Sendable, Equatable, LocalizedError {
    case emptyTitle(entity: String)
    case notFound(entity: String, id: UUID)
    case subtaskDepthExceeded
    case invalidOperation(String)
    case persistenceFailed(String)

    public var errorDescription: String? {
        switch self {
        case let .emptyTitle(entity):
            return "\(entity) title cannot be empty."
        case let .notFound(entity, id):
            return "\(entity) (\(id.uuidString)) could not be found."
        case .subtaskDepthExceeded:
            return "Subtasks cannot be nested more than one level deep."
        case let .invalidOperation(message):
            return message
        case let .persistenceFailed(message):
            return "Failed to save study workspace data: \(message)"
        }
    }
}
