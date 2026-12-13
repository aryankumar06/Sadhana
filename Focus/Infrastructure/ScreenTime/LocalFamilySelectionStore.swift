import FamilyControls
import FocusCore
import Foundation

/// Persists the owner's `FamilyActivitySelection` on this device only.
///
/// - The opaque tokens are stored as a property list (`selection.plist`); a privacy-preserving count summary is
///   stored beside it (`selection-summary.json`).
/// - Tokens and their descriptions are never logged and never leave the device (no CloudKit, no network).
actor LocalFamilySelectionStore: AppSelectionPersisting {
    static let selectionFileName = "selection.plist"
    static let summaryFileName = "selection-summary.json"

    private let container: AppGroupContainer
    private let clock: any FocusClock

    init(container: AppGroupContainer, clock: any FocusClock = SystemFocusClock()) {
        self.container = container
        self.clock = clock
    }

    // MARK: - AppSelectionPersisting

    func loadSelectionSummary() async throws -> (summary: LocalSelectionSummary, storage: StorageLocation) {
        let selection = try await loadSelection()
        let storedUpdatedAt = try? readStoredSummary()?.updatedAt
        let summary = Self.makeSummary(from: selection, updatedAt: storedUpdatedAt ?? .distantPast)
        return (summary, container.storageLocation)
    }

    func clearSelection() async throws {
        do {
            try container.remove(named: Self.selectionFileName)
            try container.remove(named: Self.summaryFileName)
        } catch {
            throw FocusError.persistenceFailed("Could not clear the saved selection (\(error.localizedDescription)).")
        }
    }

    // MARK: - iOS-specific API

    /// Returns the persisted selection, or an empty selection when nothing has been saved.
    func loadSelection() async throws -> FamilyActivitySelection {
        let data: Data?
        do {
            data = try container.read(named: Self.selectionFileName)
        } catch {
            throw FocusError.persistenceFailed("Could not read the saved selection (\(error.localizedDescription)).")
        }
        guard let data else {
            return FamilyActivitySelection()
        }
        do {
            return try PropertyListDecoder().decode(FamilyActivitySelection.self, from: data)
        } catch {
            // The error is intentionally summarized: decoding failures can mention token payloads.
            throw FocusError.persistenceFailed("The saved selection could not be decoded.")
        }
    }

    func saveSelection(
        _ selection: FamilyActivitySelection
    ) async throws -> (summary: LocalSelectionSummary, storage: StorageLocation) {
        let summary = Self.makeSummary(from: selection, updatedAt: clock.now)
        do {
            let encoder = PropertyListEncoder()
            encoder.outputFormat = .binary
            let selectionData = try encoder.encode(selection)
            let summaryData = try JSONEncoder().encode(summary)
            try container.write(selectionData, named: Self.selectionFileName)
            try container.write(summaryData, named: Self.summaryFileName)
        } catch {
            throw FocusError.persistenceFailed("Could not save the selection (\(error.localizedDescription)).")
        }
        return (summary, container.storageLocation)
    }

    // MARK: - Helpers

    private func readStoredSummary() throws -> LocalSelectionSummary? {
        guard let data = try container.read(named: Self.summaryFileName) else {
            return nil
        }
        return try JSONDecoder().decode(LocalSelectionSummary.self, from: data)
    }

    static func makeSummary(from selection: FamilyActivitySelection, updatedAt: Date) -> LocalSelectionSummary {
        LocalSelectionSummary(
            applicationCount: selection.applicationTokens.count,
            categoryCount: selection.categoryTokens.count,
            webDomainCount: selection.webDomainTokens.count,
            updatedAt: updatedAt
        )
    }
}
