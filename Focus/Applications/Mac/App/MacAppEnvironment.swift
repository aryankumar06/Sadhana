import FocusCore
import Foundation
import Observation
import Security
import SwiftData

struct MacLocalDiagnosticsSummary: Equatable {
    var storageDescription: String
    var subjectsCount: Int
    var lecturesCount: Int
    var dsaProblemsCount: Int
    var sessionsCount: Int
    var schedulesCount: Int
}

/// Composition root for Focus on macOS: shares SwiftData, iCloud Private Database sync,
/// YouTube lectures, DSA sheets, study workspace, and Pomodoro/study sessions with iOS
/// while keeping Screen Time app blocking exclusively on iPhone.
@MainActor
@Observable
final class MacAppEnvironment {
    let modelContainer: ModelContainer
    let appGroupContainer: AppGroupContainer

    let sessionRepository: SwiftDataSessionRepository
    let workspaceRepository: SwiftDataStudyWorkspaceRepository
    let lectureRepository: SwiftDataLectureRepository
    let dsaRepository: SwiftDataDSARepository

    let notificationService: LocalStudyNotificationService
    let thumbnailCache: LocalThumbnailCache
    let codingProfileStore: LocalCodingProfileStore
    let codingProfileFetcher: CodingProfileAPIClient

    let cloudSyncStateStore: FileCloudSyncStateStore
    let cloudSyncStore: SwiftDataCloudSyncStore
    let isCloudKitEntitled: Bool
    let cloudSyncTransport: any CloudKitTransport
    let cloudSyncCoordinator: CloudSyncCoordinator
    let sessionCoordinator: SessionEngineCoordinator
    let resetService: LocalDataResetService

    let appearanceStore: AppAppearanceStore
    let dashboardViewModel: DashboardViewModel
    let sessionViewModel: FocusSessionViewModel
    let subjectsViewModel: SubjectsViewModel
    let boardsHubViewModel: BoardsHubViewModel
    let lecturesViewModel: LecturesViewModel
    let notesViewModel: MacNotesViewModel
    let dsaSheetsViewModel: DSASheetsViewModel
    let cloudSyncStatusViewModel: CloudSyncStatusViewModel

    @ObservationIgnored private var hasPerformedInitialLoad = false
    @ObservationIgnored private var lastActivationRefreshAt: Date?

