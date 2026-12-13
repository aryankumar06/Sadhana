import FocusCore
import Foundation
import XCTest

final class YouTubeURLParserTests: XCTestCase {
    func testParsesStandardWatchShortsLiveEmbedAndShortLinks() throws {
        let id = "dQw4w9WgXcQ"
        let inputs = [
            "https://www.youtube.com/watch?v=\(id)&list=PL123",
            "https://youtube.com/watch?v=\(id)",
            "https://m.youtube.com/watch?v=\(id)",
            "https://music.youtube.com/watch?v=\(id)",
            "https://youtu.be/\(id)?si=abc",
            "https://www.youtube.com/live/\(id)",
            "https://www.youtube.com/shorts/\(id)",
            "https://www.youtube.com/embed/\(id)",
        ]

        for input in inputs {
            let parsed = try YouTubeURLParser.parse(input)
            XCTAssertEqual(parsed.videoID, id, "Failed for \(input)")
            XCTAssertEqual(parsed.canonicalURL.absoluteString, "https://www.youtube.com/watch?v=\(id)")
            XCTAssertEqual(
                parsed.oEmbedURL.absoluteString,
                "https://www.youtube.com/oembed?url=https://www.youtube.com/watch?v%3D\(id)&format=json"
            )
        }
    }

    func testExtractsTimestampsInSecondsAndHMSFormats() throws {
        let s1 = try YouTubeURLParser.parse("https://youtu.be/abcDEF12_34?t=95")
        XCTAssertEqual(s1.initialTimestampSeconds, 95)

        let s2 = try YouTubeURLParser.parse("https://www.youtube.com/watch?v=abcDEF12_34&t=1h24m30s")
        XCTAssertEqual(s2.initialTimestampSeconds, 5070)

        let s3 = try YouTubeURLParser.parse("https://www.youtube.com/watch?v=abcDEF12_34&start=120")
        XCTAssertEqual(s3.initialTimestampSeconds, 120)
    }

    func testRejectsNonYouTubeHostsAndMalformedIDs() {
        let unsupported = [
            "https://evil.com/watch?v=dQw4w9WgXcQ",
            "https://youtube.com.evil.com/watch?v=dQw4w9WgXcQ",
            "https://127.0.0.1/watch?v=dQw4w9WgXcQ",
        ]
        for url in unsupported {
            XCTAssertThrowsError(try YouTubeURLParser.parse(url)) { error in
                XCTAssertEqual(error as? YouTubeMetadataError, .unsupportedHost)
            }
        }

        let invalid = [
            "",
            "not a url",
            "ftp://youtube.com/watch?v=dQw4w9WgXcQ",
            "https://www.youtube.com/watch?v=tooShort",
            "https://www.youtube.com/watch?v=bad!chars!!",
            "https://www.youtube.com/playlist?list=PL1234567890",
        ]
        for url in invalid {
            XCTAssertThrowsError(try YouTubeURLParser.parse(url)) { error in
                XCTAssertEqual(error as? YouTubeMetadataError, .invalidURL)
            }
        }
    }

    func testResumeURLBuildsTimestampAndFallsBackSafely() {
        let withOffset = YouTubeURLParser.resumeURL(
            videoID: "dQw4w9WgXcQ",
            originalURL: "https://youtu.be/dQw4w9WgXcQ",
            positionSeconds: 5070
        )
        XCTAssertEqual(withOffset?.absoluteString, "https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=5070s")

        let atStart = YouTubeURLParser.resumeURL(
            videoID: "dQw4w9WgXcQ",
            originalURL: "https://youtu.be/dQw4w9WgXcQ",
            positionSeconds: 0
        )
        XCTAssertEqual(atStart?.absoluteString, "https://www.youtube.com/watch?v=dQw4w9WgXcQ")

        let manualFallback = YouTubeURLParser.resumeURL(
            videoID: "",
            originalURL: "https://example.edu/lecture-1",
            positionSeconds: 120
        )
        XCTAssertEqual(manualFallback?.absoluteString, "https://example.edu/lecture-1")
    }

    func testValidatedThumbnailURLRestrictsToYouTubeCDNHosts() {
        XCTAssertNotNil(YouTubeURLParser.validatedThumbnailURL("https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg"))
        XCTAssertNil(YouTubeURLParser.validatedThumbnailURL("http://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg"))
        XCTAssertNil(YouTubeURLParser.validatedThumbnailURL("https://tracker.example.com/pixel.png"))
    }
}
