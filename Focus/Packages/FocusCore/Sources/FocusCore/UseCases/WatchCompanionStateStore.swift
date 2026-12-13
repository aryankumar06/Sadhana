import Foundation

/// Watch-side state machine wrapper ensuring the Watch NEVER claims a session is active
/// until the iPhone authority confirms the state via an acknowledgement or pushed context.
public struct WatchCompanionPresentationState: Sendable, Equatable {
    public var context: WatchCompanionContext
    public var pendingCommandAction: WatchSessionCommandAction?
    public var lastAcknowledgementStatus: WatchCommandStatus?
    public var statusBannerMessage: String?
    public var isQueuedOfflineCommand: Bool

    public init(
        context: WatchCompanionContext = .idlePlaceholder(),
        pendingCommandAction: WatchSessionCommandAction? = nil,
        lastAcknowledgementStatus: WatchCommandStatus? = nil,
        statusBannerMessage: String? = nil,
        isQueuedOfflineCommand: Bool = false
    ) {
        self.context = context
        self.pendingCommandAction = pendingCommandAction
        self.lastAcknowledgementStatus = lastAcknowledgementStatus
        self.statusBannerMessage = statusBannerMessage
        self.isQueuedOfflineCommand = isQueuedOfflineCommand
    }

    public var isAwaitingPhoneConfirmation: Bool {
        pendingCommandAction != nil
    }

    /// True ONLY when iPhone authority confirmed an ongoing session.
    public var isConfirmedOngoing: Bool {
        context.isOngoing
    }

    public func isStale(at now: Date) -> Bool {
        context.isStale(at: now)
    }
}

/// Pure Watch companion coordinator enforcing iPhone-acknowledgement-before-active invariants.
public actor WatchCompanionStateStore {
    private let transport: any WatchCompanionClientTransport
    private let clock: any FocusClock
    private var state: WatchCompanionPresentationState

    public init(
        transport: any WatchCompanionClientTransport,
        initialContext: WatchCompanionContext? = nil,
        clock: any FocusClock = SystemFocusClock()
    ) {
        self.transport = transport
        self.clock = clock
        self.state = WatchCompanionPresentationState(
            context: initialContext ?? .idlePlaceholder(at: clock.now)
        )
    }

    public func currentState() -> WatchCompanionPresentationState {
        state
    }

    /// Applies an authoritative snapshot received via `updateApplicationContext` only if newer than current.
    @discardableResult
    public func receiveAuthoritativeContext(_ incoming: WatchCompanionContext) -> WatchCompanionPresentationState {
        guard incoming.generatedAt >= state.context.generatedAt else {
            return state
        }
        state.context = incoming
        state.pendingCommandAction = nil
        state.isQueuedOfflineCommand = false
        if let msg = incoming.lastErrorMessage, !msg.isEmpty {
            state.statusBannerMessage = msg
        }
        return state
    }

    /// Dispatches a command to the iPhone. Does NOT mark a session active before receiving acknowledgement.
    @discardableResult
    public func dispatchCommand(
        action: WatchSessionCommandAction,
        mode: StudySessionMode? = nil,
        durationMinutes: Int? = nil,
        breakMinutes: Int? = nil,
        blockDistractions: Bool? = nil
    ) async -> WatchCompanionPresentationState {
        let now = clock.now
        let request = WatchCommandRequest(
            action: action,
            mode: mode,
            durationMinutes: durationMinutes,
            breakMinutes: breakMinutes,
            blockDistractions: blockDistractions,
            issuedAt: now
        )

        // Remain in unconfirmed state until iPhone returns WatchCommandAcknowledgement.
        state.pendingCommandAction = action
        state.isQueuedOfflineCommand = false
        state.statusBannerMessage = "Waiting for iPhone confirmation…"

        let reachability = await transport.currentReachabilitySnapshot()
        if reachability.isReachable {
            do {
                let ack = try await transport.sendInteractiveCommand(request)
                return applyAcknowledgement(ack)
            } catch {
                // Fall back to queued delivery via transferUserInfo for non-destructive commands.
                return await attemptQueuedFallback(request, initialError: error)
            }
        } else {
            return await attemptQueuedFallback(request, initialError: nil)
        }
    }

    private func attemptQueuedFallback(
        _ request: WatchCommandRequest,
        initialError _: Error?
    ) async -> WatchCompanionPresentationState {
        do {
            try await transport.queueTransferCommand(request)
            // Crucial invariant: context remains unstarted / idle if no session was running;
            // Watch shows "Queued for iPhone" instead of falsely claiming session is active.
            state.pendingCommandAction = request.action
            state.isQueuedOfflineCommand = true
            state.statusBannerMessage = "iPhone unreachable — command queued for sync."
            return state
        } catch {
            state.pendingCommandAction = nil
            state.isQueuedOfflineCommand = false
            state.statusBannerMessage = "Could not reach iPhone: \(error.localizedDescription)"
            return state
        }
    }

    @discardableResult
    public func applyAcknowledgement(_ ack: WatchCommandAcknowledgement) -> WatchCompanionPresentationState {
        if ack.context.generatedAt >= state.context.generatedAt {
            state.context = ack.context
        }
        state.pendingCommandAction = nil
        state.isQueuedOfflineCommand = false
        state.lastAcknowledgementStatus = ack.status
        state.statusBannerMessage = ack.message
        return state
    }
}
