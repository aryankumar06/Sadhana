import FocusCore
import Foundation
import XCTest
@testable import FocusiOS

@MainActor
final class CodingProfileTests: XCTestCase {
    private let fixedNow = Date(timeIntervalSince1970: 1_751_500_000)

    func testExtractsHandlesFromUsernamesAndFullProfileURLs() {
        XCTAssertEqual(
            CodingPlatform.extractHandle(from: "https://github.com/octocat/", platform: .github),
            "octocat"
        )
        XCTAssertEqual(
            CodingPlatform.extractHandle(from: "@octocat", platform: .github),
            "octocat"
        )
        XCTAssertEqual(
            CodingPlatform.extractHandle(from: "https://leetcode.com/u/octocat/", platform: .leetcode),
            "octocat"
        )
        XCTAssertEqual(
            CodingPlatform.extractHandle(from: "https://codeforces.com/profile/tourist", platform: .codeforces),
            "tourist"
        )
        XCTAssertEqual(
            CodingPlatform.extractHandle(from: "https://www.codechef.com/users/gennady_kor", platform: .codechef),
            "gennady_kor"
        )
        XCTAssertNil(CodingPlatform.extractHandle(from: "   ", platform: .github))
        XCTAssertNil(CodingPlatform.extractHandle(from: "invalid handle!", platform: .leetcode))
    }

    func testAPIClientDecodesGitHubCodeforcesLeetCodeAndReportsCodeChefManualOnly() async throws {
        let client = CodingProfileAPIClient { request in
            let url = try XCTUnwrap(request.url)
            let absolute = url.absoluteString

            if absolute.contains("api.github.com/users/octocat") {
                let json = """
                {"login":"octocat","name":"Sample Coder","public_repos":24,"followers":19}
                """
                let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
                return (Data(json.utf8), resp)
            }

            if absolute.contains("codeforces.com/api/user.info") {
                let json = """
                {"status":"OK","result":[{"handle":"sample_cf","rating":1465,"maxRating":1512,"rank":"specialist"}]}
                """
                let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
                return (Data(json.utf8), resp)
            }

            if absolute.contains("leetcode.com/graphql") {
                let json = """
                {"data":{"matchedUser":{"username":"sample_lc","profile":{"realName":"Sample","ranking":45120},"submitStatsGlobal":{"acSubmissionNum":[{"difficulty":"All","count":210},{"difficulty":"Easy","count":95},{"difficulty":"Medium","count":90},{"difficulty":"Hard","count":25}]}}}}
                """
                let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
                return (Data(json.utf8), resp)
            }

            let resp = HTTPURLResponse(url: url, statusCode: 404, httpVersion: nil, headerFields: nil)!
            return (Data(), resp)
        }

        let gh = try await client.fetchProfile(platform: .github, handle: "octocat", now: fixedNow)
        XCTAssertEqual(gh.publicRepos, 24)
        XCTAssertEqual(gh.followers, 19)
        XCTAssertEqual(gh.primarySummaryText, "24 repos · 19 followers")

        let cf = try await client.fetchProfile(platform: .codeforces, handle: "sample_cf", now: fixedNow)
        XCTAssertEqual(cf.rating, 1465)
        XCTAssertEqual(cf.maxRating, 1512)
        XCTAssertEqual(cf.rankLabel, "specialist")

        let lc = try await client.fetchProfile(platform: .leetcode, handle: "sample_lc", now: fixedNow)
        XCTAssertEqual(lc.totalSolved, 210)
        XCTAssertEqual(lc.easySolved, 95)
        XCTAssertEqual(lc.mediumSolved, 90)
        XCTAssertEqual(lc.hardSolved, 25)
        XCTAssertEqual(lc.secondarySummaryText, "E 95 · M 90 · H 25")

        do {
            _ = try await client.fetchProfile(platform: .codechef, handle: "sample_cc", now: fixedNow)
            XCTFail("Expected CodeChef to require manual entry")
        } catch let error as CodingProfileError {
            XCTAssertEqual(error, .manualOnly(platform: .codechef))
        }
    }

