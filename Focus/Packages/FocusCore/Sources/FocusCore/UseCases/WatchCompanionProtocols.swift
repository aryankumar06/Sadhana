import Foundation

/// Transport implemented by the iPhone app to push authoritative state snapshots to the Watch.
public protocol WatchConnectivityPhoneTransport: Sendable {
    func pushApplicationContext(_ context: WatchCompanionContext) async
    func currentReachabilitySnapshot() async -> WatchReachabilitySnapshot
}

/// Transport implemented by the Watch app to deliver commands to the iPhone via WCSession.
public protocol WatchCompanionClientTransport: Sendable {
    func sendInteractiveCommand(_ command: WatchCommandRequest) async throws -> WatchCommandAcknowledgement
    func queueTransferCommand(_ command: WatchCommandRequest) async throws
    func currentReachabilitySnapshot() async -> WatchReachabilitySnapshot
}
