import SwiftUI

@main
struct DiskCleanerApp: App {
    static let mainWindowID = "main"

    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    private static var hasMenuBarItem: Bool {
        FeatureFlags.backgroundMonitoring && !AppDelegate.isRunningTests
    }

    var body: some Scene {
        Window("DiskCleaner", id: Self.mainWindowID) {
            if AppDelegate.isRunningTests {
                Text(L("Đang chạy test", "Running tests"))
            } else {
                RootView(state: delegate.state)
                    .frame(minWidth: 980, minHeight: 600)
            }
        }
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(after: .toolbar) {
                ThemeMenu(state: delegate.state)
                LanguageMenu(state: delegate.state)
                MenuBarToggle(state: delegate.state)
            }
        }

        MenuBarExtra(isInserted: Self.hasMenuBarItem ? delegate.state.showMenuBarBinding : .constant(false)) {
            MenuBarPanel(state: delegate.state)
        } label: {
            if let provider = delegate.state.menuBarProvider, let title = provider.menuBarTitle {
                Image(systemName: provider.menuBarSystemImage)
                Text(title)
            } else {
                Image(systemName: delegate.state.menuBarProvider?.menuBarSystemImage ?? "internaldrive")
            }
        }
        .menuBarExtraStyle(.window)
    }
}