    func testLocalStoreAndSheetsViewModelPersistProfilesAndFallbackOnRateLimit() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("FocusCodingProfileTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = LocalCodingProfileStore(container: AppGroupContainer(injectedDirectory: tempDir))
        let fetcher = StubCodingProfileFetcher(results: [
            .github: .success(
                CodingProfileDTO(
                    platform: .github,
                    handle: "octocat",
                    displayName: "Sample Coder",
                    publicRepos: 30,
                    followers: 12,
                    lastSyncedAt: fixedNow,
                    updatedAt: fixedNow
                )
            ),
            .leetcode: .failure(CodingProfileError.rateLimited(platform: .leetcode)),
        ])

        let vm = DSASheetsViewModel(
            dsaRepository: StubEmptyDSARepoForProfileTests(),
            workspaceRepository: StubEmptyWorkspaceForProfileTests(),
            codingProfileStore: store,
            codingProfileFetcher: fetcher
        )

        let ghSaved = await vm.saveAndSyncProfile(platform: .github, handleInput: "https://github.com/octocat")
        XCTAssertTrue(ghSaved)
        XCTAssertEqual(vm.profile(for: .github)?.publicRepos, 30)

        // Even when LeetCode rate-limits, the valid handle stays saved with an explicit warning.
        let lcSaved = await vm.saveAndSyncProfile(platform: .leetcode, handleInput: "sample_lc")
        XCTAssertTrue(lcSaved)
        XCTAssertEqual(vm.profile(for: .leetcode)?.handle, "sample_lc")
        XCTAssertNotNil(vm.profile(for: .leetcode)?.lastErrorMessage)

        // Manual CodeChef stats persist locally.
        let ccSaved = await vm.saveAndSyncProfile(
            platform: .codechef,
            handleInput: "sample_cc",
            manualRating: 1685,
            manualRankLabel: "3★",
            manualSolved: 140
        )
        XCTAssertTrue(ccSaved)
        XCTAssertEqual(vm.profile(for: .codechef)?.primarySummaryText, "1685 · 3★")

        // Reload via fresh store instance verifies disk persistence.
        let reloaded = try await store.loadProfiles()
        XCTAssertEqual(reloaded.count, 3)

        await vm.removeProfile(platform: .codechef)
        XCTAssertNil(vm.profile(for: .codechef))
    }
}

private struct StubCodingProfileFetcher: CodingProfileFetching {
    let results: [CodingPlatform: Result<CodingProfileDTO, Error>]

    func fetchProfile(platform: CodingPlatform, handle: String, now: Date) async throws -> CodingProfileDTO {
        switch results[platform] {
        case let .success(profile):
            return profile
        case let .failure(error):
            throw error
        case .none:
            throw CodingProfileError.profileNotFound(platform: platform, handle: handle)
        }
    }
}

private actor StubEmptyDSARepoForProfileTests: DSARepository {
    func fetchSheetSummaries(includeArchived: Bool) async throws -> [DSASheetSummary] { [] }
    func fetchSheet(id: UUID) async throws -> DSASheetDTO? { nil }
    func createSheet(_ input: CreateDSASheetInput) async throws -> DSASheetDTO { fatalError() }
    func updateSheet(_ input: UpdateDSASheetInput) async throws -> DSASheetDTO { fatalError() }
    func deleteSheet(id: UUID) async throws {}
    func fetchTopics(sheetID: UUID) async throws -> [DSATopicDTO] { [] }
    func createTopic(sheetID: UUID, name: String) async throws -> DSATopicDTO { fatalError() }
    func deleteTopic(id: UUID) async throws {}
    func fetchProblems(sheetID: UUID?) async throws -> [DSAProblemDTO] { [] }
    func fetchProblem(id: UUID) async throws -> DSAProblemDTO? { nil }
    func createProblem(_ input: CreateDSAProblemInput) async throws -> DSAProblemDTO { fatalError() }
    func updateProblem(_ input: UpdateDSAProblemInput) async throws -> DSAProblemDTO { fatalError() }
    func recordPractice(problemID: UUID, additionalSeconds: Int, incrementAttempt: Bool, newStatus: DSAProblemStatus?) async throws -> DSAProblemDTO { fatalError() }
    func deleteProblem(id: UUID) async throws {}
    func scheduleManualRevision(problemID: UUID, scheduledFor: Date) async throws -> RevisionRecordDTO { fatalError() }
    func completeRevision(revisionID: UUID, outcome: RevisionOutcome, customIntervals: [Int]?) async throws -> DSAProblemDTO { fatalError() }
    func importCSV(_ csvText: String, intoSheetID: UUID, overwriteProgress: Bool) async throws -> DSACSVImportReport { fatalError() }
}

private actor StubEmptyWorkspaceForProfileTests: StudyWorkspaceRepository {
    func fetchSubjectSummaries(includeArchived: Bool) async throws -> [SubjectSummary] { [] }
    func createSubject(_ input: CreateSubjectInput) async throws -> SubjectDTO { fatalError() }
    func updateSubject(_ subject: SubjectDTO) async throws -> SubjectDTO { fatalError() }
    func deleteSubject(id: UUID) async throws {}
    func fetchBoards(subjectID: UUID?, includeArchived: Bool) async throws -> [StudyBoardDTO] { [] }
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
