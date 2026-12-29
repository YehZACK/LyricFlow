import SwiftUI
import WidgetKit

// Choose the bundle at launch so iOS 17 never loads an iOS 18-only configuration.
@main
enum LyricFlowWidgetEntry {
    @MainActor
    static func main() {
        if #available(iOSApplicationExtension 18.0, *) {
            SupplementalWidgetBundle.main()
        } else {
            LyricFlowWidgetBundle.main()
        }
    }
}

struct LyricFlowWidgetBundle: WidgetBundle {
    var body: some Widget {
        LyricHomeWidget()
        LyricLiveActivityWidget()
    }
}

@available(iOSApplicationExtension 18.0, *)
private struct SupplementalWidgetBundle: WidgetBundle {
    var body: some Widget {
        LyricHomeWidget()
        SupplementalLiveActivity()
    }
}

@available(iOSApplicationExtension 18.0, *)
private struct SupplementalLiveActivity: Widget {
    var body: some WidgetConfiguration {
        LyricLiveActivityWidget().body.supplementalActivityFamilies([.small])
    }
}
