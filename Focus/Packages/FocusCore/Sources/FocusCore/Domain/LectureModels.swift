import Foundation

/// Outcome of YouTube oEmbed metadata fetching for a lecture.
public enum LectureMetadataStatus: String, Sendable, Equatable, Codable, CaseIterable {
    case pending
    case fetched
    case manual
    case failed

    public var displayName: String {
        switch self {
        case .pending: "Pending"
        case .fetched: "YouTube Metadata"
        case .manual: "Manual Entry"
        case .failed: "Unavailable (Manual Fallback)"
        }
    }

    public static func fromRaw(_ rawValue: String) -> Self {
        Self(rawValue: rawValue) ?? .pending
    }
}

/// A manually recorded watched interval `[startSeconds, endSeconds)` within a lecture.
public struct WatchedRange: Sendable, Equatable, Codable, Identifiable {
    public var id: String { "\(startSeconds)-\(endSeconds)" }
    public let startSeconds: Int
    public let endSeconds: Int

    public var durationSeconds: Int { max(0, endSeconds - startSeconds) }

    public init?(startSeconds: Int, endSeconds: Int) {
        let clampedStart = max(0, startSeconds)
        guard endSeconds > clampedStart else { return nil }
        self.startSeconds = clampedStart
        self.endSeconds = endSeconds
    }
}

/// Manual lecture watch progress (`DATA_MODEL.md` §4.7). Never counted as focused study time.
public struct LectureProgressDTO: Sendable, Equatable, Codable, Identifiable {
    public let id: UUID
    public let lectureID: UUID
    public var lastPositionSeconds: Int
    public var watchedRanges: [WatchedRange]
    public var watchedSeconds: Int
    public var isMarkedComplete: Bool
    public var lastWatchedAt: Date?
    public var metadata: RecordMetadata

    public init(
        id: UUID = UUID(),
        lectureID: UUID,
        lastPositionSeconds: Int = 0,
        watchedRanges: [WatchedRange] = [],
        watchedSeconds: Int = 0,
        isMarkedComplete: Bool = false,
        lastWatchedAt: Date? = nil,
        metadata: RecordMetadata
    ) {
        self.id = id
        self.lectureID = lectureID
        self.lastPositionSeconds = max(0, lastPositionSeconds)
        self.watchedRanges = watchedRanges
        self.watchedSeconds = max(0, watchedSeconds)
        self.isMarkedComplete = isMarkedComplete
        self.lastWatchedAt = lastWatchedAt
        self.metadata = metadata
    }
}

/// Value-type representation of a tracked YouTube lecture.
public struct LectureDTO: Sendable, Equatable, Identifiable, Codable {
    public let id: UUID
    public var subjectID: UUID?
    public var canonicalURL: String
    public var originalURL: String
    public var videoID: String
    public var title: String
    public var channelName: String
    public var channelURL: String
    public var thumbnailURL: String
    public var durationSeconds: Int?
    public var priority: StudyPriority
    public var metadataStatus: LectureMetadataStatus
    public var metadataFetchedAt: Date?
    public var sortOrder: Double
    public var seriesTitle: String
    public var progress: LectureProgressDTO?
    public var metadata: RecordMetadata

    public var watchedSeconds: Int {
        progress?.watchedSeconds ?? 0
    }

    public var lastPositionSeconds: Int {
        progress?.lastPositionSeconds ?? 0
    }

    public var isMarkedComplete: Bool {
        progress?.isMarkedComplete ?? false
    }

    public var remainingSeconds: Int? {
        LectureProgressCalculator.remainingSeconds(
            watchedSeconds: watchedSeconds,
            durationSeconds: durationSeconds
        )
    }

    /// Returns `nil` when total duration is unknown (`durationSeconds == nil`), so percentage is never fabricated.
    public var completionFraction: Double? {
        LectureProgressCalculator.completionFraction(
            watchedSeconds: watchedSeconds,
            durationSeconds: durationSeconds,
            isMarkedComplete: isMarkedComplete
        )
    }

    /// URL to open/resume the lecture at `lastPositionSeconds`.
    public var resumeURL: URL? {
        YouTubeURLParser.resumeURL(
            videoID: videoID,
            originalURL: originalURL.isEmpty ? canonicalURL : originalURL,
            positionSeconds: lastPositionSeconds
        )
    }

    /// Base URL without timestamp offset.
    public var openURL: URL? {
        YouTubeURLParser.resumeURL(
            videoID: videoID,
            originalURL: originalURL.isEmpty ? canonicalURL : originalURL,
            positionSeconds: 0
        )
    }

