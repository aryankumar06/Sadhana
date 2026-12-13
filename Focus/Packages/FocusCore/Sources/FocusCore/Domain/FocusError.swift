import Foundation

/// Explicit domain errors surfaced by Focus authorization, persistence, and enforcement flows.
public enum FocusError: Error, Sendable, Equatable, LocalizedError {
    case authorizationDenied
    case authorizationRevoked
    case authorizationUnavailable(String)
    case authorizationFailed(String)
    case emptyAppSelection
    case persistenceFailed(String)
    case enforcementFailed(String)

    public var errorDescription: String? {
        switch self {
        case .authorizationDenied:
            return "Individual Screen Time authorization was denied. Approve access in Settings to block selected apps."
        case .authorizationRevoked:
            return "Individual Screen Time authorization was revoked. Active app blocking has been cleared."
        case let .authorizationUnavailable(reason):
            return "Screen Time authorization is unavailable on this device: \(reason)"
        case let .authorizationFailed(message):
            return "Screen Time authorization failed: \(message)"
        case .emptyAppSelection:
            return "Select at least one app, category, or website before starting Focus blocking."
        case let .persistenceFailed(message):
            return "Failed to access local Focus storage: \(message)"
        case let .enforcementFailed(message):
            return "Failed to update app blocking restrictions: \(message)"
        }
    }
}
