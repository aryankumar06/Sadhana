import FocusCore
import Foundation
import SwiftData

/// Composition root: wires Screen Time, App Group, SwiftData, iCloud Sync, and WatchConnectivity services into app view models.
@MainActor
final class AppEnvironment {
    let viewModel: FocusPoCViewModel
    let workspaceRepository: any StudyWorkspaceRepository
    let lectureRepository: any LectureRepository
    let dsaRepository: any DSARepository
    let sessionRepository: any StudySessionRepository
    let appearanceStore: AppAppearanceStore
    let cloudSyncCoordinator: CloudSyncCoordinator
    let cloudSyncViewModel: CloudSyncStatusViewModel
    let watchAuthority: WatchCommandAuthorityCoordinator
    let phoneWatchService: PhoneWatchConnectivityService
    let watchStatusViewModel: WatchStatusViewModel
    let dashboardViewModel: DashboardViewModel
    let focusSessionViewModel: FocusSessionViewModel
    let subjectsViewModel: SubjectsViewModel
    let boardsHubViewModel: BoardsHubViewModel
    let lecturesViewModel: LecturesViewModel
    let dsaSheetsViewModel: DSASheetsViewModel
    let storageLocation: StorageLocation
    let startupErrorMessage: String?
    private let resetHandler: (@MainActor (AppEnvironment) async -> String?)?

    init(
        viewModel: FocusPoCViewModel,
        workspaceRepository: any StudyWorkspaceRepository,
        lectureRepository: any LectureRepository,
        dsaRepository: any DSARepository,
        sessionRepository: any StudySessionRepository,
        sessionCoordinator: SessionEngineCoordinator,
        cloudSyncCoordinator: CloudSyncCoordinator,
        authorizer: any FamilyControlsAuthorizing,
        selectionStore: any AppSelectionPersisting,
        shieldEnforcer: any ScopedShieldEnforcing,
        storageLocation: StorageLocation,
        appearanceStore: AppAppearanceStore = AppAppearanceStore(),
        notificationScheduler: any TaskNotificationScheduling = LocalStudyNotificationService(),
        metadataFetcher: any YouTubeMetadataFetching = YouTubeOEmbedClient(),
        thumbnailCache: LocalThumbnailCache = LocalThumbnailCache(),
        codingProfileStore: any CodingProfileStoring = LocalCodingProfileStore(),
        codingProfileFetcher: any CodingProfileFetching = CodingProfileAPIClient(),
        startupErrorMessage: String? = nil,
        resetHandler: (@MainActor (AppEnvironment) async -> String?)? = nil
    ) {
        self.viewModel = viewModel
        self.workspaceRepository = workspaceRepository
        self.lectureRepository = lectureRepository
        self.dsaRepository = dsaRepository
        self.sessionRepository = sessionRepository
        self.storageLocation = storageLocation
        self.appearanceStore = appearanceStore
        self.cloudSyncCoordinator = cloudSyncCoordinator

        let watchAuthority = WatchCommandAuthorityCoordinator(
            sessionCoordinator: sessionCoordinator,
            sessionRepository: sessionRepository,
            authorizer: authorizer,
            selectionStore: selectionStore,
            shieldEnforcer: shieldEnforcer
        )
        self.watchAuthority = watchAuthority

        let phoneWatchService = PhoneWatchConnectivityService(authority: watchAuthority)
        self.phoneWatchService = phoneWatchService
        let watchStatusVM = WatchStatusViewModel(
            authority: watchAuthority,
            transport: phoneWatchService
        )
        self.watchStatusViewModel = watchStatusVM

        @MainActor
        final class SyncBridge {
            var sync: (@MainActor () async -> Void)?
        }
        let syncBridge = SyncBridge()

        let dashboardVM = DashboardViewModel(
            sessionRepository: sessionRepository,
            workspaceRepository: workspaceRepository,
            lectureRepository: lectureRepository,
            dsaRepository: dsaRepository,
            appearanceStore: appearanceStore,
            notificationScheduler: notificationScheduler,
            onDidMutateSettings: {
                _ = await watchAuthority.publishLatestContext()
                await watchStatusVM.refresh()
                await syncBridge.sync?()
            },
            onDidComputeSnapshot: { dashboardSnapshot, loadedSettings in
                guard !Self.isHostingTests else { return }
                let shieldsActive = await shieldEnforcer.hasActiveShields(scope: .studySession)
                let widgetSnapshot = WidgetDisplaySnapshot.fromDashboardSnapshot(
                    dashboardSnapshot,
                    settings: loadedSettings,
                    shieldsActive: shieldsActive
                )
                _ = try? WidgetSnapshotStore().saveSnapshot(widgetSnapshot, reloadTimelines: true)
            }
        )
        weak var weakDashboardRef: DashboardViewModel?
        weakDashboardRef = dashboardVM

        let sessionVM = FocusSessionViewModel(
            coordinator: sessionCoordinator,
            sessionRepository: sessionRepository,
            workspaceRepository: workspaceRepository,
            lectureRepository: lectureRepository,
            dsaRepository: dsaRepository,
            selectionStore: selectionStore,
            appearanceStore: appearanceStore,
            onDidMutateState: {
                _ = await watchAuthority.publishLatestContext()
                await watchStatusVM.refresh()
                await weakDashboardRef?.load()
                await syncBridge.sync?()
            }
        )

        Task {
            await watchAuthority.attachTransport(phoneWatchService)
            await phoneWatchService.setOnRemoteMutation { @Sendable in
                await dashboardVM.load()
                await sessionVM.load()
                await watchStatusVM.refresh()
            }
        }

        let subjectsVM = SubjectsViewModel(repository: workspaceRepository)
        let boardsVM = BoardsHubViewModel(repository: workspaceRepository)
        let lecturesVM = LecturesViewModel(
            lectureRepository: lectureRepository,
            workspaceRepository: workspaceRepository,
            metadataFetcher: metadataFetcher,
            thumbnailCache: thumbnailCache
        )
        let dsaVM = DSASheetsViewModel(
            dsaRepository: dsaRepository,
            workspaceRepository: workspaceRepository,
            sessionRepository: sessionRepository,
            codingProfileStore: codingProfileStore,
            codingProfileFetcher: codingProfileFetcher
        )

        self.dashboardViewModel = dashboardVM
        self.focusSessionViewModel = sessionVM
        self.subjectsViewModel = subjectsVM
        self.boardsHubViewModel = boardsVM
        self.lecturesViewModel = lecturesVM
        self.dsaSheetsViewModel = dsaVM
        let cloudSyncVM = CloudSyncStatusViewModel(coordinator: cloudSyncCoordinator) {
            await dashboardVM.load()
            await dashboardVM.refreshBoards()
            await sessionVM.load()
            await subjectsVM.load()
            await boardsVM.load()
            await lecturesVM.load()
            await dsaVM.load()
            _ = await watchAuthority.publishLatestContext()
        }
        syncBridge.sync = { [weak cloudSyncVM] in
            guard !Self.isHostingTests else { return }
            await cloudSyncVM?.syncNow()
        }
        self.cloudSyncViewModel = cloudSyncVM
        self.startupErrorMessage = startupErrorMessage
        self.resetHandler = resetHandler
    }

