import Foundation

/// Only use platform IDs from the artist's linked Wikidata entity.
struct ArtistChannels {
    let spotify: URL?
    let youtube: URL?

    static func request(_ item: String?) -> URL? {
        guard let item, item.range(of: #"^Q[1-9][0-9]{0,15}$"#, options: .regularExpression) != nil else { return nil }
        return URL(string: "https://www.wikidata.org/w/api.php?action=wbgetentities&ids=\(item)&props=claims&format=json")
    }

    init?(data: Data, item: String, appleURL: URL?) {
        typealias Object = [String: Any]
        guard let json = try? JSONSerialization.jsonObject(with: data) as? Object,
              let entities = json["entities"] as? Object, let entity = entities[item] as? Object,
              let claims = entity["claims"] as? Object else { return nil }
        func identifiers(_ property: String) -> [String] {
            let entries = (claims[property] as? [Object] ?? []).filter { ($0["rank"] as? String) != "deprecated" }
            let preferred = entries.filter { ($0["rank"] as? String) == "preferred" }
            return (preferred.isEmpty ? entries : preferred).compactMap { entry in
                let snak = entry["mainsnak"] as? Object
                let value = snak?["datavalue"] as? Object
                return value?["value"] as? String
            }
        }
        let appleIDs = identifiers("P2850")
        if let appleURL, appleURL.pathComponents.contains("artist"), !appleIDs.isEmpty,
           !appleIDs.contains(appleURL.lastPathComponent) { return nil }
        func link(_ property: String, _ pattern: String, _ base: String) -> URL? {
            let ids = Set(identifiers(property))
            guard ids.count == 1, let id = ids.first,
                  id.range(of: pattern, options: .regularExpression) != nil else { return nil }
            return URL(string: base + id)
        }
        spotify = link("P1902", #"^[a-zA-Z0-9]{22}$"#, "https://open.spotify.com/artist/")
        youtube = link("P2397", #"^UC[a-zA-Z0-9_-]{22}$"#, "https://www.youtube.com/channel/")
    }
}
