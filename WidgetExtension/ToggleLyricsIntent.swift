import AppIntents
import WidgetKit

struct ToggleLyricsIntent: AppIntent {
    static var title: LocalizedStringResource = "切換歌詞與專輯資訊"
    static var isDiscoverable: Bool = false
    static let key = "auris.widget.coverOnly"

    func perform() async throws -> some IntentResult {
        let defaults = SharedStore.sharedDefaults
        defaults.set(!defaults.bool(forKey: Self.key), forKey: Self.key)
        // WidgetKit reloads the interacting timeline when perform returns.
        return .result()
    }
}
