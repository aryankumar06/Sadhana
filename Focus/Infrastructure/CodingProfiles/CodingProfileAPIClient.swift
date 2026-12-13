import FocusCore
import Foundation

/// Fetches public profile statistics from official/public JSON endpoints without brittle HTML scraping:
/// - GitHub REST API (`api.github.com/users/...`)
/// - LeetCode GraphQL (`leetcode.com/graphql`)
/// - Codeforces Public API (`codeforces.com/api/user.info`)
/// - CodeChef reports `.manualOnly` (no official unauthenticated JSON API without OAuth).
actor CodingProfileAPIClient: CodingProfileFetching {
    typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    private let transport: Transport

    init(session: URLSession = .shared) {
        self.transport = { request in
            try await session.data(for: request)
        }
    }

    init(transport: @escaping Transport) {
        self.transport = transport
    }

    func fetchProfile(platform: CodingPlatform, handle rawInput: String, now: Date) async throws -> CodingProfileDTO {
        guard let handle = CodingPlatform.extractHandle(from: rawInput, platform: platform) else {
            throw CodingProfileError.invalidHandle(platform: platform)
        }

        switch platform {
        case .github:
            return try await fetchGitHubProfile(handle: handle, now: now)
        case .leetcode:
            return try await fetchLeetCodeProfile(handle: handle, now: now)
        case .codeforces:
            return try await fetchCodeforcesProfile(handle: handle, now: now)
        case .codechef:
            throw CodingProfileError.manualOnly(platform: .codechef)
        }
    }

    // MARK: - GitHub

    private func fetchGitHubProfile(handle: String, now: Date) async throws -> CodingProfileDTO {
        guard let encoded = handle.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let url = URL(string: "https://api.github.com/users/\(encoded)") else {
            throw CodingProfileError.invalidHandle(platform: .github)
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("FocusStudyOS", forHTTPHeaderField: "User-Agent")

        let (data, http) = try await perform(request, platform: .github)
        if http.statusCode == 404 {
            throw CodingProfileError.profileNotFound(platform: .github, handle: handle)
        }
        if http.statusCode == 403 || http.statusCode == 429 {
            throw CodingProfileError.rateLimited(platform: .github)
        }
        guard (200...299).contains(http.statusCode) else {
            throw CodingProfileError.invalidResponse(platform: .github)
        }

        struct Response: Decodable {
            let login: String
            let name: String?
            let public_repos: Int?
            let followers: Int?
        }

        guard let decoded = try? JSONDecoder().decode(Response.self, from: data) else {
            throw CodingProfileError.invalidResponse(platform: .github)
        }

        return CodingProfileDTO(
            platform: .github,
            handle: decoded.login,
            displayName: decoded.name,
            publicRepos: decoded.public_repos,
            followers: decoded.followers,
            lastSyncedAt: now,
            lastErrorMessage: nil,
            updatedAt: now
        )
    }

    // MARK: - Codeforces

    private func fetchCodeforcesProfile(handle: String, now: Date) async throws -> CodingProfileDTO {
        var components = URLComponents(string: "https://codeforces.com/api/user.info")
        components?.queryItems = [URLQueryItem(name: "handles", value: handle)]
        guard let url = components?.url else {
            throw CodingProfileError.invalidHandle(platform: .codeforces)
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 10

        let (data, http) = try await perform(request, platform: .codeforces)
        if http.statusCode == 400 {
            throw CodingProfileError.profileNotFound(platform: .codeforces, handle: handle)
        }
        if http.statusCode == 429 || http.statusCode == 503 {
            throw CodingProfileError.rateLimited(platform: .codeforces)
        }

        struct Response: Decodable {
            let status: String
            let comment: String?
            let result: [User]?

            struct User: Decodable {
                let handle: String
                let firstName: String?
                let lastName: String?
                let rating: Int?
                let maxRating: Int?
                let rank: String?
                let maxRank: String?
            }
        }

        guard let decoded = try? JSONDecoder().decode(Response.self, from: data) else {
            throw CodingProfileError.invalidResponse(platform: .codeforces)
        }
        if decoded.status != "OK" {
            if let comment = decoded.comment?.lowercased(), comment.contains("not found") {
                throw CodingProfileError.profileNotFound(platform: .codeforces, handle: handle)
            }
            throw CodingProfileError.invalidResponse(platform: .codeforces)
        }
        guard let user = decoded.result?.first else {
            throw CodingProfileError.profileNotFound(platform: .codeforces, handle: handle)
        }

        let fullName = [user.firstName, user.lastName]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")

        return CodingProfileDTO(
            platform: .codeforces,
            handle: user.handle,
            displayName: fullName.isEmpty ? nil : fullName,
            rating: user.rating,
            maxRating: user.maxRating,
            rankLabel: user.rank ?? user.maxRank,
            lastSyncedAt: now,
            lastErrorMessage: nil,
            updatedAt: now
        )
    }

    // MARK: - LeetCode GraphQL

    private func fetchLeetCodeProfile(handle: String, now: Date) async throws -> CodingProfileDTO {
        guard let url = URL(string: "https://leetcode.com/graphql") else {
            throw CodingProfileError.invalidHandle(platform: .leetcode)
        }

        let query = """
        query getUserProfile($username: String!) {
          matchedUser(username: $username) {
            username
            profile {
              realName
              ranking
            }
            submitStatsGlobal {
              acSubmissionNum {
                difficulty
                count
              }
            }
          }
        }
        """

        struct GraphQLPayload: Encodable {
            let query: String
            let variables: [String: String]
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 12
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("https://leetcode.com", forHTTPHeaderField: "Referer")
        request.httpBody = try JSONEncoder().encode(
            GraphQLPayload(query: query, variables: ["username": handle])
        )

        let (data, http) = try await perform(request, platform: .leetcode)
        if http.statusCode == 403 || http.statusCode == 429 {
            throw CodingProfileError.rateLimited(platform: .leetcode)
        }
        guard (200...299).contains(http.statusCode) else {
            throw CodingProfileError.invalidResponse(platform: .leetcode)
        }

        struct Response: Decodable {
            let data: DataNode?

            struct DataNode: Decodable {
                let matchedUser: MatchedUser?
            }

            struct MatchedUser: Decodable {
                let username: String
                let profile: ProfileInfo?
                let submitStatsGlobal: SubmitStats?
            }

            struct ProfileInfo: Decodable {
                let realName: String?
                let ranking: Int?
            }

            struct SubmitStats: Decodable {
                let acSubmissionNum: [DifficultyCount]
            }

            struct DifficultyCount: Decodable {
                let difficulty: String
                let count: Int
            }
        }

        guard let decoded = try? JSONDecoder().decode(Response.self, from: data),
              let dataNode = decoded.data else {
            throw CodingProfileError.invalidResponse(platform: .leetcode)
        }

        guard let user = dataNode.matchedUser else {
            throw CodingProfileError.profileNotFound(platform: .leetcode, handle: handle)
        }

        let counts = Dictionary(
            uniqueKeysWithValues: (user.submitStatsGlobal?.acSubmissionNum ?? [])
                .map { ($0.difficulty.lowercased(), $0.count) }
        )

        let rankLabel = user.profile?.ranking.map { "Rank #\($0)" }

        return CodingProfileDTO(
            platform: .leetcode,
            handle: user.username,
            displayName: user.profile?.realName,
            totalSolved: counts["all"],
            easySolved: counts["easy"],
            mediumSolved: counts["medium"],
            hardSolved: counts["hard"],
            rankLabel: rankLabel,
            lastSyncedAt: now,
            lastErrorMessage: nil,
            updatedAt: now
        )
    }

    // MARK: - Transport Helper

    private func perform(_ request: URLRequest, platform: CodingPlatform) async throws -> (Data, HTTPURLResponse) {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await transport(request)
        } catch {
            throw CodingProfileError.networkFailure(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else {
            throw CodingProfileError.invalidResponse(platform: platform)
        }
        return (data, http)
    }
}
