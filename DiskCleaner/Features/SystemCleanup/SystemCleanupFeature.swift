import SwiftUI

/// Caches, simulators, large folders and the Trash, driven by `rules.json`.
@MainActor
final class SystemCleanupFeature: Feature {
    let id = "system-cleanup"
    let title = "Dọn hệ thống"
    let systemImage = "sparkles"
    let group = SidebarGroup.cleanup
    let colors = GradientPair.green

    private let model = SystemCleanupModel()

    func makeView() -> AnyView {
        AnyView(SystemCleanupView().environment(model))
    }
}
