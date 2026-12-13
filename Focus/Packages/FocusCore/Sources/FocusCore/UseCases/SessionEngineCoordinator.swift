import Foundation

/// Coordinates StudySession lifecycle, persist-before-enforce Screen Time transitions,
/// break policies, schedule shield reconciliation, and metric-safe ProgressEvent emission.
public actor SessionEngineCoordinator {
    private let repository: any StudySessionRepository
    private let authorizer: any FamilyControlsAuthorizing
    private let selectionStore: any AppSelectionPersisting
    private let shieldEnforcer: any ScopedShieldEnforcing
    private let scheduleMonitor: any DeviceActivityScheduleMonitoring
    private let notificationScheduler: any StudyNotificationScheduling
    private let clock: any FocusClock
    private let calendar: Calendar

    public init(
        repository: any StudySessionRepository,
        authorizer: any FamilyControlsAuthorizing,
        selectionStore: any AppSelectionPersisting,
        shieldEnforcer: any ScopedShieldEnforcing,
        scheduleMonitor: any DeviceActivityScheduleMonitoring,
        notificationScheduler: any StudyNotificationScheduling,
        clock: any FocusClock = SystemFocusClock(),
        calendar: Calendar = .current
    ) {
        self.repository = repository
        self.authorizer = authorizer
        self.selectionStore = selectionStore
        self.shieldEnforcer = shieldEnforcer
        self.scheduleMonitor = scheduleMonitor
        self.notificationScheduler = notificationScheduler
        self.clock = clock
        self.calendar = calendar
    }

    /// Starts a study session using persist-before-enforce (`starting -> active`),
    /// rolling `.studySession` shields back if Screen Time enforcement fails.
    public func startSession(_ input: StartStudySessionInput) async throws -> SessionEngineSnapshot {
        if let existing = try await repository.fetchActiveSession(), existing.state.isOngoing {
            throw StudySessionError.activeSessionAlreadyExists
        }
        guard input.blockMinutes >= 1 else {
            throw StudySessionError.invalidDurationMinutes
        }
        guard input.targetCycles >= 1 else {
            throw StudySessionError.invalidTargetCycles
        }
        if input.lectureID != nil && input.dsaProblemID != nil {
            throw StudySessionError.mutuallyExclusiveLinks
        }

        let now = clock.now
        let blockSeconds = input.blockMinutes * 60
        let breakSeconds = max(0, input.breakMinutes) * 60
        let plannedFocus = blockSeconds * input.targetCycles
        let cleanTitle = input.title.trimmingCharacters(in: .whitespacesAndNewlines)

        let starting = StudySessionDTO(
            title: cleanTitle.isEmpty ? input.mode.displayName : cleanTitle,
            mode: input.mode,
            state: .starting,
            startedAt: now,
            endedAt: nil,
            plannedBlockSeconds: blockSeconds,
            plannedBreakSeconds: breakSeconds,
            plannedFocusSeconds: plannedFocus,
            targetCycles: input.targetCycles,
            completedCycles: 0,
            currentIntervalStartedAt: nil,
            currentIntervalEndsAt: nil,
            focusedSeconds: 0,
            breakSeconds: 0,
            intervals: [],
            blockDistractions: input.blockDistractions,
            breakShieldPolicy: input.breakShieldPolicy,
            source: input.source,
            subjectID: input.subjectID,
            lectureID: input.lectureID,
            dsaProblemID: input.dsaProblemID,
            studyTaskID: input.studyTaskID,
            failureReason: nil,
            metadata: RecordMetadata(createdAt: now, updatedAt: now)
        )

        // Persist `.starting` before attempting Screen Time shield changes.
        let persistedStarting = try await repository.saveSession(starting)

        if input.blockDistractions {
            let authState = await authorizer.currentAuthorizationState()
            guard authState.isAuthorized else {
                try await failStartingSession(
                    persistedStarting,
                    reason: StudySessionError.authorizationRequired(authState).localizedDescription,
                    at: now
                )
                throw StudySessionError.authorizationRequired(authState)
            }

            let selectionSummary: LocalSelectionSummary
            do {
                selectionSummary = try await selectionStore.loadSelectionSummary().summary
            } catch {
                try await failStartingSession(persistedStarting, reason: error.localizedDescription, at: now)
                throw StudySessionError.persistenceFailed(error.localizedDescription)
            }

            guard !selectionSummary.isEmpty else {
                try await failStartingSession(
                    persistedStarting,
                    reason: StudySessionError.emptyAppSelection.localizedDescription,
                    at: now
                )
                throw StudySessionError.emptyAppSelection
            }

            do {
                try await shieldEnforcer.applyShields(scope: .studySession)
            } catch {
                try? await shieldEnforcer.clearShields(scope: .studySession)
                try await failStartingSession(persistedStarting, reason: error.localizedDescription, at: now)
                throw StudySessionError.enforcementFailed(error.localizedDescription)
            }
        }

        let activated = try StudySessionStateMachine.activate(
            persistedStarting,
            at: now,
            updatedMetadata: updatedMeta(from: persistedStarting.metadata, at: now)
        )
        let savedActive = try await repository.saveSession(activated)

        let settings = try await repository.fetchSettings()
        if settings.notificationsEnabled, let endsAt = savedActive.currentIntervalEndsAt {
            await notificationScheduler.scheduleIntervalEndNotification(
                sessionID: savedActive.id,
                mode: savedActive.mode,
                isBreak: false,
                endsAt: endsAt
            )
        }

        return await currentSnapshot(activeSession: savedActive, warningMessage: nil)
    }

    /// Transitions `.active -> .onBreak`, applying the session's `BreakShieldPolicy` solely to `.studySession`.
    /// Active `.schedule` and `.manualPoC` shields are never cleared here.
    public func startBreak(breakMinutesOverride: Int? = nil) async throws -> SessionEngineSnapshot {
        guard let active = try await repository.fetchActiveSession() else {
            throw StudySessionError.noActiveSession
        }
        let now = clock.now
        let breakOverride = breakMinutesOverride.map { max(1, $0) * 60 }
        let transition = try StudySessionStateMachine.beginBreak(
            active,
            at: now,
            breakSecondsOverride: breakOverride,
            updatedMetadata: updatedMeta(from: active.metadata, at: now)
        )

        let savedBreak = try await repository.saveSession(transition.session)
        let settings = try await repository.fetchSettings()
        try await emitBlockProgressEvent(
            kind: .focusBlockCompleted,
            durationSeconds: transition.closedFocusSeconds,
            session: savedBreak,
            sequenceSuffix: "focus-\(savedBreak.intervals.count - 1)",
            at: now,
            settings: settings
        )

        var warning: String?
        if savedBreak.blockDistractions {
            switch savedBreak.breakShieldPolicy {
            case .liftSessionShields:
                do {
                    try await shieldEnforcer.clearShields(scope: .studySession)
                } catch {
                    warning = "Break started, but clearing session shields failed: \(error.localizedDescription)"
                }
            case .keepSessionShields:
                let authState = await authorizer.currentAuthorizationState()
                if authState.isAuthorized {
                    try? await shieldEnforcer.applyShields(scope: .studySession)
                }
            }
        }

        if settings.notificationsEnabled, let endsAt = savedBreak.currentIntervalEndsAt {
            await notificationScheduler.scheduleIntervalEndNotification(
                sessionID: savedBreak.id,
                mode: savedBreak.mode,
                isBreak: true,
                endsAt: endsAt
            )
        }

        return await currentSnapshot(activeSession: savedBreak, warningMessage: warning)
    }

    /// Transitions `.onBreak -> .active`, restoring `.studySession` shields if enabled.
    public func resumeFocusBlock() async throws -> SessionEngineSnapshot {
        guard let active = try await repository.fetchActiveSession() else {
            throw StudySessionError.noActiveSession
        }
        let now = clock.now
        var warning: String?

        if active.blockDistractions {
            let authState = await authorizer.currentAuthorizationState()
            if authState.isAuthorized {
                let summary = (try? await selectionStore.loadSelectionSummary().summary) ?? .empty(at: now)
                if !summary.isEmpty {
                    do {
                        try await shieldEnforcer.applyShields(scope: .studySession)
                    } catch {
                        warning = "Could not re-apply session shields: \(error.localizedDescription)"
                    }
                } else {
                    warning = StudySessionError.emptyAppSelection.localizedDescription
                }
            } else {
                warning = StudySessionError.authorizationRequired(authState).localizedDescription
            }
        }

        let transition = try StudySessionStateMachine.resumeFocus(
            active,
            at: now,
            updatedMetadata: updatedMeta(from: active.metadata, at: now)
        )
        let savedActive = try await repository.saveSession(transition.session)
        let settings = try await repository.fetchSettings()
        try await emitBlockProgressEvent(
            kind: .breakBlockCompleted,
            durationSeconds: transition.closedBreakSeconds,
            session: savedActive,
            sequenceSuffix: "break-\(savedActive.intervals.count - 1)",
            at: now,
            settings: settings
        )

        if settings.notificationsEnabled, let endsAt = savedActive.currentIntervalEndsAt {
            await notificationScheduler.scheduleIntervalEndNotification(
                sessionID: savedActive.id,
                mode: savedActive.mode,
                isBreak: false,
                endsAt: endsAt
            )
        }

        return await currentSnapshot(activeSession: savedActive, warningMessage: warning)
    }

    /// Finalizes the active session (`completed`, `cancelled`, or `interrupted`), clearing ONLY `.studySession`
    /// so overlapping scheduled or manual shields continue uninterrupted.
    public func finishSession(kind: SessionCompletionKind) async throws -> SessionEngineSnapshot {
        guard let active = try await repository.fetchActiveSession() else {
            throw StudySessionError.noActiveSession
        }
        let now = clock.now
        let targetState: StudySessionState = switch kind {
        case .completed: .completed
        case .cancelled: .cancelled
        case .interrupted: .interrupted
        }

        let finalized = try StudySessionStateMachine.finalize(
            active,
            targetState: targetState,
            at: now,
            capOpenIntervalAt: active.currentIntervalEndsAt,
            failureReason: nil,
            updatedMetadata: updatedMeta(from: active.metadata, at: now)
        )

        let savedFinal = try await repository.saveSession(finalized.session)
        let settings = try await repository.fetchSettings()

        if finalized.closedFocusSeconds > 0 {
            try await emitBlockProgressEvent(
                kind: .focusBlockCompleted,
                durationSeconds: finalized.closedFocusSeconds,
                session: savedFinal,
                sequenceSuffix: "focus-final-\(savedFinal.intervals.count)",
                at: now,
                settings: settings
            )
        }
        if finalized.closedBreakSeconds > 0 {
            try await emitBlockProgressEvent(
                kind: .breakBlockCompleted,
                durationSeconds: finalized.closedBreakSeconds,
                session: savedFinal,
                sequenceSuffix: "break-final-\(savedFinal.intervals.count)",
                at: now,
                settings: settings
            )
        }

        let sessionEventKind: ProgressEventKind = switch targetState {
        case .completed: .sessionCompleted
        case .cancelled: .sessionCancelled
        case .interrupted: .sessionInterrupted
        default: .sessionInterrupted
        }
        try await emitBlockProgressEvent(
            kind: sessionEventKind,
            durationSeconds: 0,
            session: savedFinal,
            sequenceSuffix: "session-\(targetState.rawValue)",
            at: now,
            settings: settings
        )

        try await shieldEnforcer.clearShields(scope: .studySession)
        await notificationScheduler.cancelNotifications(sessionID: savedFinal.id)

        return await currentSnapshot(activeSession: nil, warningMessage: nil)
    }

    /// Reconciles persisted session state, scheduled blocks, and Screen Time shields on app launch or foreground resume.
    /// Never invents focus duration past `currentIntervalEndsAt` when the app returns after an expired interval.
    public func reconcileOnLaunch() async throws -> SessionEngineSnapshot {
        let now = clock.now
        let authState = await authorizer.currentAuthorizationState()
        let schedules = try await repository.fetchSchedules(includeDisabled: true)
        var warnings: [String] = []

        do {
            try await scheduleMonitor.syncSchedules(schedules.filter(\.isEnabled))
        } catch {
            warnings.append("Schedule monitor sync notice: \(error.localizedDescription)")
        }

        let activeScheduleIDs = try await reconcileScheduleShields(
            schedules: schedules,
            authState: authState,
            at: now
        )

        guard let ongoing = try await repository.fetchActiveSession() else {
            if await shieldEnforcer.hasActiveShields(scope: .studySession) {
                try? await shieldEnforcer.clearShields(scope: .studySession)
            }
            return SessionEngineSnapshot(
                activeSession: nil,
                authorizationState: authState,
                hasSessionShields: false,
                activeScheduleIDs: activeScheduleIDs,
                warningMessage: warnings.first
            )
        }

        if ongoing.state == .starting {
            let interrupted = try StudySessionStateMachine.finalize(
                ongoing,
                targetState: .interrupted,
                at: now,
                failureReason: "Session interrupted before startup completed.",
                updatedMetadata: updatedMeta(from: ongoing.metadata, at: now)
            )
            let saved = try await repository.saveSession(interrupted.session)
            try? await shieldEnforcer.clearShields(scope: .studySession)
            await notificationScheduler.cancelNotifications(sessionID: saved.id)
            warnings.append("Recovered an incomplete startup session.")
            return SessionEngineSnapshot(
                activeSession: nil,
                authorizationState: authState,
                hasSessionShields: false,
                activeScheduleIDs: activeScheduleIDs,
                warningMessage: warnings.first
            )
        }

        // If the persisted interval already ended while the app was closed, close at `endsAt` without fabricating extra time.
        if let endsAt = ongoing.currentIntervalEndsAt, now >= endsAt {
            let finalState: StudySessionState = (ongoing.state == .active || ongoing.state == .onBreak) ? .completed : .interrupted
            let finalized = try StudySessionStateMachine.finalize(
                ongoing,
                targetState: finalState,
                at: endsAt,
                capOpenIntervalAt: endsAt,
                updatedMetadata: updatedMeta(from: ongoing.metadata, at: now)
            )
            let saved = try await repository.saveSession(finalized.session)
            let settings = try await repository.fetchSettings()
            if finalized.closedFocusSeconds > 0 {
                try await emitBlockProgressEvent(
                    kind: .focusBlockCompleted,
                    durationSeconds: finalized.closedFocusSeconds,
                    session: saved,
                    sequenceSuffix: "focus-reconciled-\(saved.intervals.count)",
                    at: endsAt,
                    settings: settings
                )
            }
            if finalized.closedBreakSeconds > 0 {
                try await emitBlockProgressEvent(
                    kind: .breakBlockCompleted,
                    durationSeconds: finalized.closedBreakSeconds,
                    session: saved,
                    sequenceSuffix: "break-reconciled-\(saved.intervals.count)",
                    at: endsAt,
                    settings: settings
                )
            }
            try await emitBlockProgressEvent(
                kind: .sessionCompleted,
                durationSeconds: 0,
                session: saved,
                sequenceSuffix: "session-reconciled-completed",
                at: endsAt,
                settings: settings
            )
            try? await shieldEnforcer.clearShields(scope: .studySession)
            await notificationScheduler.cancelNotifications(sessionID: saved.id)
            return SessionEngineSnapshot(
                activeSession: nil,
                authorizationState: authState,
                hasSessionShields: false,
                activeScheduleIDs: activeScheduleIDs,
                warningMessage: warnings.first
            )
        }

        // Session interval is still in progress: reconcile shields cleanly.
        if ongoing.blockDistractions {
            let shouldShieldSession = ongoing.state == .active
                || (ongoing.state == .onBreak && ongoing.breakShieldPolicy == .keepSessionShields)
            if shouldShieldSession {
                if authState.isAuthorized {
                    let selection = (try? await selectionStore.loadSelectionSummary().summary) ?? .empty(at: now)
                    if !selection.isEmpty {
                        try? await shieldEnforcer.applyShields(scope: .studySession)
                    } else {
                        warnings.append(StudySessionError.emptyAppSelection.localizedDescription)
                    }
                } else {
                    try? await shieldEnforcer.clearShields(scope: .studySession)
                    warnings.append("Screen Time authorization was revoked; study timer continues without app blocking.")
                }
            } else {
                try? await shieldEnforcer.clearShields(scope: .studySession)
            }
        }

        let hasShields = await shieldEnforcer.hasActiveShields(scope: .studySession)
        return SessionEngineSnapshot(
            activeSession: ongoing,
            authorizationState: authState,
            hasSessionShields: hasShields,
            activeScheduleIDs: activeScheduleIDs,
            warningMessage: warnings.first
        )
    }

    public func createSchedule(_ input: CreateFocusScheduleInput) async throws -> FocusScheduleDTO {
        try FocusScheduleEvaluator.validate(
            title: input.title,
            startHour: input.startHour,
            startMinute: input.startMinute,
            endHour: input.endHour,
            endMinute: input.endMinute,
            weekdaysMask: input.weekdaysMask
        )
        if input.lectureID != nil && input.dsaProblemID != nil {
            throw StudySessionError.mutuallyExclusiveLinks
        }
        let existing = try await repository.fetchSchedules(includeDisabled: false)
        if input.isEnabled && existing.count >= FocusScheduleEvaluator.maxMonitoredSchedules {
            throw StudySessionError.scheduleLimitExceeded(max: FocusScheduleEvaluator.maxMonitoredSchedules)
        }
        let created = try await repository.createSchedule(input)
        _ = try await reconcileOnLaunch()
        return created
    }

    public func updateSchedule(_ input: UpdateFocusScheduleInput) async throws -> FocusScheduleDTO {
        try FocusScheduleEvaluator.validate(
            title: input.title,
            startHour: input.startHour,
            startMinute: input.startMinute,
            endHour: input.endHour,
            endMinute: input.endMinute,
            weekdaysMask: input.weekdaysMask
        )
        if input.lectureID != nil && input.dsaProblemID != nil {
            throw StudySessionError.mutuallyExclusiveLinks
        }
        let enabledSchedules = try await repository.fetchSchedules(includeDisabled: false)
        let otherEnabledCount = enabledSchedules.filter { $0.id != input.id }.count
        if input.isEnabled && otherEnabledCount >= FocusScheduleEvaluator.maxMonitoredSchedules {
            throw StudySessionError.scheduleLimitExceeded(max: FocusScheduleEvaluator.maxMonitoredSchedules)
        }
        let updated = try await repository.updateSchedule(input)
        _ = try await reconcileOnLaunch()
        return updated
    }

    public func deleteSchedule(id: UUID) async throws {
        try await shieldEnforcer.clearShields(scope: .schedule(id))
        try await repository.deleteSchedule(id: id)
        _ = try await reconcileOnLaunch()
    }

    // MARK: - Helpers

    private func failStartingSession(_ session: StudySessionDTO, reason: String, at now: Date) async throws {
        let failed = try StudySessionStateMachine.finalize(
            session,
            targetState: .failed,
            at: now,
            failureReason: reason,
            updatedMetadata: updatedMeta(from: session.metadata, at: now)
        )
        _ = try await repository.saveSession(failed.session)
    }

    private func emitBlockProgressEvent(
        kind: ProgressEventKind,
        durationSeconds: Int,
        session: StudySessionDTO,
        sequenceSuffix: String,
        at date: Date,
        settings: FocusSettingsDTO
    ) async throws {
        let eventID = DeterministicUUID.v5(
            namespace: session.id,
            name: "\(kind.rawValue):\(sequenceSuffix)"
        )
        let dayKey = StudySessionStateMachine.calendarDayKey(
            for: date,
            resetHour: settings.calendarDayResetHour,
            calendar: calendar
        )
        let event = ProgressEventDTO(
            id: eventID,
            kind: kind,
            occurredAt: date,
            calendarDayKey: dayKey,
            durationSeconds: durationSeconds,
            mode: session.mode,
            sessionID: session.id,
            subjectID: session.subjectID,
            lectureID: session.lectureID,
            dsaProblemID: session.dsaProblemID,
            studyTaskID: session.studyTaskID,
            metadata: RecordMetadata(createdAt: date, updatedAt: date)
        )
        _ = try await repository.recordProgressEvent(event)
    }

    private func reconcileScheduleShields(
        schedules: [FocusScheduleDTO],
        authState: AuthorizationState,
        at date: Date
    ) async throws -> [UUID] {
        let nowActiveIDs = FocusScheduleEvaluator.activeScheduleIDs(
            in: schedules,
            at: date,
            calendar: calendar
        )
        let nowActiveSet = Set(nowActiveIDs)
        let selectionEmpty: Bool = if authState.isAuthorized {
            ((try? await selectionStore.loadSelectionSummary().summary.isEmpty) ?? true)
        } else {
            true
        }

        for schedule in schedules {
            let scope = EnforcementScope.schedule(schedule.id)
            if nowActiveSet.contains(schedule.id), authState.isAuthorized, !selectionEmpty {
                try? await shieldEnforcer.applyShields(scope: scope)
            } else {
                try? await shieldEnforcer.clearShields(scope: scope)
            }
        }
        return nowActiveIDs
    }

    private func currentSnapshot(activeSession: StudySessionDTO?, warningMessage: String?) async -> SessionEngineSnapshot {
        let authState = await authorizer.currentAuthorizationState()
        let hasSessionShields = await shieldEnforcer.hasActiveShields(scope: .studySession)
        let schedules = (try? await repository.fetchSchedules(includeDisabled: false)) ?? []
        let activeScheduleIDs = FocusScheduleEvaluator.activeScheduleIDs(
            in: schedules,
            at: clock.now,
            calendar: calendar
        )
        return SessionEngineSnapshot(
            activeSession: activeSession,
            authorizationState: authState,
            hasSessionShields: hasSessionShields,
            activeScheduleIDs: activeScheduleIDs,
            warningMessage: warningMessage
        )
    }

    private func updatedMeta(from existing: RecordMetadata, at date: Date) -> RecordMetadata {
        RecordMetadata(
            createdAt: existing.createdAt,
            updatedAt: date,
            schemaVersion: existing.schemaVersion,
            isDeleted: existing.isDeleted,
            deletedAt: existing.deletedAt,
            originDeviceID: existing.originDeviceID
        )
    }
}
