import SwiftData
import SwiftUI

@main
struct LyricFlowApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var coordinator = AppCoordinator()

    var body: some Scene {
        WindowGroup {
            MainDashboardView()
                .environment(coordinator)
                .onChange(of: scenePhase) { _, phase in
                    coordinator.handleScenePhase(phase)
                }
                .modelContainer(for: TrackPreference.self)
        }
    }
}
