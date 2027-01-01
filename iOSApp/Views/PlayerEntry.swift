/// A presentation carries its source and first page together, before the zoom begins.
enum PlayerEntry: String, Identifiable {
    case artwork, captions, automatic

    var id: Self { self }
    var fromRadio: Bool { self != .automatic }
    var initialPage: PlayerPage { self == .artwork ? .cover : .lyrics }
}

enum PlayerPage {
    case cover, lyrics

    // Loading or missing lyrics temporarily falls back to the cover without
    // changing a manual selection or overriding a tap on the artwork.
    func displaysLyrics(available: Bool) -> Bool {
        self == .lyrics && available
    }
}
