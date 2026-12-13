import FamilyControls
import FocusCore
import Foundation
import Observation

/// Presentation state and intent handling for the Milestone 1 Screen Time proof of concept.
/// All decisions are delegated to `FocusBlockingCoordinator`; the view renders this object's state only.
@MainActor
@Observable
final class FocusPoCViewModel {
    // MARK: - Rendered state

    private(set) var state: FocusPoCState = .initial
    private(set) var isWorking = false
    private(set) var localError: FocusError?

    /// Bound to `familyActivityPicker(isPresented:selection:)`.
    var selection = FamilyActivitySelection()

    /// Saving happens when the picker closes, so a half-finished edit is never enforced.
    var isPickerPresented = false {
        didSet {
            if oldValue, !isPickerPresented {
                pendingCommit = Task { await commitSelection() }
            }
        }
    }

    let isRunningOnSimulator: Bool

    // MARK: - Dependencies

    @ObservationIgnored private let coordinator: FocusBlockingCoordinator
    @ObservationIgnored private let authorizer: any FamilyControlsAuthorizing
    @ObservationIgnored private let selectionStore: any FamilySelectionStoring
    @ObservationIgnored private var authorizationObserver: Task<Void, Never>?
    @ObservationIgnored private var pendingCommit: Task<Void, Never>?

    init(
        coordinator: FocusBlockingCoordinator,
        authorizer: any FamilyControlsAuthorizing,
        selectionStore: any FamilySelectionStoring,
        isRunningOnSimulator: Bool
    ) {
        self.coordinator = coordinator
        self.authorizer = authorizer
        self.selectionStore = selectionStore
        self.isRunningOnSimulator = isRunningOnSimulator
    }

    // MARK: - Derived presentation

    var authorizationState: AuthorizationState { state.authorizationState }
    var selectionSummary: LocalSelectionSummary { state.selectionSummary }
    var isBlockingActive: Bool { state.isBlockingActive }
    var blockingStartedAt: Date? { state.blockingStartedAt }
    var isAuthorized: Bool { state.authorizationState.isAuthorized }
    var hasSelection: Bool { !state.selectionSummary.isEmpty }

    var error: FocusError? { localError ?? state.lastError }
    var errorMessage: String? { error?.errorDescription }

    var canChooseApps: Bool { isAuthorized && !isWorking }
    var canStartBlocking: Bool { isAuthorized && hasSelection && !isBlockingActive && !isWorking }
    var canStopBlocking: Bool { isBlockingActive && !isWorking }

    /// Explains why Start Blocking is unavailable, or `nil` when it is available (or already active).
    var startBlockingHint: String? {
        if isBlockingActive { return nil }
        if !isAuthorized { return "Authorize Screen Time first." }
        if !hasSelection { return "Choose at least one app, category, or website first." }
        return nil
    }

    var authorizationTitle: String {
        switch state.authorizationState {
        case .notDetermined: "Not requested"
        case .approved: "Authorized"
        case .denied: "Not authorized"
        case .unavailable: "Unavailable"
        case .failed: "Failed"
        }
    }

    var storageDescription: String {
        switch state.selectionStorage {
        case .appGroup(let identifier)?:
            "App Group (\(identifier))"
        case .localFallback(let reason)?:
            "Local fallback: \(reason)"
        case nil:
            "Not resolved yet"
        }
    }

    var isUsingFallbackStorage: Bool {
        if case .localFallback? = state.selectionStorage { return true }
        return false
    }

    var lastReconciliationDescription: String {
        switch state.lastReconciliation {
        case .none: "No changes needed"
        case .reappliedShields: "Re-applied blocking after relaunch"
        case .clearedStaleShields: "Cleared blocking that was no longer intended"
        case .clearedAfterAuthorizationRevocation: "Cleared blocking after Screen Time access was removed"
        case .clearedBecauseSelectionEmpty: "Cleared blocking because nothing is selected"
        }
    }

    // MARK: - Lifecycle

    /// Reconciles persisted intent with live system state and ensures live authorization updates are observed.
    func onSceneBecameActive() async {
        startObservingAuthorization()
        let newState = await coordinator.refreshAndReconcile()
        state = newState
        await reloadSelectionFromStore()
    }

    func startObservingAuthorization() {
        guard authorizationObserver == nil else { return }
        let stream = authorizer.authorizationStateStream()
        let coordinator = coordinator
        authorizationObserver = Task { [weak self] in
            for await authorizationState in stream {
                let newState = await coordinator.handleAuthorizationStatusChanged(authorizationState)
                guard let self else { return }
                self.state = newState
            }
        }
    }

    func stopObservingAuthorization() {
        authorizationObserver?.cancel()
        authorizationObserver = nil
    }

    // MARK: - Intents

    func requestAuthorization() async {
        await perform { [coordinator] in await coordinator.requestAuthorization() }
    }

    func presentPicker() {
        guard canChooseApps else { return }
        isPickerPresented = true
    }

    /// Persists the picker's selection locally, then lets the coordinator reconcile shields.
    func commitSelection() async {
        isWorking = true
        defer { isWorking = false }
        do {
            let saved = try await selectionStore.saveSelection(selection)
            localError = nil
            state = await coordinator.handleSelectionDidChange(saved.summary)
        } catch {
            localError = Self.focusError(from: error)
        }
    }

    func clearSelection() async {
        selection = FamilyActivitySelection()
        await perform { [coordinator] in await coordinator.clearSelection() }
    }

    func startBlocking() async {
        await perform { [coordinator] in await coordinator.startBlocking() }
    }

    func stopBlocking() async {
        await perform { [coordinator] in await coordinator.stopBlocking() }
    }

    /// Test hook: waits for any save triggered by closing the picker.
    func waitForPendingSelectionCommit() async {
        await pendingCommit?.value
    }

    // MARK: - Private

    private func perform(_ action: @Sendable () async -> FocusPoCState) async {
        isWorking = true
        localError = nil
        defer { isWorking = false }
        state = await action()
    }

    private func reloadSelectionFromStore() async {
        guard !isPickerPresented else { return }
        do {
            selection = try await selectionStore.loadSelection()
        } catch {
            localError = Self.focusError(from: error)
        }
    }

    private static func focusError(from error: any Error) -> FocusError {
        (error as? FocusError) ?? .persistenceFailed(error.localizedDescription)
    }
}
