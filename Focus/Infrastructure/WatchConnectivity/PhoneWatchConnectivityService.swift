import FocusCore
import Foundation
@preconcurrency import WatchConnectivity

/// Box used to hop Objective-C reply closures from WatchConnectivity's delegate queue cleanly under Swift 6.
private struct WatchReplyHandlerBox: @unchecked Sendable {
    let reply: ([String: Any]) -> Void
}

/// Bridge between Apple WatchConnectivity (`WCSessionDelegate`) on iPhone and `WatchCommandAuthorityCoordinator`.
/// Only runs on iPhone; Watch never communicates directly with CloudKit or ManagedSettings.
actor PhoneWatchConnectivityService: WatchConnectivityPhoneTransport {
    private let authority: WatchCommandAuthorityCoordinator
    private var onRemoteMutation: (@Sendable () async -> Void)?
    private var delegateBridge: DelegateBridge?
    private var isActivated = false

    private var lastContextSyncedAt: Date?
    private var lastCommandProcessedAt: Date?
    private var lastStatusMessage: String?

    init(
        authority: WatchCommandAuthorityCoordinator,
        onRemoteMutation: (@Sendable () async -> Void)? = nil
    ) {
        self.authority = authority
        self.onRemoteMutation = onRemoteMutation
    }

    func setOnRemoteMutation(_ handler: @escaping @Sendable () async -> Void) {
        self.onRemoteMutation = handler
    }

    func activate() {
        guard !isActivated else { return }
        isActivated = true
        guard WCSession.isSupported() else {
            lastStatusMessage = "WatchConnectivity unsupported on this device."
            return
        }
        let bridge = DelegateBridge(owner: self)
        self.delegateBridge = bridge
        let session = WCSession.default
        session.delegate = bridge
        session.activate()
    }

    func pushApplicationContext(_ context: WatchCompanionContext) async {
        guard isActivated, WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else {
            return
        }
        do {
            let encoded = try WatchConnectivityCodec.encode(context)
            try session.updateApplicationContext([
                WatchCompanionContext.applicationContextKey: encoded
            ])
            lastContextSyncedAt = Date()
            lastStatusMessage = nil
        } catch {
            lastStatusMessage = "Could not push Watch state: \(error.localizedDescription)"
        }
    }

    func currentReachabilitySnapshot() async -> WatchReachabilitySnapshot {
        guard WCSession.isSupported() else {
            return .unsupported
        }
        let session = WCSession.default
        let stateLabel: String = switch session.activationState {
        case .notActivated: "Not Activated"
        case .inactive: "Inactive"
        case .activated: "Activated"
        @unknown default: "Unknown"
        }
        return WatchReachabilitySnapshot(
            isSupported: true,
            isPaired: session.isPaired,
            isWatchAppInstalled: session.isWatchAppInstalled,
            isReachable: session.isReachable,
            activationStateLabel: stateLabel,
            lastContextSyncedAt: lastContextSyncedAt,
            lastCommandProcessedAt: lastCommandProcessedAt,
            lastStatusMessage: lastStatusMessage
        )
    }

    fileprivate func handleActivationCompleted(errorMessage: String?) async {
        if let errorMessage {
            lastStatusMessage = errorMessage
            return
        }
        _ = await authority.publishLatestContext()
    }

    fileprivate func handleIncomingCommandData(_ data: Data?) async -> Data? {
        guard let data else {
            return nil
        }
        do {
            let request = try WatchConnectivityCodec.decode(WatchCommandRequest.self, from: data)
            let ack = await authority.handleCommand(request)
            lastCommandProcessedAt = ack.processedAt
            lastStatusMessage = ack.message
            if ack.status == .accepted && request.action != .requestSync {
                await onRemoteMutation?()
            }
            return try WatchConnectivityCodec.encode(ack)
        } catch {
            lastStatusMessage = "Malformed Watch command: \(error.localizedDescription)"
            return nil
        }
    }

    /// Separate NSObject delegate bridging ObjC WCSession callbacks safely to our Swift actor.
    private final class DelegateBridge: NSObject, WCSessionDelegate, @unchecked Sendable {
        weak var owner: PhoneWatchConnectivityService?

        init(owner: PhoneWatchConnectivityService) {
            self.owner = owner
            super.init()
        }

        func session(
            _ session: WCSession,
            activationDidCompleteWith activationState: WCSessionActivationState,
            error: (any Error)?
        ) {
            let owner = self.owner
            let errorMessage = error?.localizedDescription
            Task {
                await owner?.handleActivationCompleted(errorMessage: errorMessage)
            }
        }

        func sessionDidBecomeInactive(_ session: WCSession) {}

        func sessionDidDeactivate(_ session: WCSession) {
            session.activate()
        }

        func sessionReachabilityDidChange(_ session: WCSession) {
            guard session.isReachable else { return }
            let owner = self.owner
            Task {
                await owner?.handleActivationCompleted(errorMessage: nil)
            }
        }

        func session(
            _ session: WCSession,
            didReceiveMessage message: [String: Any],
            replyHandler: @escaping ([String: Any]) -> Void
        ) {
            let data = message[WatchCommandRequest.messagePayloadKey] as? Data
            let box = WatchReplyHandlerBox(reply: replyHandler)
            let owner = self.owner
            Task {
                if let ackData = await owner?.handleIncomingCommandData(data) {
                    box.reply([WatchCommandAcknowledgement.messagePayloadKey: ackData])
                } else {
                    box.reply([:])
                }
            }
        }

        func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
            let data = userInfo[WatchCommandRequest.messagePayloadKey] as? Data
            let owner = self.owner
            Task {
                _ = await owner?.handleIncomingCommandData(data)
            }
        }
    }
}
