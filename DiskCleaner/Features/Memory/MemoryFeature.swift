import SwiftUI

/// Memory usage and pressure, the apps holding the most RAM, and a way to quit them.
@MainActor
final class MemoryFeature: MenuBarProviding {
    let id = "memory"
    var title: String { L("Bộ nhớ RAM", "Memory") }
    let systemImage = "memorychip"
    let group = SidebarGroup.performance
    let colors = GradientPair.pink

    private lazy var model = MemoryModel(featureID: id)

    /// Only kept up to date when monitoring runs in the background.
    var badge: String? {
        guard FeatureFlags.backgroundMonitoring else { return nil }
        return model.snapshot.map { "\(Int(($0.usedFraction * 100).rounded()))%" }
    }

    func makeView() -> AnyView {
        AnyView(MemoryView().environment(model))
    }

    var menuBarTitle: String? { badge }

    var menuBarSystemImage: String {
        model.snapshot?.pressure ?? .normal == .normal ? "memorychip" : "exclamationmark.triangle.fill"
    }

    func makeMenuBarSection() -> AnyView {
        AnyView(MemoryMenuBarSection().environment(model))
    }

    func start() async {
        await model.monitorStats()
    }
}
