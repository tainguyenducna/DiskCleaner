import SwiftUI

/// Lists installed apps and removes an app together with its files in `~/Library`.
@MainActor
final class UninstallerFeature: Feature {
    let id = "uninstaller"
    var title: String { L("Gỡ ứng dụng", "Uninstaller") }
    let systemImage = "square.grid.2x2"
    let group = SidebarGroup.apps
    let colors = GradientPair.blue

    private let model: UninstallerModel

    init(model: UninstallerModel) {
        self.model = model
    }

    var badge: String? { model.hasScanned ? "\(model.apps.count)" : nil }

    func makeView() -> AnyView {
        AnyView(UninstallerView().environment(model))
    }
}

/// Files in `~/Library` left by apps that are no longer installed. Shares the scan with
/// `UninstallerFeature`.
@MainActor
final class LeftoversFeature: Feature {
    let id = "leftovers"
    var title: String { L("Rác app đã gỡ", "App Leftovers") }
    let systemImage = "trash.slash"
    let group = SidebarGroup.apps
    let colors = GradientPair.orange

    private let model: UninstallerModel

    init(model: UninstallerModel) {
        self.model = model
    }

    var badge: String? { model.hasScanned ? model.leftoversSize.formattedBytes : nil }

    func makeView() -> AnyView {
        AnyView(LeftoversView().environment(model))
    }
}
