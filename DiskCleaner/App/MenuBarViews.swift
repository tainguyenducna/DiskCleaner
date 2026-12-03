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
            Toggle(L("Hiện trên thanh menu", "Show in menu bar"), isOn: state.showMenuBarBinding)
            Toggle(L("Mở cùng macOS", "Open at login"), isOn: Binding(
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
                Button(L("Mở DiskCleaner", "Open DiskCleaner")) {
                    openWindow(id: DiskCleanerApp.mainWindowID)
                    state.show(featureID: state.menuBarProvider?.id)
                }
                .keyboardShortcut(.defaultAction)
                Spacer()
                Button(L("Thoát", "Quit")) { NSApp.terminate(nil) }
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
        Picker(L("Giao diện", "Appearance"), selection: state.themeBinding) {
            ForEach(ThemeMode.allCases) { Text($0.title).tag($0) }
        }
    }
}

/// "View → Ngôn ngữ" submenu.
struct LanguageMenu: View {
    let state: AppState

    var body: some View {
        Picker(L("Ngôn ngữ", "Language"), selection: state.languageBinding) {
            ForEach(AppLanguage.allCases) { Text($0.title).tag($0) }
        }
    }
}

/// "View" menu item. A view of its own so it re-reads `AppState` when the setting changes;
/// a toggle built directly inside `.commands` keeps showing the value it was created with.
struct MenuBarToggle: View {
    let state: AppState

    var body: some View {
        if FeatureFlags.backgroundMonitoring {
            Toggle(L("Hiện % RAM trên thanh menu", "Show RAM % in menu bar"), isOn: state.showMenuBarBinding)
        }
    }
}
