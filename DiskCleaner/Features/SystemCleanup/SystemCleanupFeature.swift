import SwiftUI

/// Caches, simulators, large folders and the Trash, driven by `rules.json`.
@MainActor
final class SystemCleanupFeature: Feature {
    let id = "system-cleanup"
    var title: String { L("Dọn hệ thống", "System Cleanup") }
    let systemImage = "sparkles"
    let group = SidebarGroup.cleanup
    let colors = GradientPair.green

    private let model = SystemCleanupModel()

    func makeView() -> AnyView {
        AnyView(SystemCleanupView().environment(model))
    }
}