    init(
        modelContainer: ModelContainer,
        appGroupContainer: AppGroupContainer = AppGroupContainer(
            injectedDirectory: MacAppEnvironment.defaultMacSupportDirectory(),
            storageLocation: .localFallback(reason: "macOS app-private workspace storage; synced with iPhone via iCloud.")
        ),
        clock: any FocusClock = SystemFocusClock(),
        appearanceStore: AppAppearanceStore = AppAppearanceStore()
    ) {
        self.modelContainer = modelContainer
        self.appGroupContainer = appGroupContainer
        self.appearanceStore = appearanceStore

        let originDeviceID = OriginDeviceIdentifier.current()
        let sessionRepository = SwiftDataSessionRepository(
            modelContainer: modelContainer,
            clock: clock,
            originDeviceID: originDeviceID
        )
        let workspaceRepository = SwiftDataStudyWorkspaceRepository(
            modelContainer: modelContainer,
            clock: clock,
            originDeviceID: originDeviceID
        )
        let lectureRepository = SwiftDataLectureRepository(
            modelContainer: modelContainer,
            clock: clock,
            originDeviceID: originDeviceID
        )
        let dsaRepository = SwiftDataDSARepository(
            modelContainer: modelContainer,
            clock: clock,
            originDeviceID: originDeviceID
        )

        self.sessionRepository = sessionRepository
        self.workspaceRepository = workspaceRepository
        self.lectureRepository = lectureRepository
        self.dsaRepository = dsaRepository

        let notificationService = LocalStudyNotificationService()
        let thumbnailCache = LocalThumbnailCache()
        let codingProfileStore = LocalCodingProfileStore(container: appGroupContainer)
        let codingProfileFetcher = CodingProfileAPIClient()

        self.notificationService = notificationService
        self.thumbnailCache = thumbnailCache
        self.codingProfileStore = codingProfileStore
        self.codingProfileFetcher = codingProfileFetcher

        let authorizer = MacNoOpAuthorizer()
        let selectionStore = MacNoOpSelectionStore()
        let shieldEnforcer = MacNoOpShieldEnforcer()
        let scheduleMonitor = MacNoOpScheduleMonitor()
        let enforcementSnapshotStore = FileEnforcementSnapshotStore(container: appGroupContainer)

        let sessionCoordinator = SessionEngineCoordinator(
            repository: sessionRepository,
            authorizer: authorizer,
            selectionStore: selectionStore,
            shieldEnforcer: shieldEnforcer,
            scheduleMonitor: scheduleMonitor,
            notificationScheduler: notificationService,
            clock: clock
        )
        self.sessionCoordinator = sessionCoordinator

        let cloudSyncStateStore = FileCloudSyncStateStore()
        let cloudSyncStore = SwiftDataCloudSyncStore(
            modelContainer: modelContainer,
            journalStore: cloudSyncStateStore,
            originDeviceID: originDeviceID
        )
        let cloudKitEntitled = Self.hasCloudKitEntitlement()
        let cloudSyncTransport: any CloudKitTransport = if cloudKitEntitled {
            CloudKitPrivateDatabaseTransport(
                containerIdentifier: CloudSyncConstants.containerIdentifier,
                zoneName: CloudSyncConstants.zoneName
            )
        } else {
            DisabledCloudKitTransport(accountState: .couldNotDetermine)
        }
        let cloudSyncCoordinator = CloudSyncCoordinator(
            localStore: cloudSyncStore,
            transport: cloudSyncTransport,
            stateStore: cloudSyncStateStore,
            clock: clock
        )

        self.cloudSyncStateStore = cloudSyncStateStore
        self.cloudSyncStore = cloudSyncStore
        self.isCloudKitEntitled = cloudKitEntitled
        self.cloudSyncTransport = cloudSyncTransport
        self.cloudSyncCoordinator = cloudSyncCoordinator

        self.resetService = LocalDataResetService(
            modelContainer: modelContainer,
            sessionRepository: sessionRepository,
            shieldEnforcer: shieldEnforcer,
            selectionStore: selectionStore,
            enforcementSnapshotStore: enforcementSnapshotStore,
            scheduleMonitor: scheduleMonitor,
            notificationService: notificationService,
            cloudSyncStateStore: cloudSyncStateStore,
            thumbnailCache: thumbnailCache,
            codingProfileStore: codingProfileStore,
            widgetSnapshotStore: nil
        )

        let subjectsVM = SubjectsViewModel(repository: workspaceRepository)
        let boardsHubVM = BoardsHubViewModel(repository: workspaceRepository)
        let lecturesVM = LecturesViewModel(
            lectureRepository: lectureRepository,
            workspaceRepository: workspaceRepository,
            metadataFetcher: YouTubeOEmbedClient(),
            thumbnailCache: thumbnailCache
        )
        let notesVM = MacNotesViewModel(
            lectureRepository: lectureRepository,
            workspaceRepository: workspaceRepository
        )
        let dsaSheetsVM = DSASheetsViewModel(
            dsaRepository: dsaRepository,
            workspaceRepository: workspaceRepository,
            sessionRepository: sessionRepository,
            codingProfileStore: codingProfileStore,
            codingProfileFetcher: codingProfileFetcher,
            clock: clock
        )

        @MainActor
        final class CallbackBridge {
            var sync: (@MainActor () async -> Void)?
            var refresh: (@MainActor () async -> Void)?
        }
        let bridge = CallbackBridge()

        let cloudSyncStatusVM = CloudSyncStatusViewModel(
            coordinator: cloudSyncCoordinator,
            onDidSyncRemoteChanges: {
                await bridge.refresh?()
            }
        )

        let sessionVM = FocusSessionViewModel(
            coordinator: sessionCoordinator,
            sessionRepository: sessionRepository,
            workspaceRepository: workspaceRepository,
            lectureRepository: lectureRepository,
            dsaRepository: dsaRepository,
            selectionStore: nil,
            clock: clock,
            appearanceStore: appearanceStore,
            onDidMutateState: {
                await bridge.sync?()
            }
        )

        let dashboardVM = DashboardViewModel(
            sessionRepository: sessionRepository,
            workspaceRepository: workspaceRepository,
            lectureRepository: lectureRepository,
            dsaRepository: dsaRepository,
            clock: clock,
            appearanceStore: appearanceStore,
            notificationScheduler: notificationService,
            onDidMutateSettings: {
                await bridge.sync?()
            }
        )

        self.subjectsViewModel = subjectsVM
        self.boardsHubViewModel = boardsHubVM
        self.lecturesViewModel = lecturesVM
        self.notesViewModel = notesVM
        self.dsaSheetsViewModel = dsaSheetsVM
        self.cloudSyncStatusViewModel = cloudSyncStatusVM
        self.sessionViewModel = sessionVM
        self.dashboardViewModel = dashboardVM

        bridge.sync = { [weak cloudSyncStatusVM, cloudKitEntitled] in
            guard cloudKitEntitled else { return }
            await cloudSyncStatusVM?.syncNow()
        }
        bridge.refresh = { [weak dashboardVM, weak sessionVM, weak subjectsVM, weak boardsHubVM, weak lecturesVM, weak notesVM, weak dsaSheetsVM] in
            async let a: Void = dashboardVM?.load() ?? ()
            async let b: Void = dashboardVM?.refreshBoards() ?? ()
            async let c: Void = sessionVM?.load() ?? ()
            async let d: Void = subjectsVM?.load() ?? ()
            async let e: Void = boardsHubVM?.load() ?? ()
            async let f: Void = lecturesVM?.load() ?? ()
            async let g: Void = notesVM?.load() ?? ()
            async let h: Void = dsaSheetsVM?.load() ?? ()
            _ = await (a, b, c, d, e, f, g, h)
        }
    }

