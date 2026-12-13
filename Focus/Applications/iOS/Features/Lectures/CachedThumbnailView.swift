import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Loads and displays a cached local YouTube thumbnail with a clean system placeholder fallback offline.
struct CachedThumbnailView: View {
    let videoID: String
    let thumbnailURL: String
    let cache: LocalThumbnailCache

    @State private var imageData: Data?

    var body: some View {
        Group {
            #if canImport(UIKit)
            if let imageData, let uiImage = UIImage(data: imageData) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
            } else {
                placeholder
            }
            #elseif canImport(AppKit)
            if let imageData, let nsImage = NSImage(data: imageData) {
                Image(nsImage: nsImage)
                    .resizable()
                    .scaledToFill()
            } else {
                placeholder
            }
            #else
            placeholder
            #endif
        }
        .clipped()
        .task(id: "\(videoID)|\(thumbnailURL)") {
            guard !videoID.isEmpty, !thumbnailURL.isEmpty else {
                imageData = nil
                return
            }
            imageData = await cache.thumbnailData(forVideoID: videoID, thumbnailURLString: thumbnailURL)
        }
    }

    private var placeholder: some View {
        ZStack {
            Color.secondary.opacity(0.12)
            Image(systemName: "play.rectangle")
                .font(.title2)
                .foregroundStyle(.secondary)
        }
    }
}
