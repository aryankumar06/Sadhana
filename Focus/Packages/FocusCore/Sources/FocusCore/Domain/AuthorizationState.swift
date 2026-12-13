import Foundation

/// Personal individual Screen Time authorization state on the owner's iPhone.
public enum AuthorizationState: Sendable, Equatable, Codable {
    case notDetermined
    case approved
    case denied
    case unavailable(reason: String)
    case failed(message: String)

    public var isAuthorized: Bool {
        if case .approved = self {
            return true
        }
        return false
    }
}
