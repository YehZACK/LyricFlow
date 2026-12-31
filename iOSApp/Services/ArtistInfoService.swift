import Foundation
import SwiftUI

struct ArtistReleaseItem: Identifiable, Sendable, Equatable {
    let id: String
    let title: String
    let subtitle: String
    let artworkURL: URL?
    let storeURL: URL?
}

struct ArtistProfileInfo: Sendable, Equatable {
    let artistName: String
    let featuredArtists: [String]
    let portraitURLs: [URL]
    let wikiItem: String?
    let albumCount: Int?
    let genre: String?
    let bio: String?
    let albumName: String?
    let releaseYear: String?
    let copyright: String?
    let appleMusicURL: URL?
    let workURL: URL?
    let wikiURL: URL?
    let topReleases: [ArtistReleaseItem]
}

/// Automatically detects and fetches real artist profile, portrait photo, biography,
/// track credits, and top releases for the currently playing song using free public APIs
/// (Deezer Artist API, iTunes Search API, and Wikipedia REST API).
@MainActor
@Observable
final class ArtistInfoService {
    static let shared = ArtistInfoService()

    private(set) var currentInfo: ArtistProfileInfo?
    private(set) var isLoading: Bool = false

    private var cache: [String: ArtistProfileInfo] = [:]
    private var activeKey: String?
    private var fetchTask: Task<Void, Never>?

    private init() {}

