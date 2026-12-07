import AppKit
import UserNotifications

/// macOS notifications for mentions and private messages. Clicking one
/// brings Citron forward on that conversation.
@MainActor
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    /// Called with the conversation to show when a notification is clicked.
    var onOpen: ((BufferRef) -> Void)?

    override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    /// `sound`: "" silent, "Default" the notification sound, or a macOS
    /// sound name (played here; notifications can't use system sounds).
    /// Reports true when Citron's notifications are turned off in System
    /// Settings (not when a Focus is on — macOS keeps that private).
    func checkBlocked(_ completion: @escaping @MainActor (Bool) -> Void) {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            let blocked = settings.authorizationStatus == .denied
                || (settings.authorizationStatus == .authorized
                    && settings.alertSetting == .disabled
                    && settings.notificationCenterSetting == .disabled)
            Task { @MainActor in completion(blocked) }
        }
    }

    func post(title: String, body: String, ref: BufferRef, sound: String = "Default") {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = sound == "Default" ? .default : nil
        EventSettings.play(sound)
        content.threadIdentifier = "\(ref.serverID.uuidString)/\(ref.bufferID)"
        content.userInfo = ["server": ref.serverID.uuidString, "buffer": ref.bufferID]
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    /// Dock badge through the notification system (newer macOS honours this
    /// together with System Settings → Notifications → Citron → Badges).
    func setBadge(_ count: Int) {
        UNUserNotificationCenter.current().setBadgeCount(count) { _ in }
        NSApplication.shared.dockTile.badgeLabel = count > 0 ? "\(count)" : nil
    }

    // Show banners even while Citron is in front (we only post for windows
    // you are not looking at).
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let info = response.notification.request.content.userInfo
        guard let server = info["server"] as? String,
              let serverID = UUID(uuidString: server),
              let bufferID = info["buffer"] as? String else { return }
        await MainActor.run {
            NSApplication.shared.activate()
            self.onOpen?(BufferRef(serverID: serverID, bufferID: bufferID))
        }
    }
}
