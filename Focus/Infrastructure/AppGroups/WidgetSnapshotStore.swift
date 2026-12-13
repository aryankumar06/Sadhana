import FocusCore
import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

/// Stores the lightweight display-only `WidgetDisplaySnapshot` inside platform App Group storage.
/// Compiled safely in the main apps AND in read-only WidgetKit extensions (no SwiftData or CloudKit imports).
struct WidgetSnapshotStore: Sendable {
    static let fileName = "widget-display-snapshot.json"

    #if os(watchOS)
    static var defaultGroupIdentifier: String { AppGroupContainer.watchAppGroupIdentifier }
    #else
    static var defaultGroupIdentifier: String { AppGroupContainer.appGroupIdentifier }
    #endif

    let container: AppGroupContainer

    init(container: AppGroupContainer = AppGroupContainer.resolve(groupIdentifier: WidgetSnapshotStore.defaultGroupIdentifier)) {
        self.container = container
    }

    /// Reads the shared snapshot safely for WidgetKit timelines, falling back cleanly if missing or unreadable.
    func loadSnapshot(now: Date = Date()) -> WidgetDisplaySnapshot {
        do {
            guard let data = try container.read(named: Self.fileName) else {
                return .empty(at: now)
            }
            return try makeDecoder().decode(WidgetDisplaySnapshot.self, from: data)
        } catch {
            return .empty(at: now)
        }
    }

    @discardableResult
    func saveSnapshot(_ snapshot: WidgetDisplaySnapshot, reloadTimelines: Bool = true) throws -> StorageLocation {
        let data = try makeEncoder().encode(snapshot)
        try container.write(data, named: Self.fileName)
        if reloadTimelines {
            Self.reloadAllWidgetTimelines()
        }
        return container.storageLocation
    }

    @discardableResult
    func resetToEmpty(now: Date = Date(), reloadTimelines: Bool = true) throws -> StorageLocation {
        try saveSnapshot(.empty(at: now), reloadTimelines: reloadTimelines)
    }

    static func reloadAllWidgetTimelines() {
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    private func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    private func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
