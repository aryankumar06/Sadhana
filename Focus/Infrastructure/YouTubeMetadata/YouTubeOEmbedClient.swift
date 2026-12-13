import FocusCore
import Foundation

/// Fetches public YouTube lecture metadata via `https://www.youtube.com/oembed` without an API key or HTML scraping.
struct YouTubeOEmbedClient: YouTubeMetadataFetching, Sendable {
    private struct OEmbedResponse: Decodable {
        let title: String?
        let authorName: String?
        let authorURL: String?
        let thumbnailURL: String?

        enum CodingKeys: String, CodingKey {
            case title
            case authorName = "author_name"
            case authorURL = "author_url"
            case thumbnailURL = "thumbnail_url"
        }
    }

    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func fetchMetadata(for rawURL: String) async throws -> YouTubeOEmbedMetadata {
        let parsed = try YouTubeURLParser.parse(rawURL)

        var request = URLRequest(url: parsed.oEmbedURL)
        request.httpMethod = "GET"
        request.timeoutInterval = 10
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw YouTubeMetadataError.networkError(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else {
            throw YouTubeMetadataError.networkError("Invalid HTTP response.")
        }

        switch http.statusCode {
        case 200:
            break
        case 429:
            throw YouTubeMetadataError.rateLimited
        case 400, 401, 403, 404:
            throw YouTubeMetadataError.unavailableVideo(statusCode: http.statusCode)
        default:
            throw YouTubeMetadataError.unavailableVideo(statusCode: http.statusCode)
        }

        let decoded: OEmbedResponse
        do {
            decoded = try JSONDecoder().decode(OEmbedResponse.self, from: data)
        } catch {
            throw YouTubeMetadataError.decodingFailed
        }

        let title = (decoded.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else {
            throw YouTubeMetadataError.decodingFailed
        }

        let validThumb = YouTubeURLParser.validatedThumbnailURL(decoded.thumbnailURL ?? "")?.absoluteString ?? ""
        return YouTubeOEmbedMetadata(
            videoID: parsed.videoID,
            canonicalURL: parsed.canonicalURL.absoluteString,
            title: title,
            channelName: (decoded.authorName ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            channelURL: (decoded.authorURL ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            thumbnailURL: validThumb
        )
    }
}
