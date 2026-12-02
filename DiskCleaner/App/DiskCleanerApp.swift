import SwiftUI

@main
struct DiskCleanerApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(model)
                .frame(minWidth: 780, minHeight: 560)
                .task { await model.scanIfNeeded() }
        }
        .windowResizability(.contentMinSize)
    }
}