    public init(
        id: UUID = UUID(),
        subjectID: UUID? = nil,
        canonicalURL: String = "",
        originalURL: String = "",
        videoID: String = "",
        title: String,
        channelName: String = "",
        channelURL: String = "",
        thumbnailURL: String = "",
        durationSeconds: Int? = nil,
        priority: StudyPriority = .medium,
        metadataStatus: LectureMetadataStatus = .manual,
        metadataFetchedAt: Date? = nil,
        sortOrder: Double = 0,
        seriesTitle: String = "",
        progress: LectureProgressDTO? = nil,
        metadata: RecordMetadata
    ) {
        self.id = id
        self.subjectID = subjectID
        self.canonicalURL = canonicalURL
        self.originalURL = originalURL
        self.videoID = videoID
        self.title = title
        self.channelName = channelName
        self.channelURL = channelURL
        self.thumbnailURL = thumbnailURL
        self.durationSeconds = durationSeconds.flatMap { $0 > 0 ? $0 : nil }
        self.priority = priority
        self.metadataStatus = metadataStatus
        self.metadataFetchedAt = metadataFetchedAt
        self.sortOrder = sortOrder
        self.seriesTitle = seriesTitle
        self.progress = progress
        self.metadata = metadata
    }
}

/// Block kinds supported inside structured lecture notes.
public enum NoteBlockKind: String, Sendable, Equatable, Codable, CaseIterable {
    case paragraph
    case heading
    case bullet
    case checklist
    case code

    public var displayName: String {
        switch self {
        case .paragraph: "Text"
        case .heading: "Heading"
        case .bullet: "Bullet"
        case .checklist: "Checklist"
        case .code: "Code"
        }
    }

    public static func fromRaw(_ rawValue: String) -> Self {
        Self(rawValue: rawValue) ?? .paragraph
    }
}

/// Ordered editable block inside a `Note`. Supports autosave and optional timestamp jump link.
public struct NoteBlockDTO: Sendable, Equatable, Identifiable, Codable {
    public let id: UUID
    public let noteID: UUID
    public var kind: NoteBlockKind
    public var text: String
    public var isChecked: Bool
    public var indentLevel: Int
    public var lectureTimestampSeconds: Int?
    public var sortOrder: Double
    public var metadata: RecordMetadata

    public init(
        id: UUID = UUID(),
        noteID: UUID,
        kind: NoteBlockKind = .paragraph,
        text: String = "",
        isChecked: Bool = false,
        indentLevel: Int = 0,
        lectureTimestampSeconds: Int? = nil,
        sortOrder: Double = 0,
        metadata: RecordMetadata
    ) {
        self.id = id
        self.noteID = noteID
        self.kind = kind
        self.text = text
        self.isChecked = isChecked
        self.indentLevel = max(0, indentLevel)
        self.lectureTimestampSeconds = lectureTimestampSeconds.map { max(0, $0) }
        self.sortOrder = sortOrder
        self.metadata = metadata
    }
}

/// Structured note document optionally linked to a `Subject` and/or `Lecture`.
public struct NoteDTO: Sendable, Equatable, Identifiable, Codable {
    public let id: UUID
    public var subjectID: UUID?
    public var lectureID: UUID?
    public var title: String
    public var isPinned: Bool
    public var previewText: String
    public var sortOrder: Double
    public var blocks: [NoteBlockDTO]
    public var metadata: RecordMetadata

    public init(
        id: UUID = UUID(),
        subjectID: UUID? = nil,
        lectureID: UUID? = nil,
        title: String,
        isPinned: Bool = false,
        previewText: String = "",
        sortOrder: Double = 0,
        blocks: [NoteBlockDTO] = [],
        metadata: RecordMetadata
    ) {
        self.id = id
        self.subjectID = subjectID
        self.lectureID = lectureID
        self.title = title
        self.isPinned = isPinned
        self.previewText = previewText
        self.sortOrder = sortOrder
        self.blocks = blocks
        self.metadata = metadata
    }
}

/// Public metadata returned by `https://www.youtube.com/oembed`.
public struct YouTubeOEmbedMetadata: Sendable, Equatable, Codable {
    public let videoID: String
    public let canonicalURL: String
    public let title: String
    public let channelName: String
    public let channelURL: String
    public let thumbnailURL: String

    public init(
        videoID: String,
        canonicalURL: String,
        title: String,
        channelName: String,
        channelURL: String,
        thumbnailURL: String
    ) {
        self.videoID = videoID
        self.canonicalURL = canonicalURL
        self.title = title
        self.channelName = channelName
        self.channelURL = channelURL
        self.thumbnailURL = thumbnailURL
    }
}

