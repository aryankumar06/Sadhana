import Foundation

/// Coding problem host platform derived from URL or selected explicitly.
public enum DSAPlatform: String, Sendable, Equatable, Codable, CaseIterable {
    case leetcode
    case gfg
    case tuf
    case codeforces
    case hackerrank
    case atcoder
    case interviewbit
    case spoj
    case other

    public var displayName: String {
        switch self {
        case .leetcode: "LeetCode"
        case .gfg: "GeeksforGeeks"
        case .tuf: "takeUforward"
        case .codeforces: "Codeforces"
        case .hackerrank: "HackerRank"
        case .atcoder: "AtCoder"
        case .interviewbit: "InterviewBit"
        case .spoj: "SPOJ"
        case .other: "Other"
        }
    }

    public static func fromRaw(_ rawValue: String) -> Self {
        Self(rawValue: rawValue) ?? .other
    }

    public static func detect(fromURLString rawURL: String) -> Self {
        guard let url = URL(string: rawURL.trimmingCharacters(in: .whitespacesAndNewlines)),
              let host = url.host?.lowercased() else {
            return .other
        }
        if host.contains("leetcode.com") { return .leetcode }
        if host.contains("geeksforgeeks.org") { return .gfg }
        if host.contains("takeuforward.org") { return .tuf }
        if host.contains("codeforces.com") { return .codeforces }
        if host.contains("hackerrank.com") { return .hackerrank }
        if host.contains("atcoder.jp") { return .atcoder }
        if host.contains("interviewbit.com") { return .interviewbit }
        if host.contains("spoj.com") { return .spoj }
        return .other
    }
}

/// Problem difficulty classification.
public enum DSADifficulty: String, Sendable, Equatable, Codable, CaseIterable, Comparable {
    case unrated
    case easy
    case medium
    case hard

    private var sortRank: Int {
        switch self {
        case .unrated: 0
        case .easy: 1
        case .medium: 2
        case .hard: 3
        }
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.sortRank < rhs.sortRank
    }

    public var displayName: String {
        switch self {
        case .unrated: "Unrated"
        case .easy: "Easy"
        case .medium: "Medium"
        case .hard: "Hard"
        }
    }

    public static func fromRaw(_ rawValue: String) -> Self {
        let normalized = rawValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch normalized {
        case "basic", "easy", "e": return .easy
        case "medium", "med", "m": return .medium
        case "hard", "h": return .hard
        case "unrated", "": return .unrated
        default: return Self(rawValue: rawValue) ?? .unrated
        }
    }
}

/// Five-state DSA problem mastery workflow. Never auto-marks `.mastered` from a single solve.
public enum DSAProblemStatus: String, Sendable, Equatable, Codable, CaseIterable {
    case notStarted
    case inProgress
    case solved
    case needsRevision
    case mastered

    public var displayName: String {
        switch self {
        case .notStarted: "Not Started"
        case .inProgress: "In Progress"
        case .solved: "Solved"
        case .needsRevision: "Needs Revision"
        case .mastered: "Mastered"
        }
    }

    public var isSolvedOrMastered: Bool {
        self == .solved || self == .mastered
    }

    public static func fromRaw(_ rawValue: String) -> Self {
        let normalized = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "_", with: "")
        switch normalized {
        case "notstarted", "todo", "unsolved": return .notStarted
        case "inprogress", "attempted", "attempting": return .inProgress
        case "solved", "done", "completed": return .solved
        case "needsrevision", "revision", "revisit": return .needsRevision
        case "mastered": return .mastered
        default: return Self(rawValue: rawValue) ?? .notStarted
        }
    }
}

/// Result of completing a scheduled problem revision.
public enum RevisionOutcome: String, Sendable, Equatable, Codable, CaseIterable {
    case pending
    case easy
    case hard
    case forgot

    public var displayName: String {
        switch self {
        case .pending: "Pending"
        case .easy: "Easy"
        case .hard: "Hard"
        case .forgot: "Forgot"
        }
    }