    func update(artist rawArtist: String?, title rawTitle: String?, album rawAlbum: String?) {
        let artist = (rawArtist ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let title = (rawTitle ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let album = (rawAlbum ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        guard !artist.isEmpty else {
            activeKey = nil
            fetchTask?.cancel()
            currentInfo = nil
            isLoading = false
            return
        }

        let key = "\(artist.lowercased())|\(title.lowercased())|\(album.lowercased())"
        if key == activeKey { return }
        activeKey = key

        if let cached = cache[key] {
            fetchTask?.cancel()
            currentInfo = cached
            isLoading = false
            return
        }

        fetchTask?.cancel()
        currentInfo = nil
        isLoading = true

        fetchTask = Task { [weak self] in
            let info = await Self.fetchAll(rawArtist: artist, rawTitle: title, rawAlbum: album)
            guard !Task.isCancelled else { return }
            guard let self, self.activeKey == key else { return }
            self.cache[key] = info
            self.currentInfo = info
            self.isLoading = false
        }
    }

    // MARK: - Helpers
    private static func splitArtists(_ raw: String) -> (primary: String, featured: [String]) {
        let cleaned = raw
            .replacingOccurrences(of: " feat. ", with: ",", options: .caseInsensitive)
            .replacingOccurrences(of: " ft. ", with: ",", options: .caseInsensitive)
            .replacingOccurrences(of: " featuring ", with: ",", options: .caseInsensitive)
            .replacingOccurrences(of: " & ", with: ",")
            .replacingOccurrences(of: "、", with: ",")
            .replacingOccurrences(of: " / ", with: ",")
        let parts = cleaned
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard let first = parts.first else { return (raw, []) }
        return (first, Array(parts.dropFirst()))
    }

    // MARK: - Parallel Public API Fetching
    private static func fetchAll(rawArtist: String, rawTitle: String, rawAlbum: String) async -> ArtistProfileInfo {
        let (primaryArtist, featured) = splitArtists(rawArtist)

        async let deezerTask = fetchDeezerArtist(name: primaryArtist, title: rawTitle)
        async let itunesTask = fetchITunesTrackAndReleases(artist: primaryArtist, title: rawTitle, album: rawAlbum)
        async let wikiTask = fetchWikipediaSummary(artist: primaryArtist)

        let deezer = await deezerTask
        let itunes = await itunesTask
        let wiki = await wikiTask

        let portraits = [deezer?.portraitURL, wiki?.imageURL].compactMap { $0 }
        let resolvedAlbum = itunes?.albumName ?? (rawAlbum.isEmpty ? nil : rawAlbum)
        let resolvedBio: String? = {
            if let bio = wiki?.extract, !bio.isEmpty {
                return bio
            }
            var parts: [String] = []
            if let genre = itunes?.genre { parts.append("主要曲風為 \(genre)") }
            if let albums = deezer?.albumCount, albums > 0 { parts.append("已發行 \(albums) 張專輯與單曲作品") }
            return parts.isEmpty ? nil : "\(primaryArtist) — " + parts.joined(separator: "，") + "。"
        }()

        return ArtistProfileInfo(
            artistName: primaryArtist,
            featuredArtists: featured,
            portraitURLs: portraits,
            wikiItem: wiki?.item,
            albumCount: deezer?.albumCount,
            genre: itunes?.genre,
            bio: resolvedBio,
            albumName: resolvedAlbum,
            releaseYear: itunes?.releaseYear,
            copyright: itunes?.copyright,
            appleMusicURL: itunes?.artistURL,
            workURL: itunes?.workURL,
            wikiURL: wiki?.pageURL,
            topReleases: itunes?.releases ?? []
        )
    }

    // MARK: 1. Deezer Public Artist API (Portrait Photo + Album Count)
    private struct DeezerInfo: Sendable {
        let portraitURL: URL?
        let albumCount: Int?
    }

    private struct DeezerTrackSearchResponse: Decodable {
        struct ArtistObj: Decodable {
            let id: Int?
            let name: String
            let picture_xl: String?
            let picture_big: String?
        }
        struct Item: Decodable {
            let title: String
            let artist: ArtistObj
        }
        let data: [Item]?
    }

    private static func normalizeForMatch(_ value: String) -> String {
        let stripped = value
            .replacingOccurrences(of: #"\s*[\(\[（【](?:feat\.?|ft\.?|featuring)[^)\]\）\】]*[\)\]）】]"#, with: "", options: [.regularExpression, .caseInsensitive])
            .lowercased()
        return stripped.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(String.init).joined()
    }

    private static func fetchDeezerArtist(name: String, title: String) async -> DeezerInfo? {
        // Never blindly match a stranger by artist name alone; require the playing track to exist on Deezer.
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { return nil }
        var comps = URLComponents(string: "https://api.deezer.com/search/track")
        comps?.queryItems = [
            URLQueryItem(name: "q", value: "artist:\"\(name)\" track:\"\(cleanTitle)\""),
            URLQueryItem(name: "limit", value: "8")
        ]
        guard let url = comps?.url else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 6
        req.setValue("AurisMUSIC/2.0.31 (iOS)", forHTTPHeaderField: "User-Agent")

        guard let (data, resp) = try? await MetadataDownloads.session.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let decoded = try? JSONDecoder().decode(DeezerTrackSearchResponse.self, from: data),
              let items = decoded.data, !items.isEmpty else {
            return nil
        }

        let targetArtist = normalizeForMatch(name)
        let targetTitle = normalizeForMatch(cleanTitle)
        guard !targetArtist.isEmpty, !targetTitle.isEmpty else { return nil }

        let matched = items.filter { item in
            let a = normalizeForMatch(splitArtists(item.artist.name).primary)
            let t = normalizeForMatch(item.title)
            return a == targetArtist && (t == targetTitle || t.hasPrefix(targetTitle) || targetTitle.hasPrefix(t))
        }
        // Only trust the portrait if all matched tracks agree on one artist ID (avoid same-name collisions).
        let uniqueIDs = Set(matched.compactMap { $0.artist.id })
        guard uniqueIDs.count == 1, let best = matched.first?.artist else { return nil }
        let photoStr = best.picture_xl ?? best.picture_big
        return DeezerInfo(
            portraitURL: photoStr.flatMap(URL.init(string:)),
            albumCount: nil
        )
    }

    // MARK: 2. iTunes Search API (Track Credits, Release Date, Genre, Top Releases)
    private struct ITunesInfo: Sendable {
        let genre: String?
        let albumName: String?
        let releaseYear: String?
        let copyright: String?
        let artistURL: URL?
        let workURL: URL?
        let artworkURL: URL?
        let releases: [ArtistReleaseItem]
    }

    private struct ITunesSearchResponse: Decodable {
        struct Item: Decodable {
            let trackId: Int?
            let trackName: String?
            let artistName: String?
            let collectionName: String?
            let primaryGenreName: String?
            let releaseDate: String?
            let artworkUrl100: String?
            let artistViewUrl: String?
            let trackViewUrl: String?
            let collectionViewUrl: String?
            let copyright: String?
        }
        let results: [Item]?
    }

    private static func fetchITunesTrackAndReleases(artist: String, title: String, album: String) async -> ITunesInfo? {
        var comps = URLComponents(string: "https://itunes.apple.com/search")
        comps?.queryItems = [
            URLQueryItem(name: "term", value: title.isEmpty ? artist : "\(artist) \(title)"),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "country", value: "TW"),
            URLQueryItem(name: "limit", value: "8")
        ]
        guard let url = comps?.url else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 6

        guard let (data, resp) = try? await MetadataDownloads.session.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let decoded = try? JSONDecoder().decode(ITunesSearchResponse.self, from: data),
              let results = decoded.results, !results.isEmpty else {
            return nil
        }

        return resolveTrack(results, artist: artist, title: title, album: album)
    }

    static func searchWorkURL(artist: String, title: String) -> URL? {
        var components = URLComponents(string: "https://music.apple.com/tw/search")
        components?.queryItems = [URLQueryItem(name: "term", value: artist + " " + title)]
        return components?.url
    }

    private static func resolveTrack(_ results: [ITunesSearchResponse.Item], artist: String,
                                     title: String, album: String) -> ITunesInfo? {
        let artistLower = artist.lowercased()
        let titleLower = title.lowercased()
        let pool = results.filter {
            splitArtists($0.artistName ?? "").primary.lowercased() == artistLower
        }
        let tracks = pool.filter { $0.trackName?.lowercased() == titleLower }
        guard !title.isEmpty, let matchedTrack = tracks.first(where: {
            album.isEmpty || $0.collectionName?.lowercased() == album.lowercased()
        }) else {
            guard let artistTrack = pool.first else { return nil }
            return ITunesInfo(genre: nil, albumName: nil, releaseYear: nil, copyright: nil,
                              artistURL: artistTrack.artistViewUrl.flatMap(URL.init(string:)),
                              workURL: nil, artworkURL: nil, releases: [])
        }

        let workURL = [matchedTrack.trackViewUrl, matchedTrack.collectionViewUrl]
            .compactMap { $0 }.compactMap(URL.init(string:)).first { url in
                url.scheme == "https" && ["music.apple.com", "itunes.apple.com"].contains(url.host ?? "")
                    && (url.pathComponents.contains("album") || url.pathComponents.contains("song"))
                    && !url.pathComponents.contains("artist")
            }

        let year: String? = matchedTrack.releaseDate.flatMap { raw in
            raw.count >= 4 ? String(raw.prefix(4)) : nil
        }

        let highResArt: URL? = matchedTrack.artworkUrl100
            .map { $0.replacingOccurrences(of: "100x100bb", with: "600x600bb") }
            .flatMap(URL.init(string:))

        // Build up to 3 distinct other tracks by the same artist
        var seenTitles: Set<String> = [titleLower]
        var releases: [ArtistReleaseItem] = []
        for item in pool {
            guard let tName = item.trackName, !tName.isEmpty else { continue }
            let norm = tName.lowercased()
            if seenTitles.contains(norm) { continue }
            seenTitles.insert(norm)
            let art = item.artworkUrl100
                .map { $0.replacingOccurrences(of: "100x100bb", with: "300x300bb") }
                .flatMap(URL.init(string:))
            let yr = item.releaseDate.flatMap { $0.count >= 4 ? String($0.prefix(4)) : nil }
            let sub = [item.collectionName, yr].compactMap { $0 }.joined(separator: " · ")
            releases.append(ArtistReleaseItem(
                id: "\(item.trackId ?? releases.count)-\(tName)",
                title: tName,
                subtitle: sub.isEmpty ? artist : sub,
                artworkURL: art,
                storeURL: item.trackViewUrl.flatMap(URL.init(string:))
            ))
            if releases.count >= 3 { break }
        }

        return ITunesInfo(
            genre: matchedTrack.primaryGenreName,
            albumName: matchedTrack.collectionName,
            releaseYear: year,
            copyright: matchedTrack.copyright,
            artistURL: matchedTrack.artistViewUrl.flatMap(URL.init(string:)),
            workURL: workURL,
            artworkURL: highResArt,
            releases: releases
        )
    }

    // MARK: 3. Wikipedia REST Summary API (Traditional Chinese first, English fallback)
    private struct WikiInfo: Sendable {
        let item: String?
        let extract: String?
        let imageURL: URL?
        let pageURL: URL?
    }

    private struct WikiSummaryResponse: Decodable {
        struct ImageObj: Decodable { let source: String? }
        struct ContentURLs: Decodable {
            struct Mobile: Decodable { let page: String? }
            let mobile: Mobile?
        }
        let wikibase_item: String?
        let type: String?
        let extract: String?
        let originalimage: ImageObj?
        let thumbnail: ImageObj?
        let content_urls: ContentURLs?
    }

    private static func fetchWikipediaSummary(artist: String) async -> WikiInfo? {
        if let zh = await queryWiki(lang: "zh", artist: artist) {
            return zh
        }
        return await queryWiki(lang: "en", artist: artist)
    }

    private static func queryWiki(lang: String, artist: String) async -> WikiInfo? {
        let slug = artist.replacingOccurrences(of: " ", with: "_")
        guard let encoded = slug.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let url = URL(string: "https://\(lang).wikipedia.org/api/rest_v1/page/summary/\(encoded)") else {
            return nil
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 5
        req.setValue("AurisMUSIC/2.0.23 (iOS)", forHTTPHeaderField: "User-Agent")

        guard let (data, resp) = try? await MetadataDownloads.session.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let decoded = try? JSONDecoder().decode(WikiSummaryResponse.self, from: data),
              decoded.type != "disambiguation",
              let extract = decoded.extract?.trimmingCharacters(in: .whitespacesAndNewlines),
              !extract.isEmpty else {
            return nil
        }

        let lower = extract.lowercased()
        let musicHints = ["歌手", "音樂", "樂團", "專輯", "單曲", "饒舌", "作詞", "作曲", "唱片", "主唱",
                          "singer", "musician", "rapper", "band", "songwriter", "record producer",
                          "vocalist", "composer", "discography", "album", "hip hop", "dj"]
        let isMusicArticle = musicHints.contains { lower.contains($0) }
        guard isMusicArticle else { return nil }
        let imgStr = decoded.originalimage?.source ?? decoded.thumbnail?.source
        let pageStr = decoded.content_urls?.mobile?.page
        return WikiInfo(
            item: decoded.wikibase_item,
            extract: extract,
            imageURL: imgStr.flatMap(URL.init(string:)),
            pageURL: pageStr.flatMap(URL.init(string:))
        )
    }
}
