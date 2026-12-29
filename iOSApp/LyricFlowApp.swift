import SwiftData
import SwiftUI

@main
struct LyricFlowApp: App {
    @State private var coordinator = AppCoordinator()

    var body: some Scene {
        WindowGroup {
            MainDashboardView()
                .environment(coordinator)
                .modelContainer(for: TrackPreference.self)
        }
    }
}