    public static func fromRaw(_ rawValue: String) -> Self {
        Self(rawValue: rawValue) ?? .pending
    }
}

/// Value-type representation of a DSA practice sheet.
public struct DSASheetDTO: Sendable, Equatable, Identifiable, Codable {
    public static let presetTemplates: [(name: String, sourceLabel: String, details: String)] = [
        ("Striver A2Z", "takeUforward", "Comprehensive DSA curriculum across basics to dynamic programming."),
        ("Blind 75", "Blind", "Curated 75 core interview problems."),
        ("NeetCode 150", "NeetCode", "Structured 150-problem roadmap across 18 patterns."),
    ]

    public let id: UUID
    public var subjectID: UUID?
    public var name: String
    public var details: String
    public var sourceLabel: String
    public var targetCompletionDate: Date?
    public var importedAt: Date?
    public var isArchived: Bool
    public var sortOrder: Double
    public var metadata: RecordMetadata

    public init(
        id: UUID = UUID(),
        subjectID: UUID? = nil,
        name: String,
        details: String = "",
        sourceLabel: String = "",
        targetCompletionDate: Date? = nil,
        importedAt: Date? = nil,
        isArchived: Bool = false,
        sortOrder: Double = 0,
        metadata: RecordMetadata
    ) {
        self.id = id
        self.subjectID = subjectID
        self.name = name
        self.details = details
        self.sourceLabel = sourceLabel
        self.targetCompletionDate = targetCompletionDate
        self.importedAt = importedAt
        self.isArchived = isArchived
        self.sortOrder = sortOrder
        self.metadata = metadata
    }
}

/// Aggregated summary of a DSA sheet derived solely from persisted problems and revisions.
public struct DSASheetSummary: Sendable, Equatable, Identifiable {
    public var id: UUID { sheet.id }
    public let sheet: DSASheetDTO
    public let totalProblems: Int
    public let solvedProblems: Int
    public let masteredProblems: Int
    public let needsRevisionProblems: Int
    public let dueRevisionsCount: Int
    public let topicCount: Int
    public let totalPracticeSeconds: Int

    public var completedCount: Int { solvedProblems + masteredProblems }

    public var completionFraction: Double {
        guard totalProblems > 0 else { return 0 }
        return Double(completedCount) / Double(totalProblems)
    }

    public init(
        sheet: DSASheetDTO,
        totalProblems: Int,
        solvedProblems: Int,
        masteredProblems: Int,
        needsRevisionProblems: Int,
        dueRevisionsCount: Int,
        topicCount: Int,
        totalPracticeSeconds: Int
    ) {
        self.sheet = sheet
        self.totalProblems = max(0, totalProblems)
        self.solvedProblems = max(0, solvedProblems)
        self.masteredProblems = max(0, masteredProblems)
        self.needsRevisionProblems = max(0, needsRevisionProblems)
        self.dueRevisionsCount = max(0, dueRevisionsCount)
        self.topicCount = max(0, topicCount)
        self.totalPracticeSeconds = max(0, totalPracticeSeconds)
    }
}

/// Value-type representation of a DSA topic inside a sheet.
public struct DSATopicDTO: Sendable, Equatable, Identifiable, Codable {
    public static let standardTopicNames: [String] = [
        "Arrays",
        "Strings",
        "Hashing",
        "Two Pointers",
        "Sliding Window",
        "Linked Lists",
        "Stacks and Queues",
        "Binary Search",
        "Trees",
        "Binary Search Trees",
        "Graphs",
        "Dynamic Programming",
        "Greedy",
        "Backtracking",
        "Heaps",
        "Tries",
    ]

    public let id: UUID
    public let sheetID: UUID
    public var name: String
    public var sortOrder: Double
    public var metadata: RecordMetadata

