import FocusCore
import Foundation
import XCTest
@testable import FocusiOS

private final class StubHandlerBox: @unchecked Sendable {
    private let lock = NSLock()
    private var handler: (@Sendable (URLRequest) throws -> (HTTPURLResponse, Data))?
    private var count = 0

    func set(_ newHandler: (@Sendable (URLRequest) throws -> (HTTPURLResponse, Data))?) {
        lock.lock()
        defer { lock.unlock() }
        handler = newHandler
        count = 0
    }

    func requestCount() -> Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }

    func handle(_ request: URLRequest) throws -> (HTTPURLResponse, Data) {
        lock.lock()
        count += 1
        let active = handler
        lock.unlock()
        guard let active else {
            throw URLError(.badServerResponse)
        }
        return try active(request)
    }
}

private final class StubURLProtocol: URLProtocol {
    static let box = StubHandlerBox()

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        do {
            let (response, data) = try Self.box.handle(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

final class YouTubeOEmbedClientTests: XCTestCase {
    private func makeClient() -> YouTubeOEmbedClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        return YouTubeOEmbedClient(session: URLSession(configuration: config))
    }

    override func tearDown() {
        StubURLProtocol.box.set(nil)
        super.tearDown()
    }

    func testFetchesValidYouTubeOEmbedAndIgnoresHTMLField() async throws {
        StubURLProtocol.box.set { request in
            let url = try XCTUnwrap(request.url)
            XCTAssertEqual(url.host, "www.youtube.com")
            XCTAssertEqual(url.path, "/oembed")
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
            let payload = """
            {
              "title": "Operating Systems - Complete Course",
              "author_name": "NESO Academy",
              "author_url": "https://www.youtube.com/@nesoacademy",
              "thumbnail_url": "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg",
              "html": "<iframe src='https://evil.example.com'></iframe>"
            }
            """
            return (response, Data(payload.utf8))
        }

        let client = makeClient()
        let result = try await client.fetchMetadata(for: "https://youtu.be/dQw4w9WgXcQ?t=120")

        XCTAssertEqual(result.videoID, "dQw4w9WgXcQ")
        XCTAssertEqual(result.canonicalURL, "https://www.youtube.com/watch?v=dQw4w9WgXcQ")
        XCTAssertEqual(result.title, "Operating Systems - Complete Course")
        XCTAssertEqual(result.channelName, "NESO Academy")
        XCTAssertEqual(result.thumbnailURL, "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg")
        XCTAssertEqual(StubURLProtocol.box.requestCount(), 1)
    }

    func testRejectsNonYouTubeHostBeforeSendingAnyNetworkRequest() async {
        StubURLProtocol.box.set { request in
            XCTFail("Network request must not be issued for non-YouTube host: \(request)")
            throw URLError(.badURL)
        }

        let client = makeClient()
        do {
            _ = try await client.fetchMetadata(for: "https://evil.com/watch?v=dQw4w9WgXcQ")
            XCTFail("Expected unsupportedHost")
        } catch let error as YouTubeMetadataError {
            XCTAssertEqual(error, .unsupportedHost)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
        XCTAssertEqual(StubURLProtocol.box.requestCount(), 0)
    }

    func testMaps404And403ToUnavailableVideoAnd429ToRateLimited() async {
        let client = makeClient()

        for status in [400, 403, 404] {
            StubURLProtocol.box.set { request in
                let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
                return (response, Data())
            }
            do {
                _ = try await client.fetchMetadata(for: "https://www.youtube.com/watch?v=dQw4w9WgXcQ")
                XCTFail("Expected unavailableVideo for \(status)")
            } catch let error as YouTubeMetadataError {
                XCTAssertEqual(error, .unavailableVideo(statusCode: status))
            } catch {
                XCTFail("Unexpected error: \(error)")
            }
        }

        StubURLProtocol.box.set { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 429, httpVersion: nil, headerFields: nil)!
            return (response, Data())
        }
        do {
            _ = try await client.fetchMetadata(for: "https://www.youtube.com/watch?v=dQw4w9WgXcQ")
            XCTFail("Expected rateLimited")
        } catch let error as YouTubeMetadataError {
            XCTAssertEqual(error, .rateLimited)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testMapsOfflineTransportFailureToNetworkError() async {
        StubURLProtocol.box.set { _ in
            throw URLError(.notConnectedToInternet)
        }
        let client = makeClient()
        do {
            _ = try await client.fetchMetadata(for: "https://www.youtube.com/watch?v=dQw4w9WgXcQ")
            XCTFail("Expected networkError")
        } catch let error as YouTubeMetadataError {
            guard case .networkError = error else {
                return XCTFail("Expected networkError, got \(error)")
            }
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }
}