    static func live() -> MacAppEnvironment {
        do {
            let container = try FocusModelContainerFactory.live()
            return MacAppEnvironment(modelContainer: container)
        } catch {
            fatalError("Failed to initialize Focus SwiftData container on macOS: \(error)")
        }
    }

    /// Loads only essential initial UI state synchronously and yields before syncing/warming secondary tabs.
    func performInitialLoadIfNeeded() async {
        guard !hasPerformedInitialLoad else { return }
        hasPerformedInitialLoad = true
        lastActivationRefreshAt = Date()

        await sessionViewModel.onSceneBecameActive()
        await dashboardViewModel.load()
        await dashboardViewModel.refreshBoards()

        // Yield back to UI runloop so the window renders immediately before warming secondary stores.
        await Task.yield()

        await cloudSyncStatusViewModel.refreshStatus()
        if isCloudKitEntitled {
            await cloudSyncStatusViewModel.syncNow()
        }
    }

    /// Throttled activation refresh so switching windows never stalls the UI thread.
    func refreshOnWindowActivated() async {
        guard hasPerformedInitialLoad else {
            await performInitialLoadIfNeeded()
            return
        }
        let now = Date()
        if let last = lastActivationRefreshAt, now.timeIntervalSince(last) < 20 {
            return
        }
        lastActivationRefreshAt = now

        await sessionViewModel.onSceneBecameActive()
        if isCloudKitEntitled {
            await cloudSyncStatusViewModel.syncNow()
        }
    }

    func refreshAllViewModels() async {
        async let a: Void = dashboardViewModel.load()
        async let b: Void = dashboardViewModel.refreshBoards()
        async let c: Void = sessionViewModel.load()
        async let d: Void = subjectsViewModel.load()
        async let e: Void = boardsHubViewModel.load()
        async let f: Void = lecturesViewModel.load()
        async let g: Void = notesViewModel.load()
        async let h: Void = dsaSheetsViewModel.load()
        _ = await (a, b, c, d, e, f, g, h)
    }

    func syncAllNow() async {
        lastActivationRefreshAt = Date()
        if isCloudKitEntitled {
            await cloudSyncStatusViewModel.syncNow()
        } else {
            await cloudSyncStatusViewModel.refreshStatus()
        }
        await refreshAllViewModels()
    }

    func loadLocalDiagnostics() async -> MacLocalDiagnosticsSummary {
        let subjectsCount = (try? await workspaceRepository.fetchSubjectSummaries(includeArchived: true).count) ?? 0
        let lecturesCount = (try? await lectureRepository.fetchLectures(subjectID: nil).count) ?? 0
        let dsaProblemsCount = (try? await dsaRepository.fetchProblems(sheetID: nil).count) ?? 0
        let sessionsCount = (try? await sessionRepository.fetchSessions(since: nil).count) ?? 0
        let schedulesCount = (try? await sessionRepository.fetchSchedules(includeDisabled: true).count) ?? 0
        return MacLocalDiagnosticsSummary(
            storageDescription: appGroupContainer.directoryURL.path,
            subjectsCount: subjectsCount,
            lecturesCount: lecturesCount,
            dsaProblemsCount: dsaProblemsCount,
            sessionsCount: sessionsCount,
            schedulesCount: schedulesCount
        )
    }

    func performClearLocalData() async -> String? {
        do {
            try await resetService.eraseAllLocalData(reloadWidgets: false)
            UserDefaults.standard.removeObject(forKey: "focus.taskStartTimes.v1")
            appearanceStore.resetPreferencesToDefaults(resetOnboarding: false)
            await sessionViewModel.onSceneBecameActive()
            await refreshAllViewModels()
            await cloudSyncStatusViewModel.refreshStatus()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private static func hasCloudKitEntitlement() -> Bool {
        guard let task = SecTaskCreateFromSelf(nil),
              let value = SecTaskCopyValueForEntitlement(
                  task,
                  "com.apple.developer.icloud-container-identifiers" as CFString,
                  nil
              ) else {
            return false
        }
        if let identifiers = value as? [String] {
            return identifiers.contains(CloudSyncConstants.containerIdentifier)
        }
        return false
    }

    private static func defaultMacSupportDirectory(fileManager: FileManager = .default) -> URL {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return base.appendingPathComponent("FocusMacFallback", isDirectory: true)
    }
}