    public init(
        id: UUID = UUID(),
        sheetID: UUID,
        name: String,
        sortOrder: Double = 0,
        metadata: RecordMetadata
    ) {
        self.id = id
        self.sheetID = sheetID
        self.name = name
        self.sortOrder = sortOrder
        self.metadata = metadata
    }
}

/// Value-type representation of a scheduled or completed revision entry for a DSA problem.
public struct RevisionRecordDTO: Sendable, Equatable, Identifiable, Codable {
    public let id: UUID
    public let problemID: UUID
    public var sequenceNumber: Int
    public var scheduledFor: Date
    public var completedAt: Date?
    public var outcome: RevisionOutcome
    public var intervalDays: Int
    public var sortOrder: Double
    public var metadata: RecordMetadata

    public var isPending: Bool {
        completedAt == nil && outcome == .pending
    }

    public init(
        id: UUID = UUID(),
        problemID: UUID,
        sequenceNumber: Int = 1,
        scheduledFor: Date,
        completedAt: Date? = nil,
        outcome: RevisionOutcome = .pending,
        intervalDays: Int = 1,
        sortOrder: Double = 0,
        metadata: RecordMetadata
    ) {
        self.id = id
        self.problemID = problemID
        self.sequenceNumber = max(1, sequenceNumber)
        self.scheduledFor = scheduledFor
        self.completedAt = completedAt
        self.outcome = outcome
        self.intervalDays = max(1, intervalDays)
        self.sortOrder = sortOrder
        self.metadata = metadata
    }
}

/// Value-type representation of a DSA problem belonging to a `DSASheet`.
public struct DSAProblemDTO: Sendable, Equatable, Identifiable, Codable {
    public let id: UUID
    public let sheetID: UUID
    public var topicID: UUID?
    public var topicName: String
    public var title: String
    public var urlString: String
    public var platform: DSAPlatform
    public var difficulty: DSADifficulty
    public var status: DSAProblemStatus
    public var notesText: String
    public var solutionApproach: String
    public var timeSpentSeconds: Int
    public var attemptCount: Int
    public var lastAttemptedAt: Date?
    public var solvedAt: Date?
    public var nextRevisionDate: Date?
    public var tags: [String]
    public var importKey: String
    public var sortOrder: Double
    public var revisions: [RevisionRecordDTO]
    public var metadata: RecordMetadata

    /// Validated `https` URL only; never returns non-https schemes.
    public var validURL: URL? {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let url = URL(string: trimmed),
              url.scheme?.lowercased() == "https",
              let host = url.host,
              !host.isEmpty else {
            return nil
        }
        return url
    }

    public func isRevisionDue(asOf date: Date) -> Bool {
        if let pending = revisions.first(where: \.isPending) {
            return pending.scheduledFor <= date
        }
        if let nextRevisionDate {
            return nextRevisionDate <= date
        }
        return false
    }

    public init(
        id: UUID = UUID(),
        sheetID: UUID,
        topicID: UUID? = nil,
        topicName: String = "",
        title: String,
        urlString: String = "",
        platform: DSAPlatform = .other,
        difficulty: DSADifficulty = .unrated,
        status: DSAProblemStatus = .notStarted,
        notesText: String = "",
        solutionApproach: String = "",
        timeSpentSeconds: Int = 0,
        attemptCount: Int = 0,
        lastAttemptedAt: Date? = nil,
        solvedAt: Date? = nil,
        nextRevisionDate: Date? = nil,
        tags: [String] = [],
        importKey: String = "",
        sortOrder: Double = 0,
        revisions: [RevisionRecordDTO] = [],
        metadata: RecordMetadata
    ) {
        self.id = id
        self.sheetID = sheetID
        self.topicID = topicID
        self.topicName = topicName
        self.title = title
        self.urlString = urlString
        self.platform = platform
        self.difficulty = difficulty
        self.status = status
        self.notesText = notesText
        self.solutionApproach = solutionApproach
        self.timeSpentSeconds = max(0, timeSpentSeconds)
        self.attemptCount = max(0, attemptCount)
        self.lastAttemptedAt = lastAttemptedAt
        self.solvedAt = solvedAt
        self.nextRevisionDate = nextRevisionDate
        self.tags = tags
        self.importKey = importKey
        self.sortOrder = sortOrder
        self.revisions = revisions
        self.metadata = metadata
    }
}

