import UserNotifications

/// Posts macOS notifications. The app delegate routes a click to the feature in `userInfo`.
enum UserNotifier {
    static let featureIDKey = "featureID"

    enum Permission {
        case allowed, denied, notAsked
    }

    static func permission() async -> Permission {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .authorized, .provisional: .allowed
        case .denied: .denied
        default: .notAsked
        }
    }

    /// Asks once; later calls return the stored answer without a prompt.
    @discardableResult
    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// Posts a notification. `identifier` replaces an earlier notification with the same one.
    static func post(identifier: String, title: String, body: String, featureID: String) async {
        guard await requestPermission() else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.userInfo = [featureIDKey: featureID]
        try? await UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
        )
    }
}
