import Foundation

/// Local storage backend backing device-specific selection and enforcement snapshots.
public enum StorageLocation: Sendable, Equatable, Codable {
    case appGroup(identifier: String)
    case localFallback(reason: String)
}
