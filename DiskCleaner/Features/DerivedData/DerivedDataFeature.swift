import SwiftUI

/// Xcode build data per project, with the projects that no longer exist or were not opened
/// for a while picked out.
@MainActor
final class DerivedDataFeature: Feature {
    let id = "derived-data"
    let title = "DerivedData"
    let systemImage = "hammer"
    let group = SidebarGroup.developer
    let colors = GradientPair.purple

    private let model = DerivedDataModel()

    var badge: String? { model.hasScanned ? model.totalSize.formattedBytes : nil }

    func makeView() -> AnyView {
        AnyView(DerivedDataView().environment(model))
    }
}
