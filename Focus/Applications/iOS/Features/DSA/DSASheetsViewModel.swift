import FocusCore
import Foundation
import Observation

@MainActor
@Observable
final class DSASheetsViewModel {
    private(set) var summaries: [DSASheetSummary] = []
    private(set) var subjects: [SubjectDTO] = []
    private(set) var globalAnalytics = DSAAnalyticsSnapshot()
    private(set) var codingProfiles: [CodingProfileDTO] = []
    private(set) var isLoading = false
    private(set) var isSyncingProfiles = false
    private(set) var errorMessage: String?
    private(set) var profileStatusMessage: String?

    @ObservationIgnored private let dsaRepository: any DSARepository
    @ObservationIgnored private let workspaceRepository: any StudyWorkspaceRepository
    @ObservationIgnored private let sessionRepository: (any StudySessionRepository)?
    @ObservationIgnored private let codingProfileStore: (any CodingProfileStoring)?
    @ObservationIgnored private let codingProfileFetcher: (any CodingProfileFetching)?
    @ObservationIgnored private let clock: any FocusClock

    init(
        dsaRepository: any DSARepository,
        workspaceRepository: any StudyWorkspaceRepository,
        sessionRepository: (any StudySessionRepository)? = nil,
        codingProfileStore: (any CodingProfileStoring)? = nil,
        codingProfileFetcher: (any CodingProfileFetching)? = nil,
        clock: any FocusClock = SystemFocusClock()
    ) {
        self.dsaRepository = dsaRepository
        self.workspaceRepository = workspaceRepository
        self.sessionRepository = sessionRepository
        self.codingProfileStore = codingProfileStore
        self.codingProfileFetcher = codingProfileFetcher
        self.clock = clock
    }

