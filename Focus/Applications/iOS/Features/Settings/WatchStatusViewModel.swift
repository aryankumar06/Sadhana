import FocusCore
import Foundation
import Observation

/// Exposes Apple Watch connectivity state and manual sync action to Settings and status UI.
@MainActor
@Observable
final class WatchStatusViewModel {
    private(set) var reachability: WatchReachabilitySnapshot = .unsupported
    private(set) var lastPushedContext: WatchCompanionContext?
    private(set) var isPushing = false

    @ObservationIgnored private let authority: WatchCommandAuthorityCoordinator
    @ObservationIgnored private let transport: any WatchConnectivityPhoneTransport

    init(
        authority: WatchCommandAuthorityCoordinator,
        transport: any WatchConnectivityPhoneTransport
    ) {
        self.authority = authority
        self.transport = transport
    }

    func refresh() async {
        reachability = await transport.currentReachabilitySnapshot()
    }

    func pushContextNow() async {
        isPushing = true
        defer { isPushing = false }
        lastPushedContext = await authority.publishLatestContext()
        reachability = await transport.currentReachabilitySnapshot()
    }
}
