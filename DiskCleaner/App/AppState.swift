import AppKit
import Observation
import SwiftUI

/// App-wide state shared by the main window, the menu bar item and the app delegate.
@MainActor
@Observable
final class AppState {
    let features: [any Feature]
    /// Sidebar selection of the main window.
    var selectedFeatureID: String?
    private var hasStarted = false

    /// Whether the menu bar item is shown, stored in `UserDefaults`.
    private(set) var showMenuBar: Bool

    /// Writes only real changes. AppKit sets `isInserted` again every time it refreshes the status
    /// item; if each of those writes counted as a change, the scene would rebuild, AppKit would
    /// refresh the item again, and the app would spin at 100% CPU.
    var showMenuBarBinding: Binding<Bool> {
        Binding(
            get: { self.showMenuBar },
            set: { newValue in
                guard newValue != self.showMenuBar else { return }
                self.showMenuBar = newValue
                UserDefaults.standard.set(newValue, forKey: Self.showMenuBarKey)
            }
        )
    }

    private static let showMenuBarKey = "app.showMenuBar"

    /// Light, dark or following macOS; stored in `UserDefaults`, light by default.
    private(set) var themeMode: ThemeMode

    /// Writes only real changes, like `showMenuBarBinding`.
    var themeBinding: Binding<ThemeMode> {
        Binding(
            get: { self.themeMode },
            set: { newValue in
                guard newValue != self.themeMode else { return }
                self.themeMode = newValue
                UserDefaults.standard.set(newValue.rawValue, forKey: ThemeMode.storageKey)
                self.applyTheme()
            }
        )
    }

    /// Tiếng Việt or English; stored in `UserDefaults`, Vietnamese by default. Views showing an
    /// `L(...)` text redraw on their own when it changes.
    var languageBinding: Binding<AppLanguage> {
        Binding(
            get: { Localization.shared.language },
            set: { newValue in
                guard newValue != Localization.shared.language else { return }
                Localization.shared.language = newValue
                UserDefaults.standard.set(newValue.rawValue, forKey: AppLanguage.storageKey)
            }
        )
    }

    /// Restyles every window, dialog and menu of the app.
    func applyTheme() {
        NSApp.appearance = themeMode.appearance
    }

    init(features: [any Feature]) {
        self.features = features
        selectedFeatureID = features.first?.id
        showMenuBar = UserDefaults.standard.object(forKey: Self.showMenuBarKey) as? Bool ?? true
        themeMode = ThemeMode.stored(UserDefaults.standard.string(forKey: ThemeMode.storageKey))
    }

    /// The first feature that offers a menu bar section.
    var menuBarProvider: (any MenuBarProviding)? {
        features.lazy.compactMap { $0 as? any MenuBarProviding }.first
    }

    /// Starts each feature's background work once, independent of any window, so monitoring
    /// keeps running while the main window is closed.
    func start() {
        guard !hasStarted else { return }
        hasStarted = true
        for feature in features {
            Task { await feature.start() }
        }
    }

    /// Brings the main window to the front on the given feature. Called from outside SwiftUI
    /// (notification click), where `openWindow` is not available.
    func show(featureID: String?) {
        if let featureID, features.contains(where: { $0.id == featureID }) {
            selectedFeatureID = featureID
        }
        NSApp.activate(ignoringOtherApps: true)
        let hasWindow = NSApp.windows.contains { $0.isVisible && $0.canBecomeMain }
        if !hasWindow {
            // Same as clicking the Dock icon: SwiftUI reopens the main window.
            NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: NSWorkspace.OpenConfiguration())
        }
    }
}
