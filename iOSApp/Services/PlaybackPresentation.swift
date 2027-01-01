import Foundation

struct SpotifyArtist: Decodable {
    let id: String?
    let name: String

    var profileURL: URL? {
        guard let id, id.utf8.count == 22,
              id.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) })
        else { return nil }
        return URL(string: "https://open.spotify.com/artist/" + id)
    }
}

/// A profile follows the selected service, independent of where the bio was fetched.
struct ArtistPage {
    let title: String
    let webURL: URL
    let appURL: URL?

    init?(source: MusicSource, spotify: SpotifyArtist?, name: String, apple: URL?, wiki: URL?) {
        if source == .spotify {
            if let profile = spotify?.profileURL {
                title = "藝人頁"
                webURL = profile
                appURL = URL(string: "spotify:artist:" + profile.lastPathComponent)
                return
            }
            // Keep the entire primary name (including punctuation) in a single path segment.
            let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_~"))
            let primary = spotify?.name.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let query = primary.isEmpty ? name.trimmingCharacters(in: .whitespacesAndNewlines) : primary
            guard !query.isEmpty, let encoded = query.addingPercentEncoding(withAllowedCharacters: allowed),
                  let search = URL(string: "https://open.spotify.com/search/" + encoded + "/artists")
            else { return nil }
            title = "Spotify 搜尋"
            webURL = search
            appURL = nil
        } else {
            guard let target = apple ?? wiki else { return nil }
            title = apple == nil ? "維基" : "藝人頁"
            webURL = target
            appURL = nil
        }
    }
}

public struct AudioFormatInfo: Sendable, Equatable {
    public let label: String
    public let iconName: String
    let catalogDetail: String?

    public init(label: String, iconName: String = "waveform", catalogDetail: String? = nil) {
        self.label = label
        self.iconName = iconName
        self.catalogDetail = catalogDetail
    }

    // The selected playback mode is independent of codec availability or current traffic.
    static func appleMusic(localFile: Bool, catalogFormat: String? = nil) -> Self {
        Self(label: localFile ? "Apple Music 本機音訊" : "Apple Music 串流模式",
             catalogDetail: localFile ? nil : catalogFormat.map { "目錄支援 · " + $0 })
    }

    var fullLabel: String {
        guard let catalogDetail else { return label }
        return label + " · " + catalogDetail
    }
}
