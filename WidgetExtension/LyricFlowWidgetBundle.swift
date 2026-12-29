import SwiftUI
import WidgetKit

@main
struct LyricFlowWidgetBundle: WidgetBundle {
    var body: some Widget {
        LyricHomeWidget()
        LyricLiveActivityWidget()
    }
}