    /// Clears all local Focus data, caches, notifications, and active shields, then refreshes all live UI state.
    func clearAllLocalData() async -> String? {
        let errorMessage = await resetHandler?(self)
        await dashboardViewModel.load()
        await dashboardViewModel.refreshBoards()
        await dashboardViewModel.refreshDayPlan()
        await focusSessionViewModel.load()
        await subjectsViewModel.load()
        await boardsHubViewModel.load()
        await lecturesViewModel.load()
        await dsaSheetsViewModel.load()
        await viewModel.clearSelection()
        await viewModel.onSceneBecameActive()
        await cloudSyncViewModel.refreshStatus()
        _ = await watchAuthority.publishLatestContext()
        await watchStatusViewModel.refresh()
        return errorMessage
    }

    func loadLocalDiagnostics() async -> SettingsView.LocalDiagnosticsSummary {
        let storageDesc: String = switch storageLocation {
        case let .appGroup(identifier):
            "Shared (\(identifier))"
        case .localFallback:
            "App-Private Fallback"
        }
        let subjectsCount = (try? await workspaceRepository.fetchSubjectSummaries(includeArchived: true).count) ?? 0
        let lecturesCount = (try? await lectureRepository.fetchLectures(subjectID: nil).count) ?? 0
        let dsaCount = (try? await dsaRepository.fetchProblems(sheetID: nil).count) ?? 0
        let sessionsCount = (try? await sessionRepository.fetchSessions(since: nil).count) ?? 0
        let schedulesCount = (try? await sessionRepository.fetchSchedules(includeDisabled: true).count) ?? 0
        return SettingsView.LocalDiagnosticsSummary(
            storageDescription: storageDesc,
            subjectsCount: subjectsCount,
            lecturesCount: lecturesCount,
            dsaProblemsCount: dsaCount,
            sessionsCount: sessionsCount,
            schedulesCount: schedulesCount
        )
    }

