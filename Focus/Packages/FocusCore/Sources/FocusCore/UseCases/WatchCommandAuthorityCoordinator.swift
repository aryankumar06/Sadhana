import Foundation

/// Runs exclusively on the iPhone authority to validate, deduplicate, execute,
/// and acknowledge Apple Watch commands before updating Watch state.
public actor WatchCommandAuthorityCoordinator {
    private static let maxCachedCommandIDs = 256

    private let sessionCoordinator: SessionEngineCoordinator
    private let sessionRepository: any StudySessionRepository
    private let authorizer: any FamilyControlsAuthorizing
    private let selectionStore: any AppSelectionPersisting
    private let shieldEnforcer: any ScopedShieldEnforcing
    private let clock: any FocusClock
    private let calendar: Calendar

    private var processedCommandIDs: [UUID] = []
    private var processedAcknowledgements: [UUID: WatchCommandAcknowledgement] = [:]
    private var phoneTransport: (any WatchConnectivityPhoneTransport)?

    public init(
        sessionCoordinator: SessionEngineCoordinator,
        sessionRepository: any StudySessionRepository,
        authorizer: any FamilyControlsAuthorizing,
        selectionStore: any AppSelectionPersisting,
        shieldEnforcer: any ScopedShieldEnforcing,
        phoneTransport: (any WatchConnectivityPhoneTransport)? = nil,
        clock: any FocusClock = SystemFocusClock(),
        calendar: Calendar = .current
    ) {
        self.sessionCoordinator = sessionCoordinator
        self.sessionRepository = sessionRepository
        self.authorizer = authorizer
        self.selectionStore = selectionStore
        self.shieldEnforcer = shieldEnforcer
        self.phoneTransport = phoneTransport
        self.clock = clock
        self.calendar = calendar
    }

    public func attachTransport(_ transport: any WatchConnectivityPhoneTransport) {
        self.phoneTransport = transport
    }

    /// Rebuilds the authoritative Watch context from persisted iPhone records and pushes it via WCSession.
    @discardableResult
    public func publishLatestContext(warningMessage: String? = nil) async -> WatchCompanionContext {
        let context = await buildCurrentContext(lastErrorMessage: warningMessage)
        await phoneTransport?.pushApplicationContext(context)
        return context
    }

    /// Handles a command originating from Apple Watch with strict expiry, deduplication, and authority validation.
    public func handleCommand(_ request: WatchCommandRequest) async -> WatchCommandAcknowledgement {
        let now = clock.now

        if let prior = processedAcknowledgements[request.commandID] {
            let freshContext = await buildCurrentContext(lastErrorMessage: prior.message)
            return WatchCommandAcknowledgement(
                commandID: request.commandID,
                action: request.action,
                status: .rejectedDuplicate,
                message: "Duplicate Watch command ignored (already processed).",
                processedAt: now,
                context: freshContext
            )
        }

        if request.isStale(at: now) {
            let freshContext = await buildCurrentContext(lastErrorMessage: nil)
            let ack = WatchCommandAcknowledgement(
                commandID: request.commandID,
                action: request.action,
                status: .rejectedStale,
                message: "Watch command expired before iPhone received it.",
                processedAt: now,
                context: freshContext
            )
            await phoneTransport?.pushApplicationContext(freshContext)
            return ack
        }

        let ack: WatchCommandAcknowledgement
        switch request.action {
        case .requestSync:
            let freshContext = await buildCurrentContext(lastErrorMessage: nil)
            ack = WatchCommandAcknowledgement(
                commandID: request.commandID,
                action: request.action,
                status: .accepted,
                message: nil,
                processedAt: now,
                context: freshContext
            )
        case .startSession:
            ack = await executeStartSession(request, at: now)
        case .startBreak:
            ack = await executeBreak(request, at: now)
        case .resumeFocus:
            ack = await executeResumeFocus(request, at: now)
        case .completeSession:
            ack = await executeFinish(request, kind: .completed, at: now)
        case .cancelSession:
            ack = await executeFinish(request, kind: .cancelled, at: now)
        }

        recordAcknowledgement(ack)
        await phoneTransport?.pushApplicationContext(ack.context)
        return ack
    }

    // MARK: - Command Execution

    private func executeStartSession(_ request: WatchCommandRequest, at now: Date) async -> WatchCommandAcknowledgement {
        do {
            let settings = try await sessionRepository.fetchSettings()
            let mode = request.mode ?? .deepStudy
            let blockMinutes = request.durationMinutes ?? settings.defaultSessionMinutes
            let breakMinutes = request.breakMinutes ?? settings.defaultBreakMinutes
            let blockDistractions = request.blockDistractions ?? settings.autoBlockOnFocusStart

            let input = StartStudySessionInput(
                title: mode.displayName,
                mode: mode,
                blockMinutes: max(1, blockMinutes),
                breakMinutes: max(0, breakMinutes),
                targetCycles: 1,
                blockDistractions: blockDistractions,
                breakShieldPolicy: settings.breakShieldPolicy,
                source: .watch
            )
            let engineSnapshot = try await sessionCoordinator.startSession(input)
            let context = await buildCurrentContext(lastErrorMessage: engineSnapshot.warningMessage)
            return WatchCommandAcknowledgement(
                commandID: request.commandID,
                action: request.action,
                status: .accepted,
                message: engineSnapshot.warningMessage,
                processedAt: now,
                context: context
            )
        } catch let error as StudySessionError {
            return await rejection(for: error, request: request, at: now)
        } catch {
            let context = await buildCurrentContext(lastErrorMessage: error.localizedDescription)
            return WatchCommandAcknowledgement(
                commandID: request.commandID,
                action: request.action,
                status: .failed,
                message: error.localizedDescription,
                processedAt: now,
                context: context
            )
        }
    }

    private func executeBreak(_ request: WatchCommandRequest, at now: Date) async -> WatchCommandAcknowledgement {
        do {
            let engineSnapshot = try await sessionCoordinator.startBreak(breakMinutesOverride: request.breakMinutes)
            let context = await buildCurrentContext(lastErrorMessage: engineSnapshot.warningMessage)
            return WatchCommandAcknowledgement(
                commandID: request.commandID,
                action: request.action,
                status: .accepted,
                message: engineSnapshot.warningMessage,
                processedAt: now,
                context: context
            )
        } catch let error as StudySessionError {
            return await rejection(for: error, request: request, at: now)
        } catch {
            let context = await buildCurrentContext(lastErrorMessage: error.localizedDescription)
            return WatchCommandAcknowledgement(
                commandID: request.commandID,
                action: request.action,
                status: .failed,
                message: error.localizedDescription,
                processedAt: now,
                context: context
            )
        }
    }

    private func executeResumeFocus(_ request: WatchCommandRequest, at now: Date) async -> WatchCommandAcknowledgement {
        do {
            let engineSnapshot = try await sessionCoordinator.resumeFocusBlock()
            let context = await buildCurrentContext(lastErrorMessage: engineSnapshot.warningMessage)
            return WatchCommandAcknowledgement(
                commandID: request.commandID,
                action: request.action,
                status: .accepted,
                message: engineSnapshot.warningMessage,
                processedAt: now,
                context: context
            )
        } catch let error as StudySessionError {
            return await rejection(for: error, request: request, at: now)
        } catch {
            let context = await buildCurrentContext(lastErrorMessage: error.localizedDescription)
            return WatchCommandAcknowledgement(
                commandID: request.commandID,
                action: request.action,
                status: .failed,
                message: error.localizedDescription,
                processedAt: now,
                context: context
            )
        }
    }

    private func executeFinish(
        _ request: WatchCommandRequest,
        kind: SessionCompletionKind,
        at now: Date
    ) async -> WatchCommandAcknowledgement {
        do {
            let engineSnapshot = try await sessionCoordinator.finishSession(kind: kind)
            let context = await buildCurrentContext(lastErrorMessage: engineSnapshot.warningMessage)
            return WatchCommandAcknowledgement(
                commandID: request.commandID,
                action: request.action,
                status: .accepted,
                message: engineSnapshot.warningMessage,
                processedAt: now,
                context: context
            )
        } catch let error as StudySessionError {
            return await rejection(for: error, request: request, at: now)
        } catch {
            let context = await buildCurrentContext(lastErrorMessage: error.localizedDescription)
            return WatchCommandAcknowledgement(
                commandID: request.commandID,
                action: request.action,
                status: .failed,
                message: error.localizedDescription,
                processedAt: now,
                context: context
            )
        }
    }

    private func rejection(
        for error: StudySessionError,
        request: WatchCommandRequest,
        at now: Date
    ) async -> WatchCommandAcknowledgement {
        let status: WatchCommandStatus = switch error {
        case .activeSessionAlreadyExists, .invalidTransition:
            .rejectedConflict
        case .noActiveSession:
            .rejectedNoActiveSession
        case .authorizationRequired:
            .rejectedAuthorizationRequired
        case .emptyAppSelection:
            .rejectedSelectionEmpty
        default:
            .failed
        }
        let context = await buildCurrentContext(lastErrorMessage: error.localizedDescription)
        return WatchCommandAcknowledgement(
            commandID: request.commandID,
            action: request.action,
            status: status,
            message: error.localizedDescription,
            processedAt: now,
            context: context
        )
    }

    // MARK: - Context Assembly & Deduplication

    private func buildCurrentContext(lastErrorMessage: String?) async -> WatchCompanionContext {
        let now = clock.now
        let settings = (try? await sessionRepository.fetchSettings())
            ?? FocusSettingsDTO(metadata: RecordMetadata(createdAt: now, updatedAt: now))
        let activeSession = try? await sessionRepository.fetchActiveSession()

        let resetHour = settings.calendarDayResetHour
        let weekLookback = calendar.date(byAdding: .day, value: -14, to: now) ?? now.addingTimeInterval(-14 * 86_400)
        let sinceDayKey = StudySessionStateMachine.calendarDayKey(
            for: weekLookback,
            resetHour: resetHour,
            calendar: calendar
        )
        let sessions = (try? await sessionRepository.fetchSessions(since: weekLookback)) ?? []
        let events = (try? await sessionRepository.fetchProgressEvents(sinceDayKey: sinceDayKey)) ?? []

        let weekly = StudyAnalyticsCalculator.computeWeeklySummary(
            asOf: now,
            settings: settings,
            activeSession: activeSession,
            sessions: sessions,
            progressEvents: events,
            calendar: calendar
        )
        let liveFocusDelta = StudyAnalyticsCalculator.liveOpenFocusDelta(activeSession: activeSession, at: now)
        let streak = StudyAnalyticsCalculator.computeStreak(
            asOf: now,
            settings: settings,
            liveTodayFocusDelta: liveFocusDelta,
            progressEvents: events,
            calendar: calendar
        )
        let todayFocused = weekly.days.last?.focusedSeconds ?? liveFocusDelta
        let todayBreak = weekly.days.last?.breakSeconds ?? StudyAnalyticsCalculator.liveOpenBreakDelta(activeSession: activeSession, at: now)

        let authState = await authorizer.currentAuthorizationState()
        let selectionSummary = (try? await selectionStore.loadSelectionSummary().summary)
        let blockingReady = authState.isAuthorized && selectionSummary?.isEmpty == false
        let shieldsActive = await shieldEnforcer.hasActiveShields(scope: .studySession)

        return WatchCompanionContext(
            generatedAt: now,
            sessionID: activeSession?.id,
            sessionTitle: activeSession?.title,
            sessionState: activeSession?.state,
            sessionMode: activeSession?.mode,
            intervalStartedAt: activeSession?.currentIntervalStartedAt,
            intervalEndsAt: activeSession?.currentIntervalEndsAt,
            focusedSecondsInSession: activeSession?.liveFocusedSeconds(at: now) ?? 0,
            breakSecondsInSession: activeSession?.liveBreakSeconds(at: now) ?? 0,
            todayFocusedSeconds: todayFocused,
            todayBreakSeconds: todayBreak,
            dailyGoalSeconds: settings.dailyFocusGoalSeconds,
            currentStreakDays: streak.currentStudyStreakDays,
            defaultSessionMinutes: settings.defaultSessionMinutes,
            defaultBreakMinutes: settings.defaultBreakMinutes,
            strictMode: settings.strictMode,
            hapticsEnabled: settings.hapticsEnabled,
            shieldsActive: shieldsActive,
            blockingReadyOnPhone: blockingReady,
            lastErrorMessage: lastErrorMessage,
            themeColor: settings.themeColor
        )
    }

    private func recordAcknowledgement(_ ack: WatchCommandAcknowledgement) {
        if processedAcknowledgements[ack.commandID] != nil {
            return
        }
        processedAcknowledgements[ack.commandID] = ack
        processedCommandIDs.append(ack.commandID)
        if processedCommandIDs.count > Self.maxCachedCommandIDs {
            let overflow = processedCommandIDs.count - Self.maxCachedCommandIDs
            for _ in 0 ..< overflow {
                let oldest = processedCommandIDs.removeFirst()
                processedAcknowledgements.removeValue(forKey: oldest)
            }
        }
    }
}
