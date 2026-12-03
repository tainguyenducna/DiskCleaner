import SwiftUI

/// Panel under the menu bar item: the feature's section, then app-wide controls.
struct MenuBarPanel: View {
    let state: AppState
    @Environment(\.openWindow) private var openWindow
    @State private var launchAtLogin = LaunchAtLogin.isEnabled
    @State private var launchError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let provider = state.menuBarProvider {
                provider.makeMenuBarSection()
            }
            Divider()
            Toggle("Hiện trên thanh menu", isOn: state.showMenuBarBinding)
            Toggle("Mở cùng macOS", isOn: Binding(
                get: { launchAtLogin },
                set: { newValue in
                    do {
                        try LaunchAtLogin.set(newValue)
                        launchError = nil
                    } catch {
                        launchError = error.localizedDescription
                    }
                    launchAtLogin = LaunchAtLogin.isEnabled
                }
            ))
            if let launchError {
                Text(launchError).font(.caption).foregroundStyle(.red)
            }
            Divider()
            HStack {
                Button("Mở DiskCleaner") {
                    openWindow(id: DiskCleanerApp.mainWindowID)
                    state.show(featureID: state.menuBarProvider?.id)
                }
                .keyboardShortcut(.defaultAction)
                Spacer()
                Button("Thoát") { NSApp.terminate(nil) }
            }
        }
        .toggleStyle(.checkbox)
        .padding(14)
        .frame(width: 340)
        .onAppear { launchAtLogin = LaunchAtLogin.isEnabled }
    }
}

/// "View → Giao diện" submenu. A view of its own so the checkmark follows `AppState`.
struct ThemeMenu: View {
    let state: AppState

    var body: some View {
        Picker("Giao diện", selection: state.themeBinding) {
            ForEach(ThemeMode.allCases) { Text($0.title).tag($0) }
        }
    }
}

/// "View" menu item. A view of its own so it re-reads `AppState` when the setting changes;
/// a toggle built directly inside `.commands` keeps showing the value it was created with.
struct MenuBarToggle: View {
    let state: AppState

    var body: some View {
        if FeatureFlags.backgroundMonitoring {
            Toggle("Hiện % RAM trên thanh menu", isOn: state.showMenuBarBinding)
        }
    }
}
