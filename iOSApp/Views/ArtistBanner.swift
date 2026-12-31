import ImageIO
import LinkPresentation
import UniformTypeIdentifiers
import MusicKit
import SwiftUI
import Vision

struct ArtistBanner: View {
    let info: ArtistProfileInfo
    let spotifyArtist: URL?
    @State private var portrait: Portrait?

    var body: some View {
        GeometryReader { proxy in
            if let portrait {
                let crop = ArtistFraming(image: portrait.image.size, canvas: proxy.size, faces: portrait.faces)
                ZStack(alignment: .topLeading) {
                    if crop.needsBackdrop {
                        Image(uiImage: portrait.image)
                            .resizable().scaledToFill()
                            .frame(width: proxy.size.width, height: proxy.size.height)
                            .blur(radius: 22).brightness(-0.18)
                    }
                    Image(uiImage: portrait.image)
                        .resizable()
                        .frame(width: crop.frame.width, height: crop.frame.height)
                        .offset(x: crop.frame.minX, y: crop.frame.minY)
                }
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
                .clipped()
                .transition(.opacity)
            }
        }
        .task(id: info.artistName) {
            if let apple = await Self.catalogImage(for: info), await display(apple) { return }
            if let artist = spotifyArtist, let image = await Self.spotifyThumbnail(artist),
               await display(image) { return }
            if !Task.isCancelled, let item = info.wikiItem, let url = ArtistChannels.request(item),
               let data = await Self.get(url),
               let links = ArtistChannels(data: data, item: item, appleURL: info.appleMusicURL) {
                if let artist = links.spotify, artist != spotifyArtist, let image = await Self.spotifyThumbnail(artist),
                   await display(image) { return }
                if !Task.isCancelled, let channel = links.youtube,
                   let bytes = await Self.channelPreview(channel),
                   let photo = await Portrait.decode(bytes), !Task.isCancelled {
                    withAnimation(.easeOut(duration: 0.3)) { portrait = photo }
                    return
                }
            }
            for url in info.portraitURLs {
                if Task.isCancelled { return }
                if await display(url) { return }
            }
        }
    }

    @MainActor private func display(_ url: URL) async -> Bool {
        guard !Task.isCancelled, url.scheme == "https",
              let photo = await Portrait.load(url), !Task.isCancelled else { return false }
        withAnimation(.easeOut(duration: 0.3)) { portrait = photo }
        return true
    }

    private static func get(_ url: URL) async -> Data? {
        var request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 4)
        request.setValue("AurisMUSIC/2.0.23 (https://github.com/YehZACK/LyricFlow)", forHTTPHeaderField: "User-Agent")
        guard let (bytes, response) = try? await MetadataDownloads.session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200, !Task.isCancelled else { return nil }
        return bytes
    }

    private static func spotifyThumbnail(_ artist: URL) async -> URL? {
        var request = URLComponents(string: "https://open.spotify.com/oembed")
        request?.queryItems = [URLQueryItem(name: "url", value: artist.absoluteString)]
        struct Metadata: Decodable { let thumbnail_url: URL? }
        guard let url = request?.url, let bytes = await get(url),
              let metadata = try? JSONDecoder().decode(Metadata.self, from: bytes),
              let photo = metadata.thumbnail_url, let host = photo.host,
              host.hasSuffix(".scdn.co") || host.hasSuffix(".spotifycdn.com") else { return nil }
        return photo
    }

    // Ask iOS for just the channel link image, never video or audio.
    private static func channelPreview(_ url: URL) async -> Data? {
        let provider = LPMetadataProvider()
        provider.shouldFetchSubresources = true
        provider.timeout = 5
        guard let metadata = try? await provider.startFetchingMetadata(for: url),
              let image = metadata.imageProvider, !Task.isCancelled else { return nil }
        return await withCheckedContinuation { continuation in
            image.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                continuation.resume(returning: data)
            }
        }
    }

    // No extra authorization prompt. Only request officially exposed artist artwork.
    private static func catalogImage(for info: ArtistProfileInfo) async -> URL? {
        guard MusicAuthorization.currentStatus == .authorized else { return nil }
        do {
            let match: MusicKit.Artist?
            if let url = info.appleMusicURL, url.pathComponents.contains("artist"),
               let id = UInt64(url.lastPathComponent) {
                let request = MusicCatalogResourceRequest<MusicKit.Artist>(
                    matching: \.id, equalTo: MusicItemID(String(id)))
                let response = try await request.response()
                match = response.items.first
            } else {
                var request = MusicCatalogSearchRequest(term: info.artistName, types: [MusicKit.Artist.self])
                request.limit = 5
                let response = try await request.response()
                let exact = response.artists.filter { $0.name.caseInsensitiveCompare(info.artistName) == .orderedSame }
                match = exact.count == 1 ? exact.first : nil
            }
            guard let artist = match, artist.name.caseInsensitiveCompare(info.artistName) == .orderedSame,
                  let art = artist.artwork else { return nil }
            let ratio = Double(art.maximumHeight) / Double(max(1, art.maximumWidth))
            return art.url(width: 1200, height: max(1, Int((1200 * ratio).rounded())))
        } catch { return nil }
    }
}

private struct Portrait {
    let image: UIImage
    let faces: CGRect?

    static func load(_ url: URL) async -> Portrait? {
        let request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 6)
        guard let (data, response) = try? await MetadataDownloads.session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200, !Task.isCancelled else { return nil }
        return await decode(data)
    }

    static func decode(_ data: Data) async -> Portrait? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1400
        ]
        guard let bitmap = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              bitmap.width >= 300, bitmap.height >= 180 else { return nil }
        let detect = VNDetectFaceRectanglesRequest()
        try? VNImageRequestHandler(cgImage: bitmap, options: [:]).perform([detect])
        var bounds = CGRect.null
        for face in detect.results ?? [] where face.confidence >= 0.6 {
            let box = face.boundingBox
            bounds = bounds.union(CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height))
        }
        return Portrait(image: UIImage(cgImage: bitmap), faces: bounds.isNull ? nil : bounds)
    }
}
