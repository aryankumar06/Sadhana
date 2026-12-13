import Foundation

/// Supported developer & competitive programming profile platforms.
public enum CodingPlatform: String, Sendable, Equatable, Codable, CaseIterable, Identifiable {
    case github
    case leetcode
    case codeforces
    case codechef

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .github: "GitHub"
        case .leetcode: "LeetCode"
        case .codeforces: "Codeforces"
        case .codechef: "CodeChef"
        }
    }

    public var symbolName: String {
        switch self {
        case .github: "chevron.left.forwardslash.rectangle"
        case .leetcode: "curlybraces"
        case .codeforces: "chart.bar.xaxis"
        case .codechef: "flame.fill"
        }
    }

    /// True when the platform exposes a public unauthenticated JSON endpoint we query cleanly without HTML scraping.
    public var supportsLiveSync: Bool {
        switch self {
        case .github, .leetcode, .codeforces: true
        case .codechef: false
        }
    }

    public var syncCapabilityHint: String {
        switch self {
        case .github: "Syncs public repos & followers via GitHub API."
        case .leetcode: "Syncs solved E/M/H counts via LeetCode GraphQL."
        case .codeforces: "Syncs rating, max rating & rank via Codeforces API."
        case .codechef: "CodeChef has no public API without OAuth; save your handle & manual stats with 1-tap profile link."
        }
    }

    public func profileURL(for handle: String) -> URL? {
        let cleaned = Self.normalizedHandle(handle)
        guard !cleaned.isEmpty,
              let encoded = cleaned.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else {
            return nil
        }
        switch self {
        case .github:
            return URL(string: "https://github.com/\(encoded)")
        case .leetcode:
            return URL(string: "https://leetcode.com/u/\(encoded)/")
        case .codeforces:
            return URL(string: "https://codeforces.com/profile/\(encoded)")
        case .codechef:
            return URL(string: "https://www.codechef.com/users/\(encoded)")
        }
    }

    /// Extracts and validates a clean handle whether the user enters `octocat`, `@octocat`, or pastes a full profile URL.
    public static func extractHandle(from rawInput: String, platform: CodingPlatform) -> String? {
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let candidate: String
        if let url = URL(string: trimmed), let host = url.host?.lowercased(), host.contains(".") {
            let parts = url.pathComponents.filter { $0 != "/" && !$0.isEmpty }
            switch platform {
            case .github:
                candidate = parts.first ?? ""
            case .leetcode:
                if parts.first?.lowercased() == "u", parts.count >= 2 {
                    candidate = parts[1]
                } else {
                    candidate = parts.first ?? ""
                }
            case .codeforces:
                if parts.first?.lowercased() == "profile", parts.count >= 2 {
                    candidate = parts[1]
                } else {
                    candidate = parts.last ?? ""
                }
            case .codechef:
                if parts.first?.lowercased() == "users", parts.count >= 2 {
                    candidate = parts[1]
                } else {
                    candidate = parts.last ?? ""
                }
            }
        } else {
            candidate = trimmed
        }

        let cleaned = normalizedHandle(candidate)
        guard !cleaned.isEmpty,
              cleaned.count <= 64,
              cleaned.range(of: "^[A-Za-z0-9._-]+$", options: .regularExpression) != nil else {
            return nil
        }
        return cleaned
    }

    private static func normalizedHandle(_ raw: String) -> String {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("@") {
            value.removeFirst()
        }
        if value.hasSuffix("/") {
            value.removeLast()
        }
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Locally persisted developer / competitive programming profile and latest fetched or manually entered snapshot.
public struct CodingProfileDTO: Sendable, Equatable, Codable, Identifiable {
    public var id: CodingPlatform { platform }
    public let platform: CodingPlatform
    public var handle: String
    public var displayName: String?

    // Real fetched or user-entered metrics (never fabricated)
    public var totalSolved: Int?
    public var easySolved: Int?
    public var mediumSolved: Int?
    public var hardSolved: Int?
    public var rating: Int?
    public var maxRating: Int?
    public var rankLabel: String?
    public var publicRepos: Int?
    public var followers: Int?

    public var lastSyncedAt: Date?
    public var lastErrorMessage: String?
    public var updatedAt: Date

    public init(
        platform: CodingPlatform,
        handle: String,
        displayName: String? = nil,
        totalSolved: Int? = nil,
        easySolved: Int? = nil,
        mediumSolved: Int? = nil,
        hardSolved: Int? = nil,
        rating: Int? = nil,
        maxRating: Int? = nil,
        rankLabel: String? = nil,
        publicRepos: Int? = nil,
        followers: Int? = nil,
        lastSyncedAt: Date? = nil,
        lastErrorMessage: String? = nil,
        updatedAt: Date = Date()
    ) {
        self.platform = platform
        self.handle = handle
        self.displayName = displayName
        self.totalSolved = totalSolved
        self.easySolved = easySolved
        self.mediumSolved = mediumSolved
        self.hardSolved = hardSolved
        self.rating = rating
        self.maxRating = maxRating
        self.rankLabel = rankLabel
        self.publicRepos = publicRepos
        self.followers = followers
        self.lastSyncedAt = lastSyncedAt
        self.lastErrorMessage = lastErrorMessage
        self.updatedAt = updatedAt
    }

    public var profileURL: URL? {
        platform.profileURL(for: handle)
    }

    public var primarySummaryText: String {
        switch platform {
        case .github:
            if let repos = publicRepos {
                let followersSuffix = followers.map { " · \($0) followers" } ?? ""
                return "\(repos) repos\(followersSuffix)"
            }
            return "@\(handle)"
        case .leetcode:
            if let total = totalSolved {
                return "\(total) solved"
            }
            return "@\(handle)"
        case .codeforces:
            if let rating {
                let rankSuffix = rankLabel.map { " · \($0.capitalized)" } ?? ""
                return "\(rating)\(rankSuffix)"
            }
            return handle
        case .codechef:
            if let rating {
                let rankSuffix = rankLabel.map { " · \($0)" } ?? ""
                return "\(rating)\(rankSuffix)"
            }
            return handle
        }
    }

    public var secondarySummaryText: String? {
        switch platform {
        case .github:
            return displayName?.isEmpty == false ? displayName : "@\(handle)"
        case .leetcode:
            if let e = easySolved, let m = mediumSolved, let h = hardSolved {
                return "E \(e) · M \(m) · H \(h)"
            }
            return rankLabel
        case .codeforces:
            if let maxRating {
                return "Max rating \(maxRating)"
            }
            return nil
        case .codechef:
            if let total = totalSolved {
                return "\(total) solved · Manual"
            }
            return "Open live profile"
        }
    }
}

public enum CodingProfileError: Error, LocalizedError, Sendable, Equatable {
    case invalidHandle(platform: CodingPlatform)
    case profileNotFound(platform: CodingPlatform, handle: String)
    case rateLimited(platform: CodingPlatform)
    case networkFailure(String)
    case invalidResponse(platform: CodingPlatform)
    case manualOnly(platform: CodingPlatform)

    public var errorDescription: String? {
        switch self {
        case let .invalidHandle(platform):
            "Enter a valid \(platform.displayName) username or profile URL."
        case let .profileNotFound(platform, handle):
            "No public \(platform.displayName) profile found for '\(handle)'."
        case let .rateLimited(platform):
            "\(platform.displayName) rate-limited the request. Your handle is saved; try refreshing shortly."
        case let .networkFailure(detail):
            "Could not reach platform right now (\(detail)). Saved profile remains usable offline."
        case let .invalidResponse(platform):
            "Received an unexpected response from \(platform.displayName)."
        case let .manualOnly(platform):
            "\(platform.displayName) has no public unauthenticated API. Enter your current stats manually or open your profile."
        }
    }
}

public protocol CodingProfileFetching: Sendable {
    func fetchProfile(platform: CodingPlatform, handle: String, now: Date) async throws -> CodingProfileDTO
}

public protocol CodingProfileStoring: Sendable {
    func loadProfiles() async throws -> [CodingProfileDTO]
    func saveProfile(_ profile: CodingProfileDTO) async throws -> [CodingProfileDTO]
    func deleteProfile(platform: CodingPlatform) async throws -> [CodingProfileDTO]
}