    var availablePresets: [(name: String, sourceLabel: String, details: String)] {
        let existing = Set(summaries.map { $0.sheet.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
        return DSASheetDTO.presetTemplates.filter { !existing.contains($0.name.lowercased()) }
    }

    func profile(for platform: CodingPlatform) -> CodingProfileDTO? {
        codingProfiles.first(where: { $0.platform == platform })
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            async let loadedSummaries = dsaRepository.fetchSheetSummaries(includeArchived: false)
            async let loadedProblems = dsaRepository.fetchProblems(sheetID: nil)
            async let loadedSubjects = workspaceRepository.fetchSubjectSummaries(includeArchived: false)

            let (sheetSummaries, problems, subjectSummaries) = try await (loadedSummaries, loadedProblems, loadedSubjects)
            summaries = sheetSummaries
            subjects = subjectSummaries.map(\.subject)
            globalAnalytics = DSAAnalyticsCalculator.computeAnalytics(
                problems: problems,
                topics: [],
                asOf: clock.now
            )
            if let codingProfileStore {
                codingProfiles = (try? await codingProfileStore.loadProfiles()) ?? []
            }
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @discardableResult
    func saveAndSyncProfile(
        platform: CodingPlatform,
        handleInput: String,
        manualRating: Int? = nil,
        manualRankLabel: String? = nil,
        manualSolved: Int? = nil
    ) async -> Bool {
        guard let handle = CodingPlatform.extractHandle(from: handleInput, platform: platform) else {
            profileStatusMessage = CodingProfileError.invalidHandle(platform: platform).localizedDescription
            return false
        }

        let now = clock.now
        profileStatusMessage = nil

        if platform.supportsLiveSync, let fetcher = codingProfileFetcher {
            isSyncingProfiles = true
            defer { isSyncingProfiles = false }

            do {
                let fetched = try await fetcher.fetchProfile(platform: platform, handle: handle, now: now)
                if let store = codingProfileStore {
                    codingProfiles = try await store.saveProfile(fetched)
                } else {
                    upsertLocalProfileInMemory(fetched)
                }
                profileStatusMessage = nil
                return true
            } catch let error as CodingProfileError {
                switch error {
                case .profileNotFound, .invalidHandle:
                    profileStatusMessage = error.localizedDescription
                    return false
                case .rateLimited, .networkFailure, .invalidResponse, .manualOnly:
                    let existing = profile(for: platform)
                    let fallback = CodingProfileDTO(
                        platform: platform,
                        handle: handle,
                        displayName: existing?.handle == handle ? existing?.displayName : nil,
                        totalSolved: existing?.handle == handle ? existing?.totalSolved : nil,
                        easySolved: existing?.handle == handle ? existing?.easySolved : nil,
                        mediumSolved: existing?.handle == handle ? existing?.mediumSolved : nil,
                        hardSolved: existing?.handle == handle ? existing?.hardSolved : nil,
                        rating: existing?.handle == handle ? existing?.rating : nil,
                        maxRating: existing?.handle == handle ? existing?.maxRating : nil,
                        rankLabel: existing?.handle == handle ? existing?.rankLabel : nil,
                        publicRepos: existing?.handle == handle ? existing?.publicRepos : nil,
                        followers: existing?.handle == handle ? existing?.followers : nil,
                        lastSyncedAt: existing?.handle == handle ? existing?.lastSyncedAt : nil,
                        lastErrorMessage: error.localizedDescription,
                        updatedAt: now
                    )
                    if let store = codingProfileStore {
                        codingProfiles = (try? await store.saveProfile(fallback)) ?? codingProfiles
                    } else {
                        upsertLocalProfileInMemory(fallback)
                    }
                    profileStatusMessage = error.localizedDescription
                    return true
                }
            } catch {
                profileStatusMessage = error.localizedDescription
                return false
            }
        } else {
            let trimmedRank = manualRankLabel?.trimmingCharacters(in: .whitespacesAndNewlines)
            let manualProfile = CodingProfileDTO(
                platform: platform,
                handle: handle,
                totalSolved: manualSolved,
                rating: manualRating,
                rankLabel: trimmedRank?.isEmpty == false ? trimmedRank : nil,
                lastSyncedAt: nil,
                lastErrorMessage: nil,
                updatedAt: now
            )
            do {
                if let store = codingProfileStore {
                    codingProfiles = try await store.saveProfile(manualProfile)
                } else {
                    upsertLocalProfileInMemory(manualProfile)
                }
                profileStatusMessage = nil
                return true
            } catch {
                profileStatusMessage = error.localizedDescription
                return false
            }
        }
    }

    func refreshAllLiveProfiles() async {
        guard let fetcher = codingProfileFetcher else { return }
        let liveConnected = codingProfiles.filter { $0.platform.supportsLiveSync }
        guard !liveConnected.isEmpty else { return }

        isSyncingProfiles = true
        defer { isSyncingProfiles = false }

        var lastError: String?
        let now = clock.now
        for existing in liveConnected {
            do {
                let updated = try await fetcher.fetchProfile(
                    platform: existing.platform,
                    handle: existing.handle,
                    now: now
                )
                if let store = codingProfileStore {
                    codingProfiles = try await store.saveProfile(updated)
                } else {
                    upsertLocalProfileInMemory(updated)
                }
            } catch {
                lastError = error.localizedDescription
                var marked = existing
                marked.lastErrorMessage = error.localizedDescription
                marked.updatedAt = now
                if let store = codingProfileStore {
                    codingProfiles = (try? await store.saveProfile(marked)) ?? codingProfiles
                }
            }
        }
        profileStatusMessage = lastError
    }

    func removeProfile(platform: CodingPlatform) async {
        do {
            if let store = codingProfileStore {
                codingProfiles = try await store.deleteProfile(platform: platform)
            } else {
                codingProfiles.removeAll { $0.platform == platform }
            }
            profileStatusMessage = nil
        } catch {
            profileStatusMessage = error.localizedDescription
        }
    }

    @discardableResult
    func createSheet(_ input: CreateDSASheetInput) async -> DSASheetDTO? {
        do {
            let created = try await dsaRepository.createSheet(input)
            errorMessage = nil
            await load()
            return created
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func createPresetSheet(name: String, sourceLabel: String, details: String) async {
        do {
            let created = try await dsaRepository.createSheet(
                CreateDSASheetInput(name: name, details: details, sourceLabel: sourceLabel)
            )
            if let csv = DSACuratedSheetsCatalog.csv(forTemplateNamed: name) {
                _ = try? await dsaRepository.importCSV(csv, intoSheetID: created.id, overwriteProgress: false)
            }
            errorMessage = nil
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func deleteSheet(id: UUID) async {
        do {
            try await dsaRepository.deleteSheet(id: id)
            errorMessage = nil
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func makeDetailViewModel(for sheet: DSASheetDTO) -> DSASheetDetailViewModel {
        DSASheetDetailViewModel(
            sheet: sheet,
            dsaRepository: dsaRepository,
            sessionRepository: sessionRepository,
            clock: clock
        )
    }

    private func upsertLocalProfileInMemory(_ profile: CodingProfileDTO) {
        if let idx = codingProfiles.firstIndex(where: { $0.platform == profile.platform }) {
            codingProfiles[idx] = profile
        } else {
            codingProfiles.append(profile)
        }
    }
}
