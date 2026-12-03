import AppKit
import UserNotifications

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    /// Unit tests run inside the app; nothing is started or shown meanwhile.
    static let isRunningTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    let state = AppState(features: FeatureRegistry.makeAll())

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard !Self.isRunningTests else { return }
        state.applyTheme()
        guard FeatureFlags.backgroundMonitoring else { return }
        UNUserNotificationCenter.current().delegate = self
        state.start()
    }

    /// With background monitoring, closing the window keeps the menu bar item and the alerts
    /// running. Without it, there is nothing left to do, so the app quits.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !FeatureFlags.backgroundMonitoring
    }

    // MARK: - Notifications

    /// Shows banners even while DiskCleaner is the active app.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    /// A click opens the main window on the feature that posted the notification.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let featureID = response.notification.request.content.userInfo[UserNotifier.featureIDKey] as? String
        await MainActor.run { state.show(featureID: featureID) }
    }
}
