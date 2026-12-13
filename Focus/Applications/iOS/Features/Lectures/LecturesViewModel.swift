import FocusCore
import Foundation
import Observation

@MainActor
@Observable
final class LecturesViewModel {
    struct MetadataLookupResult: Equatable {
        let videoID: String
        let canonicalURL: String
        let initialTimestampSeconds: Int?
        let metadata: YouTubeOEmbedMetadata?
        let warningMessage: String?
    }

    private(set) var lectures: [LectureDTO] = []
    private(set) var subjects: [SubjectDTO] = []
    private(set) var subjectsByID: [UUID: SubjectDTO] = [:]
    private(set) var boards: [StudyBoardDTO] = []
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    var selectedSubjectID: UUID?
    var searchQuery = ""

    @ObservationIgnored let thumbnailCache: LocalThumbnailCache
    @ObservationIgnored private let lectureRepository: any LectureRepository
    @ObservationIgnored private let workspaceRepository: any StudyWorkspaceRepository
    @ObservationIgnored private let metadataFetcher: any YouTubeMetadataFetching

    init(
        lectureRepository: any LectureRepository,
        workspaceRepository: any StudyWorkspaceRepository,
        metadataFetcher: any YouTubeMetadataFetching,
        thumbnailCache: LocalThumbnailCache
    ) {
        self.lectureRepository = lectureRepository
        self.workspaceRepository = workspaceRepository
        self.metadataFetcher = metadataFetcher
        self.thumbnailCache = thumbnailCache
    }

    var filteredLectures: [LectureDTO] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        return lectures.filter { lecture in
            if let selectedSubjectID, lecture.subjectID != selectedSubjectID {
                return false
            }
            guard !query.isEmpty else { return true }
            return lecture.title.localizedCaseInsensitiveContains(query)
                || lecture.channelName.localizedCaseInsensitiveContains(query)
                || lecture.seriesTitle.localizedCaseInsensitiveContains(query)
        }
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            async let loadedLectures = lectureRepository.fetchLectures(subjectID: nil)
            async let loadedSubjects = workspaceRepository.fetchSubjectSummaries(includeArchived: false)
            async let loadedBoards = workspaceRepository.fetchBoards(subjectID: nil, includeArchived: false)

            let (lecturesResult, summariesResult, boardsResult) = try await (loadedLectures, loadedSubjects, loadedBoards)
            lectures = lecturesResult
            subjects = summariesResult.map(\.subject)
            subjectsByID = Dictionary(uniqueKeysWithValues: subjects.map { ($0.id, $0) })
            boards = boardsResult
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func lookupMetadata(for rawURL: String) async -> MetadataLookupResult {
        let parsed: ParsedYouTubeURL? = try? YouTubeURLParser.parse(rawURL)
        do {
            let metadata = try await metadataFetcher.fetchMetadata(for: rawURL)
            return MetadataLookupResult(
                videoID: metadata.videoID,
                canonicalURL: metadata.canonicalURL,
                initialTimestampSeconds: parsed?.initialTimestampSeconds,
                metadata: metadata,
                warningMessage: nil
            )
        } catch {
            return MetadataLookupResult(
                videoID: parsed?.videoID ?? "",
                canonicalURL: parsed?.canonicalURL.absoluteString ?? "",
                initialTimestampSeconds: parsed?.initialTimestampSeconds,
                metadata: nil,
                warningMessage: error.localizedDescription
            )
        }
    }

    @discardableResult
    func createLecture(_ input: CreateLectureInput) async -> LectureDTO? {
        do {
            let created = try await lectureRepository.createLecture(input)
            errorMessage = nil
            await load()
            return created
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func deleteLecture(id: UUID) async {
        let videoID = lectures.first(where: { $0.id == id })?.videoID ?? ""
        do {
            try await lectureRepository.deleteLecture(id: id)
            if !videoID.isEmpty {
                await thumbnailCache.removeCachedThumbnail(forVideoID: videoID)
            }
            errorMessage = nil
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func subjectName(for subjectID: UUID?) -> String? {
        guard let subjectID else { return nil }
        return subjectsByID[subjectID]?.name
    }

    func makeDetailViewModel(for lecture: LectureDTO) -> LectureDetailViewModel {
        LectureDetailViewModel(
            lecture: lecture,
            lectureRepository: lectureRepository,
            workspaceRepository: workspaceRepository,
            thumbnailCache: thumbnailCache
        )
    }
}
