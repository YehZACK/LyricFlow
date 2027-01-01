@main
struct PlayerEntryChecks {
    static func main() {
        let cover = PlayerEntry.artwork
        let captions = PlayerEntry.captions
        precondition(cover.fromRadio && captions.fromRadio && cover.id != captions.id)
        precondition(!PlayerEntry.automatic.fromRadio)
        precondition(PlayerEntry.automatic.initialPage == .lyrics)

        // Dismiss and reopen from the other region. A missing document should
        // not affect the requested destination when the lyrics finish loading.
        for source in [cover, captions, cover, captions, .automatic] {
            let page = source.initialPage
            precondition(!page.displaysLyrics(available: false))
            precondition(page.displaysLyrics(available: true) == (source != cover))
        }
        print("PASS separate player entry, repeated opens, no lyrics and late lyrics")
    }
}
