import FocusCore
import Foundation

/// Caches YouTube thumbnail bytes locally on disk (`Caches/FocusThumbnails/`).
/// Image bytes stay on device and are never synced to CloudKit.
actor LocalThumbnailCache {
    private let cacheDirectory: URL
    private let session: URLSession
    private let fileManager: FileManager

    init(
        cacheDirectory: URL? = nil,
        session: URLSession = .shared,
        fileManager: FileManager = .default
    ) {
        if let cacheDirectory {
            self.cacheDirectory = cacheDirectory
        } else {
            let base = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
                ?? fileManager.temporaryDirectory
            self.cacheDirectory = base.appendingPathComponent("FocusThumbnails", isDirectory: true)
        }
        self.session = session
        self.fileManager = fileManager
    }

    func thumbnailData(forVideoID videoID: String, thumbnailURLString: String) async -> Data? {
        guard YouTubeURLParser.isValidVideoID(videoID) else { return nil }
        let fileURL = cacheURL(forVideoID: videoID)

        if let cached = try? Data(contentsOf: fileURL), !cached.isEmpty {
            return cached
        }

        guard let remoteURL = YouTubeURLParser.validatedThumbnailURL(thumbnailURLString) else {
            return nil
        }

        var request = URLRequest(url: remoteURL)
        request.timeoutInterval = 10
        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse,
              http.statusCode == 200,
              !data.isEmpty else {
            return nil
        }

        do {
            try fileManager.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
            #if os(iOS)
            try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            #else
            try data.write(to: fileURL, options: [.atomic])
            #endif
        } catch {
            // Returning downloaded bytes still works even if disk cache write fails.
        }
        return data
    }

    func removeCachedThumbnail(forVideoID videoID: String) {
        guard YouTubeURLParser.isValidVideoID(videoID) else { return }
        try? fileManager.removeItem(at: cacheURL(forVideoID: videoID))
    }

    func clearAll() throws {
        guard fileManager.fileExists(atPath: cacheDirectory.path) else { return }
        try fileManager.removeItem(at: cacheDirectory)
    }

    private func cacheURL(forVideoID videoID: String) -> URL {
        cacheDirectory.appendingPathComponent("\(videoID).img")
    }
}
