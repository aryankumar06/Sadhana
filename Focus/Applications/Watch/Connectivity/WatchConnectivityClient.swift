import FocusCore
import Foundation
@preconcurrency import WatchConnectivity

/// Box used to pass WatchConnectivity reply closures across Sendable boundaries under Swift 6.
private struct WatchClientReplyBox: @unchecked Sendable {
    let resume: (Result<Data, any Error>) -> Void
}

/// Watch-side WatchConnectivity transport communicating strictly with the iPhone authority.
actor WatchConnectivityClient: WatchCompanionClientTransport {
    private static var watchGroupIdentifier: String { AppGroupContainer.watchAppGroupIdentifier }
    private static let cachedContextDefaultsKey = "focus.watch.lastAuthoritativeContext"

    private var onContextReceived: (@Sendable (WatchCompanionContext) async -> Void)?
    private var delegateBridge: DelegateBridge?
    private var isActivated = false

    private var lastContextReceivedAt: Date?
    private var lastStatusMessage: String?

    init(onContextReceived: (@Sendable (WatchCompanionContext) async -> Void)? = nil) {
        self.onContextReceived = onContextReceived
    }

    func setOnContextReceived(_ handler: @escaping @Sendable (WatchCompanionContext) async -> Void) {
        self.onContextReceived = handler
    }

    func activate() {
        if let cached = loadCachedContext() {
            lastContextReceivedAt = cached.generatedAt
            let callback = onContextReceived
            Task {
                await callback?(cached)
            }
        }

        guard !isActivated else { return }
        isActivated = true
        guard WCSession.isSupported() else {
            lastStatusMessage = "WatchConnectivity unsupported."
            return
        }
        let bridge = DelegateBridge(owner: self)
        self.delegateBridge = bridge
        let session = WCSession.default
        session.delegate = bridge
        session.activate()

        if let data = session.receivedApplicationContext[WatchCompanionContext.applicationContextKey] as? Data,
           let context = try? WatchConnectivityCodec.decode(WatchCompanionContext.self, from: data) {
            cacheContext(context)
            lastContextReceivedAt = context.generatedAt
            let callback = onContextReceived
            Task {
                await callback?(context)
            }
        }
    }

    func sendInteractiveCommand(_ command: WatchCommandRequest) async throws -> WatchCommandAcknowledgement {
        guard WCSession.isSupported() else {
            throw NSError(domain: "FocusWatch", code: 100, userInfo: [NSLocalizedDescriptionKey: "WatchConnectivity unavailable."])
        }
        let session = WCSession.default
        guard session.isReachable else {
            throw NSError(domain: "FocusWatch", code: 101, userInfo: [NSLocalizedDescriptionKey: "iPhone is currently unreachable."])
        }
        let payload = try WatchConnectivityCodec.encode(command)
        let message: [String: Any] = [WatchCommandRequest.messagePayloadKey: payload]

        let ackData: Data = try await withCheckedThrowingContinuation { continuation in
            let box = WatchClientReplyBox { result in
                continuation.resume(with: result)
            }
            session.sendMessage(
                message,
                replyHandler: { reply in
                    if let ackData = reply[WatchCommandAcknowledgement.messagePayloadKey] as? Data {
                        box.resume(.success(ackData))
                    } else {
                        box.resume(
                            .failure(
                                NSError(
                                    domain: "FocusWatch",
                                    code: 102,
                                    userInfo: [NSLocalizedDescriptionKey: "Invalid acknowledgement payload from iPhone."]
                                )
                            )
                        )
                    }
                },
                errorHandler: { error in
                    box.resume(.failure(error))
                }
            )
        }
        let ack = try WatchConnectivityCodec.decode(WatchCommandAcknowledgement.self, from: ackData)
        cacheContext(ack.context)
        lastContextReceivedAt = ack.context.generatedAt
        lastStatusMessage = ack.message
        return ack
    }

    func queueTransferCommand(_ command: WatchCommandRequest) async throws {
        guard WCSession.isSupported() else {
            throw NSError(domain: "FocusWatch", code: 103, userInfo: [NSLocalizedDescriptionKey: "WatchConnectivity unavailable."])
        }
        let payload = try WatchConnectivityCodec.encode(command)
        WCSession.default.transferUserInfo([WatchCommandRequest.messagePayloadKey: payload])
        lastStatusMessage = "Queued command for iPhone."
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
            isPaired: true,
            isWatchAppInstalled: true,
            isReachable: session.isReachable,
            activationStateLabel: stateLabel,
            lastContextSyncedAt: lastContextReceivedAt,
            lastCommandProcessedAt: nil,
            lastStatusMessage: lastStatusMessage
        )
    }

    fileprivate func handleIncomingApplicationContextData(_ data: Data?) async {
        guard let data,
              let decoded = try? WatchConnectivityCodec.decode(WatchCompanionContext.self, from: data) else {
            return
        }
        cacheContext(decoded)
        lastContextReceivedAt = decoded.generatedAt
        lastStatusMessage = decoded.lastErrorMessage
        await onContextReceived?(decoded)
    }

    private func sharedDefaults() -> UserDefaults {
        UserDefaults(suiteName: Self.watchGroupIdentifier) ?? .standard
    }

    private func cacheContext(_ context: WatchCompanionContext) {
        if let data = try? WatchConnectivityCodec.encode(context) {
            sharedDefaults().set(data, forKey: Self.cachedContextDefaultsKey)
        }
        let widgetSnapshot = WidgetDisplaySnapshot.fromWatchContext(context)
        _ = try? WidgetSnapshotStore().saveSnapshot(widgetSnapshot, reloadTimelines: true)
    }

    private func loadCachedContext() -> WatchCompanionContext? {
        guard let data = sharedDefaults().data(forKey: Self.cachedContextDefaultsKey) else {
            return nil
        }
        return try? WatchConnectivityCodec.decode(WatchCompanionContext.self, from: data)
    }

    private final class DelegateBridge: NSObject, WCSessionDelegate, @unchecked Sendable {
        weak var owner: WatchConnectivityClient?

        init(owner: WatchConnectivityClient) {
            self.owner = owner
            super.init()
        }

        func session(
            _ session: WCSession,
            activationDidCompleteWith activationState: WCSessionActivationState,
            error: (any Error)?
        ) {
            let data = session.receivedApplicationContext[WatchCompanionContext.applicationContextKey] as? Data
            let owner = self.owner
            Task {
                await owner?.handleIncomingApplicationContextData(data)
            }
        }

        func sessionReachabilityDidChange(_ session: WCSession) {}

        func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
            let data = applicationContext[WatchCompanionContext.applicationContextKey] as? Data
            let owner = self.owner
            Task {
                await owner?.handleIncomingApplicationContextData(data)
            }
        }
    }
}