    static func live() -> AppEnvironment {
        let container = AppGroupContainer.resolve()
        let selectionStore = LocalFamilySelectionStore(container: container)
        let authorizer = ScreenTimeAuthorizationService()
        let manualShieldService = ManagedSettingsShieldService(selectionStore: selectionStore)
        let coordinator = FocusBlockingCoordinator(
            authorizer: authorizer,
            selectionStore: selectionStore,
            shieldEnforcer: manualShieldService,
            snapshotStore: FileEnforcementSnapshotStore(container: container)
        )
        let viewModel = FocusPoCViewModel(
            coordinator: coordinator,
            authorizer: authorizer,
            selectionStore: selectionStore,
            isRunningOnSimulator: Self.isSimulator
        )

        let modelContainer: ModelContainer
        var startupError: String?
        if Self.isHostingTests {
            do {
                modelContainer = try FocusModelContainerFactory.inMemory()
            } catch {
                fatalError("Unable to create in-memory ModelContainer for test host: \(error)")
            }
        } else {
            do {
                modelContainer = try FocusModelContainerFactory.live()
            } catch {
                startupError = "Could not open local study database (\(error.localizedDescription)). Changes are temporary in memory."
                do {
                    modelContainer = try FocusModelContainerFactory.inMemory()
                } catch {
                    fatalError("Unable to initialize fallback ModelContainer: \(error)")
                }
            }
        }

        let workspaceRepository = SwiftDataStudyWorkspaceRepository(modelContainer: modelContainer)
        let lectureRepository = SwiftDataLectureRepository(modelContainer: modelContainer)
        let dsaRepository = SwiftDataDSARepository(modelContainer: modelContainer)
        let sessionRepository = SwiftDataSessionRepository(modelContainer: modelContainer)
        let syncJournalStore = FileCloudSyncStateStore()
        let syncLocalStore = SwiftDataCloudSyncStore(
            modelContainer: modelContainer,
            journalStore: syncJournalStore
        )
        let syncTransport: any CloudKitTransport = Self.isHostingTests
            ? DisabledCloudKitTransport()
            : CloudKitPrivateDatabaseTransport()
        let cloudSyncCoordinator = CloudSyncCoordinator(
            localStore: syncLocalStore,
            transport: syncTransport,
            stateStore: syncJournalStore
        )
        let scopedEnforcer = ScopedManagedSettingsEnforcer(selectionStore: selectionStore)
        let notificationService = LocalStudyNotificationService()
        let widgetSnapshotStore = WidgetSnapshotStore(container: container)
        let enforcementSnapshotStore = FileEnforcementSnapshotStore(container: container)
        let sessionCoordinator = SessionEngineCoordinator(
            repository: sessionRepository,
            authorizer: authorizer,
            selectionStore: selectionStore,
            shieldEnforcer: scopedEnforcer,
            scheduleMonitor: DeviceActivityScheduleService(appGroupContainer: container),
            notificationScheduler: notificationService
        )
        let profileStore = LocalCodingProfileStore(container: container)
        let profileFetcher = CodingProfileAPIClient()
        let thumbnailCache = LocalThumbnailCache()
        let dataResetService = LocalDataResetService(
            modelContainer: modelContainer,
            sessionRepository: sessionRepository,
            shieldEnforcer: scopedEnforcer,
            selectionStore: selectionStore,
            enforcementSnapshotStore: enforcementSnapshotStore,
            scheduleMonitor: DeviceActivityScheduleService(appGroupContainer: container),
            notificationService: Self.isHostingTests ? nil : notificationService,
            cloudSyncStateStore: syncJournalStore,
            thumbnailCache: thumbnailCache,
            codingProfileStore: profileStore,
            widgetSnapshotStore: Self.isHostingTests ? nil : widgetSnapshotStore
        )
        let environment = AppEnvironment(
            viewModel: viewModel,
            workspaceRepository: workspaceRepository,
            lectureRepository: lectureRepository,
            dsaRepository: dsaRepository,
            sessionRepository: sessionRepository,
            sessionCoordinator: sessionCoordinator,
            cloudSyncCoordinator: cloudSyncCoordinator,
            authorizer: authorizer,
            selectionStore: selectionStore,
            shieldEnforcer: scopedEnforcer,
            storageLocation: container.storageLocation,
            notificationScheduler: notificationService,
            thumbnailCache: thumbnailCache,
            codingProfileStore: profileStore,
            codingProfileFetcher: profileFetcher,
            startupErrorMessage: startupError,
            resetHandler: { env in
                do {
                    try await dataResetService.eraseAllLocalData(reloadWidgets: !Self.isHostingTests)
                    env.appearanceStore.resetPreferencesToDefaults(resetOnboarding: false)
                    env.dashboardViewModel.dayPlanTitle = "Start of the day"
                    env.dashboardViewModel.dayPlanDescription = "Plan your focused blocks, lectures, and DSA practice in sequence."
                    env.dashboardViewModel.dayPlanStartMinutes = 9 * 60
                    return nil
                } catch {
                    return error.localizedDescription
                }
            }
        )
        if !Self.isHostingTests {
            let watchService = environment.phoneWatchService
            Task {
                await watchService.activate()
            }
        }
        return environment
    }

    static var isSimulator: Bool {
        #if targetEnvironment(simulator)
        true
        #else
        false
        #endif
    }

    /// True when the app binary is only acting as the host process for an XCTest bundle.
    static var isHostingTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }
}
