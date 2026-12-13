import Foundation

/// Validated components parsed from a YouTube URL.
public struct ParsedYouTubeURL: Sendable, Equatable {
    public let videoID: String
    public let canonicalURL: URL
    public let oEmbedURL: URL
    public let initialTimestampSeconds: Int?

    public init(
        videoID: String,
        canonicalURL: URL,
        oEmbedURL: URL,
        initialTimestampSeconds: Int?
    ) {
        self.videoID = videoID
        self.canonicalURL = canonicalURL
        self.oEmbedURL = oEmbedURL
        self.initialTimestampSeconds = initialTimestampSeconds
    }
}

/// Strictly validates YouTube hosts and extracts 11-character video IDs without making any network requests.
public enum YouTubeURLParser {
    public static let allowedHosts: Set<String> = [
        "youtube.com",
        "www.youtube.com",
        "m.youtube.com",
        "music.youtube.com",
        "youtu.be",
    ]

    public static let allowedThumbnailHosts: Set<String> = [
        "i.ytimg.com",
        "img.youtube.com",
        "yt3.ggpht.com",
    ]

    public static func parse(_ rawInput: String) throws -> ParsedYouTubeURL {
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              let host = components.host?.lowercased(),
              !host.isEmpty else {
            throw YouTubeMetadataError.invalidURL
        }

        guard allowedHosts.contains(host) else {
            throw YouTubeMetadataError.unsupportedHost
        }

        guard let videoID = extractVideoID(host: host, components: components),
              isValidVideoID(videoID) else {
            throw YouTubeMetadataError.invalidURL
        }

        let canonicalString = "https://www.youtube.com/watch?v=\(videoID)"
        guard let canonicalURL = URL(string: canonicalString) else {
            throw YouTubeMetadataError.invalidURL
        }

        var oEmbedComponents = URLComponents()
        oEmbedComponents.scheme = "https"
        oEmbedComponents.host = "www.youtube.com"
        oEmbedComponents.path = "/oembed"
        oEmbedComponents.queryItems = [
            URLQueryItem(name: "url", value: canonicalString),
            URLQueryItem(name: "format", value: "json"),
        ]
        guard let oEmbedURL = oEmbedComponents.url else {
            throw YouTubeMetadataError.invalidURL
        }

        let timestamp = extractTimestampSeconds(from: components.queryItems)
        return ParsedYouTubeURL(
            videoID: videoID,
            canonicalURL: canonicalURL,
            oEmbedURL: oEmbedURL,
            initialTimestampSeconds: timestamp
        )
    }

    public static func isValidVideoID(_ candidate: String) -> Bool {
        guard candidate.count == 11 else { return false }
        return candidate.unicodeScalars.allSatisfy { scalar in
            let v = scalar.value
            return (65...90).contains(v) // A-Z
                || (97...122).contains(v) // a-z
                || (48...57).contains(v) // 0-9
                || v == 95 // _
                || v == 45 // -
        }
    }

    /// Reconstructs a safe `https` resume URL at `positionSeconds`, or falls back to the validated `originalURL`.
    public static func resumeURL(videoID: String, originalURL: String, positionSeconds: Int) -> URL? {
        let clampedPosition = max(0, positionSeconds)
        if isValidVideoID(videoID) {
            var components = URLComponents()
            components.scheme = "https"
            components.host = "www.youtube.com"
            components.path = "/watch"
            var items = [URLQueryItem(name: "v", value: videoID)]
            if clampedPosition > 0 {
                items.append(URLQueryItem(name: "t", value: "\(clampedPosition)s"))
            }
            components.queryItems = items
            return components.url
        }

        guard let fallback = URL(string: originalURL.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = fallback.scheme?.lowercased(),
              scheme == "https" || scheme == "http" else {
            return nil
        }
        return fallback
    }

    /// Validates an `https` thumbnail URL before attempting any cache fetch.
    public static func validatedThumbnailURL(_ rawURL: String) -> URL? {
        guard let url = URL(string: rawURL.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased(),
              allowedThumbnailHosts.contains(host) else {
            return nil
        }
        return url
    }

    // MARK: - Private

    private static func extractVideoID(host: String, components: URLComponents) -> String? {
        let pathSegments = components.path
            .split(separator: "/", omittingEmptySubsequences: true)
            .map(String.init)

        if host == "youtu.be" {
            return pathSegments.first
        }

        if let first = pathSegments.first {
            switch first {
            case "watch":
                return components.queryItems?.first(where: { $0.name == "v" })?.value
            case "shorts", "live", "embed":
                return pathSegments.count >= 2 ? pathSegments[1] : nil
            default:
                break
            }
        }

        if pathSegments.isEmpty {
            return components.queryItems?.first(where: { $0.name == "v" })?.value
        }

        return nil
    }

    private static func extractTimestampSeconds(from queryItems: [URLQueryItem]?) -> Int? {
        guard let raw = queryItems?.first(where: { $0.name == "t" || $0.name == "start" })?.value?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            return nil
        }
        if let direct = Int(raw), direct >= 0 {
            return direct
        }
        return parseHMSNotation(raw)
    }

    private static func parseHMSNotation(_ token: String) -> Int? {
        let lower = token.lowercased()
        if lower.hasSuffix("s"), let seconds = Int(lower.dropLast()), seconds >= 0 {
            return seconds
        }
        var total = 0
        var digits = ""
        var parsedAny = false
        for char in lower {
            if char.isNumber {
                digits.append(char)
                continue
            }
            guard let value = Int(digits), value >= 0 else { return nil }
            digits = ""
            switch char {
            case "h":
                total += value * 3600
                parsedAny = true
            case "m":
                total += value * 60
                parsedAny = true
            case "s":
                total += value
                parsedAny = true
            default:
                return nil
            }
        }
        if !digits.isEmpty, let trailing = Int(digits) {
            total += trailing
            parsedAny = true
        }
        return parsedAny ? total : nil
    }
}