/// Explicit YouTube URL parsing and oEmbed fetch failures.
public enum YouTubeMetadataError: Error, Sendable, Equatable, LocalizedError {
    case invalidURL
    case unsupportedHost
    case unavailableVideo(statusCode: Int)
    case rateLimited
    case networkError(String)
    case decodingFailed

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Enter a valid YouTube video URL (watch, youtu.be, shorts, or live link)."
        case .unsupportedHost:
            return "Only YouTube URLs are supported for automatic lecture metadata."
        case let .unavailableVideo(statusCode):
            return "YouTube metadata is unavailable (HTTP \(statusCode)). The video may be private, deleted, or embedding-restricted. You can still enter the title manually."
        case .rateLimited:
            return "YouTube temporarily rate-limited metadata lookup. You can enter the title manually and save the lecture."
        case let .networkError(message):
            return "Could not reach YouTube (\(message)). You can enter the title manually and save offline."
        case .decodingFailed:
            return "YouTube returned unexpected metadata. Enter the title manually to continue."
        }
    }
}

// MARK: - Repository Inputs

public struct CreateLectureInput: Sendable, Equatable {
    public var subjectID: UUID?
    public var originalURL: String
    public var canonicalURL: String
    public var videoID: String
    public var title: String
    public var channelName: String
    public var channelURL: String
    public var thumbnailURL: String
    public var durationSeconds: Int?
    public var priority: StudyPriority
    public var metadataStatus: LectureMetadataStatus
    public var metadataFetchedAt: Date?
    public var seriesTitle: String
    public var initialPositionSeconds: Int

    public init(
        subjectID: UUID? = nil,
        originalURL: String,
        canonicalURL: String = "",
        videoID: String = "",
        title: String,
        channelName: String = "",
        channelURL: String = "",
        thumbnailURL: String = "",
        durationSeconds: Int? = nil,
        priority: StudyPriority = .medium,
        metadataStatus: LectureMetadataStatus = .manual,
        metadataFetchedAt: Date? = nil,
        seriesTitle: String = "",
        initialPositionSeconds: Int = 0
    ) {
        self.subjectID = subjectID
        self.originalURL = originalURL
        self.canonicalURL = canonicalURL
        self.videoID = videoID
        self.title = title
        self.channelName = channelName
        self.channelURL = channelURL
        self.thumbnailURL = thumbnailURL
        self.durationSeconds = durationSeconds.flatMap { $0 > 0 ? $0 : nil }
        self.priority = priority
        self.metadataStatus = metadataStatus
        self.metadataFetchedAt = metadataFetchedAt
        self.seriesTitle = seriesTitle
        self.initialPositionSeconds = max(0, initialPositionSeconds)
    }
}

public struct UpdateLectureInput: Sendable, Equatable {
    public var id: UUID
    public var subjectID: UUID?
    public var title: String
    public var channelName: String
    public var durationSeconds: Int?
    public var priority: StudyPriority
    public var seriesTitle: String

    public init(
        id: UUID,
        subjectID: UUID? = nil,
        title: String,
        channelName: String = "",
        durationSeconds: Int? = nil,
        priority: StudyPriority = .medium,
        seriesTitle: String = ""
    ) {
        self.id = id
        self.subjectID = subjectID
        self.title = title
        self.channelName = channelName
        self.durationSeconds = durationSeconds.flatMap { $0 > 0 ? $0 : nil }
        self.priority = priority
        self.seriesTitle = seriesTitle
    }
}

public struct UpdateLectureProgressInput: Sendable, Equatable {
    public var lectureID: UUID
    public var lastPositionSeconds: Int?
    public var isMarkedComplete: Bool?

    public init(
        lectureID: UUID,
        lastPositionSeconds: Int? = nil,
        isMarkedComplete: Bool? = nil
    ) {
        self.lectureID = lectureID
        self.lastPositionSeconds = lastPositionSeconds.map { max(0, $0) }
        self.isMarkedComplete = isMarkedComplete
    }
}

public struct CreateNoteBlockInput: Sendable, Equatable {
    public var kind: NoteBlockKind
    public var text: String
    public var isChecked: Bool
    public var indentLevel: Int
    public var lectureTimestampSeconds: Int?

    public init(
        kind: NoteBlockKind = .bullet,
        text: String = "",
        isChecked: Bool = false,
        indentLevel: Int = 0,
        lectureTimestampSeconds: Int? = nil
    ) {
        self.kind = kind
        self.text = text
        self.isChecked = isChecked
        self.indentLevel = max(0, indentLevel)
        self.lectureTimestampSeconds = lectureTimestampSeconds.map { max(0, $0) }
    }
}

public struct UpdateNoteBlockInput: Sendable, Equatable {
    public var blockID: UUID
    public var kind: NoteBlockKind
    public var text: String
    public var isChecked: Bool
    public var indentLevel: Int
    public var lectureTimestampSeconds: Int?

    public init(
        blockID: UUID,
        kind: NoteBlockKind,
        text: String,
        isChecked: Bool,
        indentLevel: Int = 0,
        lectureTimestampSeconds: Int? = nil
    ) {
        self.blockID = blockID
        self.kind = kind
        self.text = text
        self.isChecked = isChecked
        self.indentLevel = max(0, indentLevel)
        self.lectureTimestampSeconds = lectureTimestampSeconds.map { max(0, $0) }
    }
}