// MARK: - Filtering & Analytics

public struct DSAProblemFilter: Sendable, Equatable {
    public var topicID: UUID?
    public var difficulty: DSADifficulty?
    public var status: DSAProblemStatus?
    public var onlyDueRevisions: Bool
    public var searchQuery: String

    public init(
        topicID: UUID? = nil,
        difficulty: DSADifficulty? = nil,
        status: DSAProblemStatus? = nil,
        onlyDueRevisions: Bool = false,
        searchQuery: String = ""
    ) {
        self.topicID = topicID
        self.difficulty = difficulty
        self.status = status
        self.onlyDueRevisions = onlyDueRevisions
        self.searchQuery = searchQuery
    }

    public var isFilteringActive: Bool {
        topicID != nil
            || difficulty != nil
            || status != nil
            || onlyDueRevisions
            || !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

public struct DSATopicProgress: Sendable, Equatable, Identifiable {
    public var id: String { topicID?.uuidString ?? "unassigned" }
    public let topicID: UUID?
    public let topicName: String
    public let totalProblems: Int
    public let completedProblems: Int

    public var completionFraction: Double {
        guard totalProblems > 0 else { return 0 }
        return Double(completedProblems) / Double(totalProblems)
    }

    public init(topicID: UUID?, topicName: String, totalProblems: Int, completedProblems: Int) {
        self.topicID = topicID
        self.topicName = topicName
        self.totalProblems = max(0, totalProblems)
        self.completedProblems = min(max(0, completedProblems), max(0, totalProblems))
    }
}

public struct DSADifficultyBreakdown: Sendable, Equatable {
    public let easyTotal: Int
    public let easyCompleted: Int
    public let mediumTotal: Int
    public let mediumCompleted: Int
    public let hardTotal: Int
    public let hardCompleted: Int
    public let unratedTotal: Int
    public let unratedCompleted: Int

    public init(
        easyTotal: Int = 0,
        easyCompleted: Int = 0,
        mediumTotal: Int = 0,
        mediumCompleted: Int = 0,
        hardTotal: Int = 0,
        hardCompleted: Int = 0,
        unratedTotal: Int = 0,
        unratedCompleted: Int = 0
    ) {
        self.easyTotal = easyTotal
        self.easyCompleted = easyCompleted
        self.mediumTotal = mediumTotal
        self.mediumCompleted = mediumCompleted
        self.hardTotal = hardTotal
        self.hardCompleted = hardCompleted
        self.unratedTotal = unratedTotal
        self.unratedCompleted = unratedCompleted
    }
}

public struct DSADailyPracticePoint: Sendable, Equatable, Identifiable {
    public var id: Date { dayStart }
    public let dayStart: Date
    public let activeProblemCount: Int

    public init(dayStart: Date, activeProblemCount: Int) {
        self.dayStart = dayStart
        self.activeProblemCount = max(0, activeProblemCount)
    }
}

public struct DSAAnalyticsSnapshot: Sendable, Equatable {
    public let totalProblems: Int
    public let solvedProblems: Int
    public let masteredProblems: Int
    public let inProgressProblems: Int
    public let needsRevisionProblems: Int
    public let notStartedProblems: Int
    public let dueRevisionsCount: Int
    public let totalPracticeSeconds: Int
    public let topicProgress: [DSATopicProgress]
    public let difficultyBreakdown: DSADifficultyBreakdown
    public let weeklyActivity: [DSADailyPracticePoint]

    public var completedProblems: Int { solvedProblems + masteredProblems }

    public var activePracticeDaysThisWeek: Int {
        weeklyActivity.filter { $0.activeProblemCount > 0 }.count
    }

    public init(
        totalProblems: Int = 0,
        solvedProblems: Int = 0,
        masteredProblems: Int = 0,
        inProgressProblems: Int = 0,
        needsRevisionProblems: Int = 0,
        notStartedProblems: Int = 0,
        dueRevisionsCount: Int = 0,
        totalPracticeSeconds: Int = 0,
        topicProgress: [DSATopicProgress] = [],
        difficultyBreakdown: DSADifficultyBreakdown = DSADifficultyBreakdown(),
        weeklyActivity: [DSADailyPracticePoint] = []
    ) {
        self.totalProblems = totalProblems
        self.solvedProblems = solvedProblems
        self.masteredProblems = masteredProblems
        self.inProgressProblems = inProgressProblems
        self.needsRevisionProblems = needsRevisionProblems
        self.notStartedProblems = notStartedProblems
        self.dueRevisionsCount = dueRevisionsCount
        self.totalPracticeSeconds = totalPracticeSeconds
        self.topicProgress = topicProgress
        self.difficultyBreakdown = difficultyBreakdown
        self.weeklyActivity = weeklyActivity
    }
}

// MARK: - CSV Import Types

public enum DSACSVImportError: Error, Sendable, Equatable, LocalizedError {
    case emptyInput
    case fileTooLarge(maxBytes: Int)
    case tooManyRows(maxRows: Int)
    case missingTitleColumn

    public var errorDescription: String? {
        switch self {
        case .emptyInput:
            return "The CSV input is empty."
        case let .fileTooLarge(maxBytes):
            return "CSV exceeds the maximum size limit of \(maxBytes / (1024 * 1024)) MB."
        case let .tooManyRows(maxRows):
            return "CSV exceeds the maximum row limit of \(maxRows) problems."
        case .missingTitleColumn:
            return "CSV header must include a 'title' (or 'problem' / 'name') column."
        }
    }
}

public struct DSACSVRowWarning: Sendable, Equatable, Identifiable {
    public var id: String { "\(lineNumber):\(message)" }
    public let lineNumber: Int
    public let message: String

    public init(lineNumber: Int, message: String) {
        self.lineNumber = lineNumber
        self.message = message
    }
}

public struct ParsedDSAProblemRow: Sendable, Equatable {
    public let lineNumber: Int
    public let importKey: String
    public let deterministicID: UUID
    public let title: String
    public let topicName: String
    public let difficulty: DSADifficulty
    public let urlString: String
    public let platform: DSAPlatform
    public let status: DSAProblemStatus
    public let tags: [String]
    public let notesText: String
    public let solutionApproach: String

    public init(
        lineNumber: Int,
        importKey: String,
        deterministicID: UUID,
        title: String,
        topicName: String,
        difficulty: DSADifficulty,
        urlString: String,
        platform: DSAPlatform,
        status: DSAProblemStatus,
        tags: [String],
        notesText: String,
        solutionApproach: String
    ) {
        self.lineNumber = lineNumber
        self.importKey = importKey
        self.deterministicID = deterministicID
        self.title = title
        self.topicName = topicName
        self.difficulty = difficulty
        self.urlString = urlString
        self.platform = platform
        self.status = status
        self.tags = tags
        self.notesText = notesText
        self.solutionApproach = solutionApproach
    }
}

public struct DSACSVParseResult: Sendable, Equatable {
    public let rows: [ParsedDSAProblemRow]
    public let warnings: [DSACSVRowWarning]
    public let ignoredColumnCount: Int

    public init(rows: [ParsedDSAProblemRow], warnings: [DSACSVRowWarning], ignoredColumnCount: Int) {
        self.rows = rows
        self.warnings = warnings
        self.ignoredColumnCount = ignoredColumnCount
    }
}

public struct DSACSVImportReport: Sendable, Equatable {
    public let insertedCount: Int
    public let updatedCount: Int
    public let skippedCount: Int
    public let createdTopicCount: Int
    public let warnings: [DSACSVRowWarning]
    public let ignoredColumnCount: Int

    public init(
        insertedCount: Int,
        updatedCount: Int,
        skippedCount: Int,
        createdTopicCount: Int,
        warnings: [DSACSVRowWarning],
        ignoredColumnCount: Int
    ) {
        self.insertedCount = insertedCount
        self.updatedCount = updatedCount
        self.skippedCount = skippedCount
        self.createdTopicCount = createdTopicCount
        self.warnings = warnings
        self.ignoredColumnCount = ignoredColumnCount
    }
}

// MARK: - Repository Inputs

public struct CreateDSASheetInput: Sendable, Equatable {
    public var subjectID: UUID?
    public var name: String
    public var details: String
    public var sourceLabel: String
    public var targetCompletionDate: Date?

    public init(
        subjectID: UUID? = nil,
        name: String,
        details: String = "",
        sourceLabel: String = "",
        targetCompletionDate: Date? = nil
    ) {
        self.subjectID = subjectID
        self.name = name
        self.details = details
        self.sourceLabel = sourceLabel
        self.targetCompletionDate = targetCompletionDate
    }
}

public struct UpdateDSASheetInput: Sendable, Equatable {
    public var id: UUID
    public var subjectID: UUID?
    public var name: String
    public var details: String
    public var sourceLabel: String
    public var targetCompletionDate: Date?
    public var isArchived: Bool

    public init(
        id: UUID,
        subjectID: UUID? = nil,
        name: String,
        details: String = "",
        sourceLabel: String = "",
        targetCompletionDate: Date? = nil,
        isArchived: Bool = false
    ) {
        self.id = id
        self.subjectID = subjectID
        self.name = name
        self.details = details
        self.sourceLabel = sourceLabel
        self.targetCompletionDate = targetCompletionDate
        self.isArchived = isArchived
    }
}

public struct CreateDSAProblemInput: Sendable, Equatable {
    public var sheetID: UUID
    public var topicID: UUID?
    public var title: String
    public var urlString: String
    public var platform: DSAPlatform?
    public var difficulty: DSADifficulty
    public var status: DSAProblemStatus
    public var notesText: String
    public var solutionApproach: String
    public var tags: [String]

    public init(
        sheetID: UUID,
        topicID: UUID? = nil,
        title: String,
        urlString: String = "",
        platform: DSAPlatform? = nil,
        difficulty: DSADifficulty = .medium,
        status: DSAProblemStatus = .notStarted,
        notesText: String = "",
        solutionApproach: String = "",
        tags: [String] = []
    ) {
        self.sheetID = sheetID
        self.topicID = topicID
        self.title = title
        self.urlString = urlString
        self.platform = platform
        self.difficulty = difficulty
        self.status = status
        self.notesText = notesText
        self.solutionApproach = solutionApproach
        self.tags = tags
    }
}

public struct UpdateDSAProblemInput: Sendable, Equatable {
    public var id: UUID
    public var topicID: UUID?
    public var title: String
    public var urlString: String
    public var platform: DSAPlatform
    public var difficulty: DSADifficulty
    public var status: DSAProblemStatus
    public var notesText: String
    public var solutionApproach: String
    public var tags: [String]

    public init(
        id: UUID,
        topicID: UUID? = nil,
        title: String,
        urlString: String = "",
        platform: DSAPlatform = .other,
        difficulty: DSADifficulty = .unrated,
        status: DSAProblemStatus = .notStarted,
        notesText: String = "",
        solutionApproach: String = "",
        tags: [String] = []
    ) {
        self.id = id
        self.topicID = topicID
        self.title = title
        self.urlString = urlString
        self.platform = platform
        self.difficulty = difficulty
        self.status = status
        self.notesText = notesText
        self.solutionApproach = solutionApproach
        self.tags = tags
    }
}
