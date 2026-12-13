import Foundation

/// Provides a stable, random, non-hardware per-install device identifier used solely as a conflict tie-breaker.
enum OriginDeviceIdentifier {
    private static let userDefaultsKey = "focus.originDeviceID"

    static func current(defaults: UserDefaults = .standard) -> String {
        if let existing = defaults.string(forKey: userDefaultsKey), !existing.isEmpty {
            return existing
        }
        let generated = UUID().uuidString
        defaults.set(generated, forKey: userDefaultsKey)
        return generated
    }
}
