import Combine
import FamilyControls
import FocusCore
import Foundation

/// Requests and observes the owner's **individual** Screen Time authorization on this iPhone.
///
/// Only `.individual` authorization is ever requested. All `AuthorizationCenter` access is confined to the main actor.
struct ScreenTimeAuthorizationService: FamilyControlsAuthorizing {
    init() {}

    func currentAuthorizationState() async -> AuthorizationState {
        await MainActor.run {
            Self.map(AuthorizationCenter.shared.authorizationStatus)
        }
    }

    func requestIndividualAuthorization() async throws -> AuthorizationState {
        do {
            return try await Self.performIndividualRequest()
        } catch {
            throw Self.map(error)
        }
    }

    /// Emits the current status immediately and every subsequent change, so live revocations from Settings
    /// reach the coordinator without waiting for a relaunch.
    func authorizationStateStream() -> AsyncStream<AuthorizationState> {
        AsyncStream { continuation in
            let task = Task { @MainActor in
                let statuses = AuthorizationCenter.shared.$authorizationStatus
                    .removeDuplicates()
                    .values
                for await status in statuses {
                    continuation.yield(Self.map(status))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    // MARK: - Private

    @MainActor
    private static func performIndividualRequest() async throws -> AuthorizationState {
        let center = AuthorizationCenter.shared
        try await center.requestAuthorization(for: .individual)
        return map(center.authorizationStatus)
    }

    static func map(_ status: AuthorizationStatus) -> AuthorizationState {
        if status == .notDetermined { return .notDetermined }
        if status == .denied { return .denied }
        if status == .approved { return .approved }
        // `.approvedWithDataAccess` (iOS 26.4+) still means individual authorization is granted.
        if #available(iOS 26.4, *), status == .approvedWithDataAccess { return .approved }
        return .failed(message: "Unrecognized Screen Time authorization status.")
    }

    static func map(_ error: any Error) -> FocusError {
        if let focusError = error as? FocusError {
            return focusError
        }
        guard let familyError = error as? FamilyControlsError else {
            return .authorizationFailed(error.localizedDescription)
        }
        if familyError == .authorizationCanceled {
            return .authorizationDenied
        }
        if #available(iOS 26.4, *), familyError == .unauthorized {
            return .authorizationDenied
        }
        if familyError == .restricted {
            return .authorizationUnavailable("Screen Time access is restricted by Content & Privacy Restrictions or device management.")
        }
        if familyError == .unavailable {
            return .authorizationUnavailable("Screen Time controls are not available on this device or Simulator.")
        }
        if familyError == .authenticationMethodUnavailable {
            return .authorizationUnavailable("Set a device passcode or Face ID / Touch ID, then try again.")
        }
        if familyError == .invalidAccountType {
            return .authorizationFailed("Sign in to iCloud on this iPhone, then try again.")
        }
        if familyError == .authorizationConflict {
            return .authorizationFailed("Another app already holds Screen Time authorization for this device.")
        }
        if familyError == .networkError {
            return .authorizationFailed("A network connection is required to approve Screen Time access.")
        }
        if familyError == .invalidArgument {
            return .authorizationFailed("Screen Time rejected the authorization request.")
        }
        return .authorizationFailed(familyError.localizedDescription)
    }
}
