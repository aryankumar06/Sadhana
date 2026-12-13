import FocusCore
import Foundation
import SwiftData

/// SwiftData persistence adapter for StudySession, FocusSettings, FocusSchedule, and ProgressEvent.
actor SwiftDataSessionRepository: ModelActor, StudySessionRepository {
    nonisolated let modelContainer: ModelContainer
    nonisolated let modelExecutor: any ModelExecutor

    private let clock: any FocusClock
    private let originDeviceID: String

    init(
        modelContainer: ModelContainer,
        clock: any FocusClock = SystemFocusClock(),
        originDeviceID: String = OriginDeviceIdentifier.current()
    ) {
        self.modelContainer = modelContainer
        let context = ModelContext(modelContainer)
        self.modelExecutor = DefaultSerialModelExecutor(modelContext: context)
        self.clock = clock
        self.originDeviceID = originDeviceID
    }

    // MARK: - Sessions

    func fetchActiveSession() async throws -> StudySessionDTO? {
        let candidates = try fetch(
            FetchDescriptor<StudySessionRecord>(
                predicate: #Predicate { $0.isDeleted == false && $0.endedAt == nil }
            )
        )
        let ongoing = candidates
            .compactMap { record -> StudySessionDTO? in
                let dto = Self.mapSession(record)
                return dto.state.isOngoing ? dto : nil
            }
            .sorted { $0.startedAt > $1.startedAt }
        return ongoing.first
    }

    func fetchSession(id: UUID) async throws -> StudySessionDTO? {
        let targetID = id
        let matches = try fetch(
            FetchDescriptor<StudySessionRecord>(
                predicate: #Predicate { $0.id == targetID && $0.isDeleted == false }
            )
        )
        return matches.first.map(Self.mapSession)
    }

    func fetchRecentSessions(limit: Int) async throws -> [StudySessionDTO] {
        guard limit > 0 else { return [] }
        var descriptor = FetchDescriptor<StudySessionRecord>(
            predicate: #Predicate { $0.isDeleted == false },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
        )
        descriptor.fetchLimit = limit
        return try fetch(descriptor).map(Self.mapSession)
    }

    func saveSession(_ session: StudySessionDTO) async throws -> StudySessionDTO {
        let targetID = session.id
        let matches = try fetch(
            FetchDescriptor<StudySessionRecord>(
                predicate: #Predicate { $0.id == targetID }
            )
        )

        let intervalsData = try StudySessionStateMachine.encodeIntervals(session.intervals)
        let now = clock.now
        let record: StudySessionRecord

        if let existing = matches.first {
            existing.title = session.title
            existing.modeRaw = session.mode.rawValue
            existing.stateRaw = session.state.rawValue
            existing.startedAt = session.startedAt
            existing.endedAt = session.endedAt
            existing.plannedBlockSeconds = session.plannedBlockSeconds
            existing.plannedBreakSeconds = session.plannedBreakSeconds
            existing.plannedFocusSeconds = session.plannedFocusSeconds
            existing.targetCycles = session.targetCycles
            existing.completedCycles = session.completedCycles
            existing.currentIntervalStartedAt = session.currentIntervalStartedAt
            existing.currentIntervalEndsAt = session.currentIntervalEndsAt
            existing.focusedSeconds = session.focusedSeconds
            existing.breakSeconds = session.breakSeconds
            existing.intervalsData = intervalsData
            existing.blockDistractions = session.blockDistractions
            existing.breakShieldPolicyRaw = session.breakShieldPolicy.rawValue
            existing.sourceRaw = session.source.rawValue
            existing.subjectID = session.subjectID
            existing.lectureID = session.lectureID
            existing.dsaProblemID = session.dsaProblemID
            existing.studyTaskID = session.studyTaskID
            existing.failureReason = session.failureReason
            existing.updatedAt = max(now, session.metadata.updatedAt)
            existing.isDeleted = session.metadata.isDeleted
            existing.deletedAt = session.metadata.deletedAt
            if existing.originDeviceID.isEmpty {
                existing.originDeviceID = originDeviceID
            }
            record = existing
        } else {
            let created = StudySessionRecord(
                id: session.id,
                createdAt: session.metadata.createdAt,
                updatedAt: max(now, session.metadata.updatedAt),
                schemaVersion: session.metadata.schemaVersion,
                isDeleted: session.metadata.isDeleted,
                deletedAt: session.metadata.deletedAt,
                originDeviceID: session.metadata.originDeviceID.isEmpty ? originDeviceID : session.metadata.originDeviceID,
                title: session.title,
                modeRaw: session.mode.rawValue,
                stateRaw: session.state.rawValue,
                startedAt: session.startedAt,
                endedAt: session.endedAt,
                plannedBlockSeconds: session.plannedBlockSeconds,
                plannedBreakSeconds: session.plannedBreakSeconds,
                plannedFocusSeconds: session.plannedFocusSeconds,
                targetCycles: session.targetCycles,
                completedCycles: session.completedCycles,
                currentIntervalStartedAt: session.currentIntervalStartedAt,
                currentIntervalEndsAt: session.currentIntervalEndsAt,
                focusedSeconds: session.focusedSeconds,
                breakSeconds: session.breakSeconds,
                intervalsData: intervalsData,
                blockDistractions: session.blockDistractions,
                breakShieldPolicyRaw: session.breakShieldPolicy.rawValue,
                sourceRaw: session.source.rawValue,
                subjectID: session.subjectID,
                lectureID: session.lectureID,
                dsaProblemID: session.dsaProblemID,
                studyTaskID: session.studyTaskID,
                failureReason: session.failureReason
            )
            modelContext.insert(created)
            record = created
        }

        try saveContext()
        return Self.mapSession(record)
    }

    // MARK: - Settings Singleton

    func fetchSettings() async throws -> FocusSettingsDTO {
        let records = try fetch(
            FetchDescriptor<FocusSettingsRecord>(
                predicate: #Predicate { $0.isDeleted == false }
            )
        )
        if let canonical = records.first(where: { $0.id == FocusSettingsDTO.singletonID }) {
            return Self.mapSettings(canonical)
        }
        if let deterministicNewest = records.sorted(by: {
            if $0.updatedAt != $1.updatedAt {
                return $0.updatedAt > $1.updatedAt
            }
            return $0.id.uuidString < $1.id.uuidString
        }).first {
            return Self.mapSettings(deterministicNewest)
        }

        let now = clock.now
        let created = FocusSettingsRecord(
            id: FocusSettingsDTO.singletonID,
            createdAt: now,
            updatedAt: now,
            originDeviceID: originDeviceID
        )
        modelContext.insert(created)
        try saveContext()
        return Self.mapSettings(created)
    }

    func updateSettings(_ settings: FocusSettingsDTO) async throws -> FocusSettingsDTO {
        let targetID = settings.id
        let records = try fetch(
            FetchDescriptor<FocusSettingsRecord>(
                predicate: #Predicate { $0.id == targetID && $0.isDeleted == false }
            )
        )
        let now = clock.now
        let record: FocusSettingsRecord
        if let existing = records.first {
            record = existing
        } else {
            let created = FocusSettingsRecord(
                id: settings.id,
                createdAt: now,
                updatedAt: now,
                originDeviceID: originDeviceID
            )
            modelContext.insert(created)
            record = created
        }

        record.dailyFocusGoalSeconds = max(900, settings.dailyFocusGoalSeconds)
        record.defaultSessionMinutes = max(5, settings.defaultSessionMinutes)
        record.defaultBreakMinutes = max(0, settings.defaultBreakMinutes)
        record.breakShieldPolicyRaw = settings.breakShieldPolicy.rawValue
        record.strictMode = settings.strictMode
        record.notificationsEnabled = settings.notificationsEnabled
        record.calendarDayResetHour = min(23, max(0, settings.calendarDayResetHour))
        record.appearanceModeRaw = settings.appearanceMode.rawValue
        record.themeColorRaw = settings.themeColor.rawValue
        record.fontScaleRaw = settings.fontScale.rawValue
        record.showTimerSeconds = settings.showTimerSeconds
        record.hapticsEnabled = settings.hapticsEnabled
        record.autoBlockOnFocusStart = settings.autoBlockOnFocusStart
        record.revisionPresetRaw = settings.revisionPreset.rawValue
        record.updatedAt = now
        record.originDeviceID = originDeviceID
        try saveContext()
        return Self.mapSettings(record)
    }

    // MARK: - Schedules

    func fetchSchedules(includeDisabled: Bool) async throws -> [FocusScheduleDTO] {
        let records = try fetch(
            FetchDescriptor<FocusScheduleRecord>(
                predicate: #Predicate { $0.isDeleted == false }
            )
        )
        return records
            .filter { includeDisabled || $0.isEnabled }
            .sorted { ($0.startHour, $0.startMinute, $0.id.uuidString) < ($1.startHour, $1.startMinute, $1.id.uuidString) }
            .map(Self.mapSchedule)
    }

    func createSchedule(_ input: CreateFocusScheduleInput) async throws -> FocusScheduleDTO {
        try FocusScheduleEvaluator.validate(
            title: input.title,
            startHour: input.startHour,
            startMinute: input.startMinute,
            endHour: input.endHour,
            endMinute: input.endMinute,
            weekdaysMask: input.weekdaysMask
        )
        let now = clock.now
        let existing = try fetch(
            FetchDescriptor<FocusScheduleRecord>(predicate: #Predicate { $0.isDeleted == false })
        )
        let maxOrder = existing.map(\.sortOrder).max()
        let created = FocusScheduleRecord(
            createdAt: now,
            updatedAt: now,
            originDeviceID: originDeviceID,
            sortOrder: SortOrderCalculator.nextOrder(after: maxOrder),
            title: input.title.trimmingCharacters(in: .whitespacesAndNewlines),
            modeRaw: input.mode.rawValue,
            startHour: min(23, max(0, input.startHour)),
            startMinute: min(59, max(0, input.startMinute)),
            endHour: min(23, max(0, input.endHour)),
            endMinute: min(59, max(0, input.endMinute)),
            weekdaysMask: input.weekdaysMask & FocusScheduleDTO.allWeekdaysMask,
            isEnabled: input.isEnabled,
            subjectID: input.subjectID,
            lectureID: input.lectureID,
            dsaProblemID: input.dsaProblemID
        )
        modelContext.insert(created)
        try saveContext()
        return Self.mapSchedule(created)
    }

    func updateSchedule(_ input: UpdateFocusScheduleInput) async throws -> FocusScheduleDTO {
        try FocusScheduleEvaluator.validate(
            title: input.title,
            startHour: input.startHour,
            startMinute: input.startMinute,
            endHour: input.endHour,
            endMinute: input.endMinute,
            weekdaysMask: input.weekdaysMask
        )
        let targetID = input.id
        let matches = try fetch(
            FetchDescriptor<FocusScheduleRecord>(
                predicate: #Predicate { $0.id == targetID && $0.isDeleted == false }
            )
        )
        guard let existing = matches.first else {
            throw StudyWorkspaceError.notFound(entity: "FocusSchedule", id: input.id)
        }
        existing.title = input.title.trimmingCharacters(in: .whitespacesAndNewlines)
        existing.modeRaw = input.mode.rawValue
        existing.startHour = min(23, max(0, input.startHour))
        existing.startMinute = min(59, max(0, input.startMinute))
        existing.endHour = min(23, max(0, input.endHour))
        existing.endMinute = min(59, max(0, input.endMinute))
        existing.weekdaysMask = input.weekdaysMask & FocusScheduleDTO.allWeekdaysMask
        existing.isEnabled = input.isEnabled
        existing.subjectID = input.subjectID
        existing.lectureID = input.lectureID
        existing.dsaProblemID = input.dsaProblemID
        existing.updatedAt = clock.now
        existing.originDeviceID = originDeviceID
        try saveContext()
        return Self.mapSchedule(existing)
    }

    func deleteSchedule(id: UUID) async throws {
        let targetID = id
        let matches = try fetch(
            FetchDescriptor<FocusScheduleRecord>(
                predicate: #Predicate { $0.id == targetID && $0.isDeleted == false }
            )
        )
        guard let existing = matches.first else {
            throw StudyWorkspaceError.notFound(entity: "FocusSchedule", id: id)
        }
        let now = clock.now
        existing.isDeleted = true
        existing.deletedAt = now
        existing.isEnabled = false
        existing.updatedAt = now
        existing.originDeviceID = originDeviceID
        try saveContext()
    }

    // MARK: - Progress Events

    func recordProgressEvent(_ event: ProgressEventDTO) async throws -> ProgressEventDTO {
        let targetID = event.id
        let existing = try fetch(
            FetchDescriptor<ProgressEventRecord>(
                predicate: #Predicate { $0.id == targetID }
            )
        )
        if let found = existing.first {
            return Self.mapProgressEvent(found)
        }

        let created = ProgressEventRecord(
            id: event.id,
            createdAt: event.metadata.createdAt,
            updatedAt: event.metadata.updatedAt,
            schemaVersion: event.metadata.schemaVersion,
            isDeleted: event.metadata.isDeleted,
            deletedAt: event.metadata.deletedAt,
            originDeviceID: event.metadata.originDeviceID.isEmpty ? originDeviceID : event.metadata.originDeviceID,
            kindRaw: event.kind.rawValue,
            occurredAt: event.occurredAt,
            calendarDayKey: event.calendarDayKey,
            durationSeconds: max(0, event.durationSeconds),
            modeRaw: event.mode?.rawValue,
            sessionID: event.sessionID,
            subjectID: event.subjectID,
            lectureID: event.lectureID,
            dsaProblemID: event.dsaProblemID,
            studyTaskID: event.studyTaskID
        )
        modelContext.insert(created)
        try saveContext()
        return Self.mapProgressEvent(created)
    }

    func fetchProgressEvents(calendarDayKey: String) async throws -> [ProgressEventDTO] {
        let targetDayKey = calendarDayKey
        let records = try fetch(
            FetchDescriptor<ProgressEventRecord>(
                predicate: #Predicate { $0.calendarDayKey == targetDayKey && $0.isDeleted == false },
                sortBy: [SortDescriptor(\.occurredAt, order: .forward)]
            )
        )
        return records.map(Self.mapProgressEvent)
    }

    func fetchProgressEvents(sinceDayKey: String?) async throws -> [ProgressEventDTO] {
        let records = try fetch(
            FetchDescriptor<ProgressEventRecord>(
                predicate: #Predicate { $0.isDeleted == false },
                sortBy: [SortDescriptor(\.occurredAt, order: .forward)]
            )
        )
        return records
            .filter { sinceDayKey == nil || $0.calendarDayKey >= sinceDayKey! }
            .map(Self.mapProgressEvent)
    }

    func fetchSessions(since: Date?) async throws -> [StudySessionDTO] {
        let records: [StudySessionRecord]
        if let sinceDate = since {
            records = try fetch(
                FetchDescriptor<StudySessionRecord>(
                    predicate: #Predicate { $0.isDeleted == false && $0.startedAt >= sinceDate },
                    sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
                )
            )
        } else {
            records = try fetch(
                FetchDescriptor<StudySessionRecord>(
                    predicate: #Predicate { $0.isDeleted == false },
                    sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
                )
            )
        }
        return records.map(Self.mapSession)
    }

    func fetchTotalFocusedSeconds(calendarDayKey: String) async throws -> Int {
        let targetDayKey = calendarDayKey
        let focusRaw = ProgressEventKind.focusBlockCompleted.rawValue
        let records = try fetch(
            FetchDescriptor<ProgressEventRecord>(
                predicate: #Predicate {
                    $0.calendarDayKey == targetDayKey && $0.kindRaw == focusRaw && $0.isDeleted == false
                }
            )
        )
        return records.reduce(0) { $0 + max(0, $1.durationSeconds) }
    }

    func fetchTotalBreakSeconds(calendarDayKey: String) async throws -> Int {
        let targetDayKey = calendarDayKey
        let breakRaw = ProgressEventKind.breakBlockCompleted.rawValue
        let records = try fetch(
            FetchDescriptor<ProgressEventRecord>(
                predicate: #Predicate {
                    $0.calendarDayKey == targetDayKey && $0.kindRaw == breakRaw && $0.isDeleted == false
                }
            )
        )
        return records.reduce(0) { $0 + max(0, $1.durationSeconds) }
    }

    // MARK: - Helpers & Mapping

    private func fetch<T: PersistentModel>(_ descriptor: FetchDescriptor<T>) throws -> [T] {
        try modelContext.fetch(descriptor)
    }

    private func saveContext() throws {
        do {
            try modelContext.save()
        } catch {
            throw StudySessionError.persistenceFailed(error.localizedDescription)
        }
    }

    private static func mapSession(_ record: StudySessionRecord) -> StudySessionDTO {
        StudySessionDTO(
            id: record.id,
            title: record.title,
            mode: StudySessionMode(rawValue: record.modeRaw) ?? .custom,
            state: StudySessionState(rawValue: record.stateRaw) ?? .interrupted,
            startedAt: record.startedAt,
            endedAt: record.endedAt,
            plannedBlockSeconds: record.plannedBlockSeconds,
            plannedBreakSeconds: record.plannedBreakSeconds,
            plannedFocusSeconds: record.plannedFocusSeconds,
            targetCycles: record.targetCycles,
            completedCycles: record.completedCycles,
            currentIntervalStartedAt: record.currentIntervalStartedAt,
            currentIntervalEndsAt: record.currentIntervalEndsAt,
            focusedSeconds: record.focusedSeconds,
            breakSeconds: record.breakSeconds,
            intervals: StudySessionStateMachine.decodeIntervals(from: record.intervalsData),
            blockDistractions: record.blockDistractions,
            breakShieldPolicy: BreakShieldPolicy(rawValue: record.breakShieldPolicyRaw) ?? .liftSessionShields,
            source: StudySessionSource(rawValue: record.sourceRaw) ?? .iphone,
            subjectID: record.subjectID,
            lectureID: record.lectureID,
            dsaProblemID: record.dsaProblemID,
            studyTaskID: record.studyTaskID,
            failureReason: record.failureReason,
            metadata: RecordMetadata(
                createdAt: record.createdAt,
                updatedAt: record.updatedAt,
                schemaVersion: record.schemaVersion,
                isDeleted: record.isDeleted,
                deletedAt: record.deletedAt,
                originDeviceID: record.originDeviceID
            )
        )
    }

    private static func mapSettings(_ record: FocusSettingsRecord) -> FocusSettingsDTO {
        FocusSettingsDTO(
            id: record.id,
            dailyFocusGoalSeconds: record.dailyFocusGoalSeconds,
            defaultSessionMinutes: record.defaultSessionMinutes,
            defaultBreakMinutes: record.defaultBreakMinutes,
            breakShieldPolicy: BreakShieldPolicy(rawValue: record.breakShieldPolicyRaw) ?? .liftSessionShields,
            strictMode: record.strictMode,
            notificationsEnabled: record.notificationsEnabled,
            calendarDayResetHour: record.calendarDayResetHour,
            appearanceMode: AppAppearanceMode.fromRaw(record.appearanceModeRaw),
            themeColor: AppThemeColor.fromRaw(record.themeColorRaw),
            fontScale: AppFontScale.fromRaw(record.fontScaleRaw),
            showTimerSeconds: record.showTimerSeconds,
            hapticsEnabled: record.hapticsEnabled,
            autoBlockOnFocusStart: record.autoBlockOnFocusStart,
            revisionPreset: DSARevisionPreset.fromRaw(record.revisionPresetRaw),
            metadata: RecordMetadata(
                createdAt: record.createdAt,
                updatedAt: record.updatedAt,
                schemaVersion: record.schemaVersion,
                isDeleted: record.isDeleted,
                deletedAt: record.deletedAt,
                originDeviceID: record.originDeviceID
            )
        )
    }

    private static func mapSchedule(_ record: FocusScheduleRecord) -> FocusScheduleDTO {
        FocusScheduleDTO(
            id: record.id,
            title: record.title,
            mode: StudySessionMode(rawValue: record.modeRaw) ?? .deepStudy,
            startHour: record.startHour,
            startMinute: record.startMinute,
            endHour: record.endHour,
            endMinute: record.endMinute,
            weekdaysMask: record.weekdaysMask,
            isEnabled: record.isEnabled,
            subjectID: record.subjectID,
            lectureID: record.lectureID,
            dsaProblemID: record.dsaProblemID,
            metadata: RecordMetadata(
                createdAt: record.createdAt,
                updatedAt: record.updatedAt,
                schemaVersion: record.schemaVersion,
                isDeleted: record.isDeleted,
                deletedAt: record.deletedAt,
                originDeviceID: record.originDeviceID
            )
        )
    }

    private static func mapProgressEvent(_ record: ProgressEventRecord) -> ProgressEventDTO {
        ProgressEventDTO(
            id: record.id,
            kind: ProgressEventKind(rawValue: record.kindRaw) ?? .focusBlockCompleted,
            occurredAt: record.occurredAt,
            calendarDayKey: record.calendarDayKey,
            durationSeconds: record.durationSeconds,
            mode: record.modeRaw.flatMap(StudySessionMode.init(rawValue:)),
            sessionID: record.sessionID,
            subjectID: record.subjectID,
            lectureID: record.lectureID,
            dsaProblemID: record.dsaProblemID,
            studyTaskID: record.studyTaskID,
            metadata: RecordMetadata(
                createdAt: record.createdAt,
                updatedAt: record.updatedAt,
                schemaVersion: record.schemaVersion,
                isDeleted: record.isDeleted,
                deletedAt: record.deletedAt,
                originDeviceID: record.originDeviceID
            )
        )
    }
}
