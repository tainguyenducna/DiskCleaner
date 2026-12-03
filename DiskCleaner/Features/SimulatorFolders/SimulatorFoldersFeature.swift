import SwiftUI

/// Finds a folder inside a simulator ("On My iPad" in the Files app, or an app's Documents) by
/// name and copies files dropped on it from Finder.
@MainActor
final class SimulatorFoldersFeature: Feature {
    let id = "simulator-folders"
    var title: String { L("Thư mục Simulator", "Simulator Folders") }
    let systemImage = "ipad.and.arrow.forward"
    let group = SidebarGroup.developer
    let colors = GradientPair.cyan

    private let model = SimulatorFoldersModel()

    func makeView() -> AnyView {
        AnyView(SimulatorFoldersView().environment(model))
    }
}
