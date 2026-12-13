import FocusCore
import Foundation
import SwiftData

/// Performs a complete, safe wipe of all device-local study records, caches, shields, and sync bookkeeping.
/// Never contacts CloudKit directly; iCloud Private Database records remain governed by the owner's Apple Account.
struct LocalDataResetService {
    private let modelContainer: ModelContainer
    private let sessionRepository: any StudySessionRepository
    private let shieldEnforcer: any ScopedShieldEnforcing
    private let selectionStore: any AppSelectionPersisting
    private let enforcementSnapshotStore: any EnforcementSnapshotStoring
    private let scheduleMonitor: any DeviceActivityScheduleMonitoring
    private let notificationService: LocalStudyNotificationService?
    private let cloudSyncStateStore: FileCloudSyncStateStore?
    private let thumbnailCache: LocalThumbnailCache?
    private let codingProfileStore: LocalCodingProfileStore?
    private let widgetSnapshotStore: WidgetSnapshotStore?
    private let defaults: UserDefaults

    init(
        modelContainer: ModelContainer,
        sessionRepository: any StudySessionRepository,
        shieldEnforcer: any ScopedShieldEnforcing,
        selectionStore: any AppSelectionPersisting,
        enforcementSnapshotStore: any EnforcementSnapshotStoring,
        scheduleMonitor: any DeviceActivityScheduleMonitoring,
        notificationService: LocalStudyNotificationService? = nil,
        cloudSyncStateStore: FileCloudSyncStateStore? = nil,
        thumbnailCache: LocalThumbnailCache? = nil,
        codingProfileStore: LocalCodingProfileStore? = nil,
        widgetSnapshotStore: WidgetSnapshotStore? = nil,
        defaults: UserDefaults = .standard
    ) {
        self.modelContainer = modelContainer
        self.sessionRepository = sessionRepository
        self.shieldEnforcer = shieldEnforcer
        self.selectionStore = selectionStore
        self.enforcementSnapshotStore = enforcementSnapshotStore
        self.scheduleMonitor = scheduleMonitor
        self.notificationService = notificationService
        self.cloudSyncStateStore = cloudSyncStateStore
        self.thumbnailCache = thumbnailCache
        self.codingProfileStore = codingProfileStore
        self.widgetSnapshotStore = widgetSnapshotStore
        self.defaults = defaults
    }

    @MainActor
    func eraseAllLocalData(now: Date = Date(), reloadWidgets: Bool = true) async throws {
        // 1. Lift active shields & schedules cleanly before deleting underlying records.
        let schedules = (try? await sessionRepository.fetchSchedules(includeDisabled: true)) ?? []
        try? await shieldEnforcer.clearShields(scope: .studySession)
        try? await shieldEnforcer.clearShields(scope: .manualPoC)
        for schedule in schedules {
            try? await shieldEnforcer.clearShields(scope: .schedule(schedule.id))
        }
        try? await scheduleMonitor.syncSchedules([])

        if let notificationService {
            await notificationService.cancelAllNotifications()
        }

        // 2. Erase all SwiftData tables cleanly inside one ModelContext save.
        let context = ModelContext(modelContainer)
        for modelType in FocusSchemaV1.models {
            try deleteAll(modelType, in: context)
        }
        try context.save()

        // 3. Remove local device files, selections, caches, and sync state.
        try await selectionStore.clearSelection()
        try await enforcementSnapshotStore.clearSnapshot()
        if let codingProfileStore {
            try await codingProfileStore.clearAll()
        }
        if let thumbnailCache {
            try await thumbnailCache.clearAll()
        }
        if let cloudSyncStateStore {
            try await cloudSyncStateStore.resetAll()
        }
        if let widgetSnapshotStore {
            _ = try? widgetSnapshotStore.resetToEmpty(now: now, reloadTimelines: reloadWidgets)
        }

        // 4. Clear Focus preference and routine keys stored in UserDefaults.
        Self.clearFocusDefaults(defaults)
    }

    private func deleteAll<T: PersistentModel>(_ modelType: T.Type, in context: ModelContext) throws {
        try context.delete(model: modelType)
    }

    static func clearFocusDefaults(_ defaults: UserDefaults) {
        let exactKeys = [
            "focus.dayplan.title",
            "focus.dayplan.description",
            "focus.dayplan.startMinutes",
            "focus.dashboard.taskStartTimes.v1",
            "focus.appearanceMode.cached",
            "focus.themeColor.cached",
            "focus.fontScale.cached",
            "focus.showTimerSeconds.cached",
            "focus.hapticsEnabled.cached"
        ]
        for key in exactKeys {
            defaults.removeObject(forKey: key)
        }
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("focus.dayplan.skipped.") {
            defaults.removeObject(forKey: key)
        }
    }
}
