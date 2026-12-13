import Foundation

/// Port for individual Screen Time authorization on the owner's iPhone.
/// Wraps Apple's FamilyControls authorization center as a technical dependency.
public protocol FamilyControlsAuthorizing: Sendable {
    func currentAuthorizationState() async -> AuthorizationState
    func requestIndividualAuthorization() async throws -> AuthorizationState
    func authorizationStateStream() -> AsyncStream<AuthorizationState>
}
