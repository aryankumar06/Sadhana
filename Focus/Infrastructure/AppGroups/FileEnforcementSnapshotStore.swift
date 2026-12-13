import FocusCore
import Foundation

/// Stores the owner's enforcement intent as an atomically written JSON file on this device.
actor FileEnforcementSnapshotStore: EnforcementSnapshotStoring {
    static let fileName = "enforcement-snapshot.json"

    private let container: AppGroupContainer

    init(container: AppGroupContainer) {
        self.container = container
    }

    func loadSnapshot() async throws -> EnforcementSnapshot? {
        do {
            guard let data = try container.read(named: Self.fileName) else {
                return nil
            }
            return try Self.makeDecoder().decode(EnforcementSnapshot.self, from: data)
        } catch {
            throw FocusError.persistenceFailed("Could not read the enforcement snapshot (\(error.localizedDescription)).")
        }
    }

    func saveSnapshot(_ snapshot: EnforcementSnapshot) async throws -> StorageLocation {
        do {
            let data = try Self.makeEncoder().encode(snapshot)
            try container.write(data, named: Self.fileName)
            return container.storageLocation
        } catch {
            throw FocusError.persistenceFailed("Could not write the enforcement snapshot (\(error.localizedDescription)).")
        }
    }

    func clearSnapshot() async throws {
        do {
            try container.remove(named: Self.fileName)
        } catch {
            throw FocusError.persistenceFailed("Could not remove the enforcement snapshot (\(error.localizedDescription)).")
        }
    }

    static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        return decoder
    }
}
