import FocusCore
import Foundation

/// Persists connected coding platform profiles locally on this device (`coding-profiles-v1.json`).
actor LocalCodingProfileStore: CodingProfileStoring {
    static let fileName = "coding-profiles-v1.json"

    private let container: AppGroupContainer

    init(container: AppGroupContainer = AppGroupContainer.resolve()) {
        self.container = container
    }

    func loadProfiles() async throws -> [CodingProfileDTO] {
        guard let data = try container.read(named: Self.fileName) else {
            return []
        }
        let decoded = try makeDecoder().decode([CodingProfileDTO].self, from: data)
        return sortedProfiles(decoded)
    }

    func saveProfile(_ profile: CodingProfileDTO) async throws -> [CodingProfileDTO] {
        var existing = (try? await loadProfiles()) ?? []
        if let idx = existing.firstIndex(where: { $0.platform == profile.platform }) {
            existing[idx] = profile
        } else {
            existing.append(profile)
        }
        let sorted = sortedProfiles(existing)
        let encoded = try makeEncoder().encode(sorted)
        try container.write(encoded, named: Self.fileName)
        return sorted
    }

    func deleteProfile(platform: CodingPlatform) async throws -> [CodingProfileDTO] {
        var existing = (try? await loadProfiles()) ?? []
        existing.removeAll { $0.platform == platform }
        let encoded = try makeEncoder().encode(existing)
        try container.write(encoded, named: Self.fileName)
        return existing
    }

    func clearAll() async throws {
        try container.remove(named: Self.fileName)
    }

    private func sortedProfiles(_ profiles: [CodingProfileDTO]) -> [CodingProfileDTO] {
        let order = Dictionary(uniqueKeysWithValues: CodingPlatform.allCases.enumerated().map { ($1, $0) })
        return profiles.sorted { (order[$0.platform] ?? 99) < (order[$1.platform] ?? 99) }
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
