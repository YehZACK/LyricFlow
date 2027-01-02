import UIKit
import ImageIO

/// Only decoded artwork is held in memory. A foreground request can join a
/// pending queue thumbnail without starting another download or decode.
@MainActor final class PlayerArtwork {
    static let shared = PlayerArtwork()
    private let cache = NSCache<NSURL, UIImage>()
    private var pending: [URL: Task<UIImage?, Never>] = [:]

    private init() {
        cache.totalCostLimit = 22 * 1024 * 1024
        cache.countLimit = 12
    }

    func load(_ url: URL, speculative: Bool = false) async -> UIImage? {
        guard url.scheme == "https" else { return nil }
        if let image = cache.object(forKey: url as NSURL) { return image }
        if let task = pending[url] {
            if let image = await task.value { return image }
            guard !speculative, !Task.isCancelled else { return nil }
        }
        let job = Task.detached(priority: speculative ? .utility : .userInitiated) { () -> UIImage? in
            var req = URLRequest(url: url, timeoutInterval: 7)
            req.allowsConstrainedNetworkAccess = !speculative
            req.httpShouldHandleCookies = false
            guard let (bytes, response) = try? await URLSession.shared.data(for: req),
                  (response as? HTTPURLResponse)?.statusCode == 200, bytes.count < 12_000_000,
                  let source = CGImageSourceCreateWithData(bytes as CFData, nil) else { return nil }
            let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 1024,
                kCGImageSourceShouldCacheImmediately: true]
            guard let bitmap = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
            let original = UIImage(cgImage: bitmap)
            // Warm the same in-memory crop cache as local Apple Music covers.
            _ = VinylArtwork.cover(original)
            return original
        }
        pending[url] = job
        let image = await job.value
        if pending[url] == job { pending[url] = nil }
        if let image, let cg = image.cgImage {
            cache.setObject(image, forKey: url as NSURL, cost: cg.bytesPerRow * cg.height)
        }
        return image
    }
}
