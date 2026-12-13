import FocusCore
import Foundation
import Observation
#if os(watchOS)
import WatchKit
#endif

/// Companion presentation model for the Apple Watch app.
/// Mirrors iPhone authority state via `WatchCompanionStateStore` and plays haptics only on confirmed transitions.
@MainActor
@Observable
final class WatchFocusViewModel {
    private(set) var presentationState = WatchCompanionPresentationState()
    private(set) var reachability = WatchReachabilitySnapshot()
    private(set) var isSendingCommand = false

    var selectedMode: StudySessionMode = .deepStudy
    var selectedDurationMinutes = 45

    @ObservationIgnored private let stateStore: WatchCompanionStateStore
    @ObservationIgnored private let client: WatchConnectivityClient

    init() {
        let client = WatchConnectivityClient()
        self.client = client
        self.stateStore = WatchCompanionStateStore(transport: client)
    }

    func activate() async {
        await client.setOnContextReceived { [weak self] context in
            await MainActor.run {
                self?.handlePushedContext(context)
            }
        }
        await client.activate()
        reachability = await client.currentReachabilitySnapshot()
        presentationState = await stateStore.currentState()
        if reachability.isReachable {
            await requestSync()
        }
    }

    func startFocus() async {
        await dispatch(
            action: .startSession,
            mode: selectedMode,
            durationMinutes: selectedDurationMinutes,
            breakMinutes: presentationState.context.defaultBreakMinutes,
            blockDistractions: nil
        )
    }

    func takeBreak() async {
        await dispatch(action: .startBreak)
    }

    func resumeFocus() async {
        await dispatch(action: .resumeFocus)
    }

    func completeSession() async {
        await dispatch(action: .completeSession)
    }

    func cancelSession() async {
        await dispatch(action: .cancelSession)
    }

    func requestSync() async {
        await dispatch(action: .requestSync)
    }

    // MARK: - Helpers

    private func dispatch(
        action: WatchSessionCommandAction,
        mode: StudySessionMode? = nil,
        durationMinutes: Int? = nil,
        breakMinutes: Int? = nil,
        blockDistractions: Bool? = nil
    ) async {
        isSendingCommand = true
        defer { isSendingCommand = false }

        let next = await stateStore.dispatchCommand(
            action: action,
            mode: mode,
            durationMinutes: durationMinutes,
            breakMinutes: breakMinutes,
            blockDistractions: blockDistractions
        )
        presentationState = next
        reachability = await client.currentReachabilitySnapshot()
        playFeedback(for: next)
    }

    private func handlePushedContext(_ context: WatchCompanionContext) {
        Task {
            let updated = await stateStore.receiveAuthoritativeContext(context)
            presentationState = updated
            reachability = await client.currentReachabilitySnapshot()
        }
    }

    private func playFeedback(for state: WatchCompanionPresentationState) {
        guard state.context.hapticsEnabled else { return }
        #if os(watchOS)
        switch state.lastAcknowledgementStatus {
        case .accepted:
            switch state.context.sessionState {
            case .active:
                WKInterfaceDevice.current().play(.start)
            case .onBreak:
                WKInterfaceDevice.current().play(.directionUp)
            case nil, .completed:
                WKInterfaceDevice.current().play(.success)
            default:
                WKInterfaceDevice.current().play(.click)
            }
        case .rejectedStale, .rejectedDuplicate, .rejectedConflict, .rejectedNoActiveSession, .rejectedAuthorizationRequired, .rejectedSelectionEmpty, .failed:
            WKInterfaceDevice.current().play(.failure)
        case nil:
            if state.isQueuedOfflineCommand {
                WKInterfaceDevice.current().play(.click)
            }
        }
        #endif
    }
}
