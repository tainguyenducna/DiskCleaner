import SwiftUI

/// Sidebar sections, in display order.
enum SidebarGroup: Int, CaseIterable, Comparable {
    case cleanup
    case apps
    case developer
    case performance

    var title: String {
        switch self {
        case .cleanup: L("Dọn dẹp", "Cleanup")
        case .apps: L("Ứng dụng", "Apps")
        case .developer: L("Lập trình", "Developer")
        case .performance: L("Hiệu năng", "Performance")
        }
    }

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// One entry in the sidebar. A feature owns its model, services and views; it never reaches into
/// another feature. Shared code lives in `Core`.
///
/// To add a feature: create `Features/<Name>/`, implement this protocol there, and add one line to
/// `FeatureRegistry.makeAll()`.
@MainActor
protocol Feature: AnyObject {
    var id: String { get }
    var title: String { get }
    var systemImage: String { get }
    var group: SidebarGroup { get }
    /// Colours of the sidebar icon, the screen's header icon and its scan button.
    var colors: GradientPair { get }
    /// Short text on the right of the sidebar row, e.g. a count. Read inside a view body, so
    /// changes to the feature's observable model refresh it.
    var badge: String? { get }

    func makeView() -> AnyView
    /// Background work started once at launch, only when `FeatureFlags.backgroundMonitoring`
    /// is on. Never use it for scans: the app must not do anything until the user asks.
    func start() async
}

extension Feature {
    var colors: GradientPair { .blue }
    var badge: String? { nil }
    func start() async {}
}

/// A feature that also lives in the menu bar. The app shows the first one it finds; the app adds
/// its own items (open window, open at login, quit) under `makeMenuBarSection()`.
@MainActor
protocol MenuBarProviding: Feature {
    /// Text in the menu bar, e.g. "83%". Plain values, not a view: a status item whose label is
    /// a custom view can fall into an endless measure/redraw loop.
    var menuBarTitle: String? { get }
    var menuBarSystemImage: String { get }
    /// The top of the panel that opens when the menu bar item is clicked.
    func makeMenuBarSection() -> AnyView
}

@MainActor
enum FeatureRegistry {
    static func makeAll() -> [any Feature] {
        let uninstaller = UninstallerModel()
        return [
            SystemCleanupFeature(),
            UninstallerFeature(model: uninstaller),
            LeftoversFeature(model: uninstaller),
            DerivedDataFeature(),
            SimulatorFoldersFeature(),
            MemoryFeature(),
        ]
    }
}
