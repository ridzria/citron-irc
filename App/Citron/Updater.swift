import AppKit
import Observation
import Sparkle

/// Software updates with Sparkle: Citron → Check for Updates…, and
/// Settings → General → "Check for updates automatically".
///
/// Sparkle reads the feed (SUFeedURL in Info.plist, on the website) and
/// verifies every update with the EdDSA public key (SUPublicEDKey) before
/// installing it. On the second launch Sparkle asks once whether to check
/// automatically; nothing is sent except the request for the feed.
///
/// Off in Debug builds (Xcode) and demo mode, so a development build never
/// offers to replace itself.
@MainActor
@Observable
final class Updater {
    static let shared = Updater()

    /// nil when updates are off (Debug, demo mode).
    @ObservationIgnored private let controller: SPUStandardUpdaterController?

    /// The "this beta is a few months old" bar above the conversation.
    private(set) var showsOldBuildReminder = false

    private init() {
        #if DEBUG
        controller = nil
        #else
        controller = DemoData.isActive
            ? nil
            : SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
        #endif
        refreshOldBuildReminder()
    }

    /// Whether this build can update itself.
    var isAvailable: Bool { controller != nil }

    func checkForUpdates() {
        guard let controller else {
            let alert = NSAlert()
            alert.messageText = "Updates are off in this build"
            alert.informativeText = "Development and demo builds don't update themselves. Download Citron from the website to get updates."
            alert.runModal()
            return
        }
        controller.checkForUpdates(nil)
    }

    var automaticallyChecks: Bool {
        get { controller?.updater.automaticallyChecksForUpdates ?? false }
        set {
            controller?.updater.automaticallyChecksForUpdates = newValue
            refreshOldBuildReminder()
        }
    }

    // MARK: - Old build reminder

    /// Shown only when this copy is more than 90 days old *and* automatic
    /// checks are off (with them on, Sparkle already offers new versions).
    /// "Not Now" hides it for 30 days. It never blocks anything.
    static let reminderAge: TimeInterval = 90 * 24 * 3600
    static let reminderSnooze: TimeInterval = 30 * 24 * 3600
    private static let snoozedUntilKey = "updates.oldBuildReminderSnoozedUntil"

    /// When this copy was built: `CitronBuildDate` in Info.plist, an ISO 8601
    /// string set by scripts/make-dmg.sh (`CITRON_BUILD_DATE`); empty in Xcode
    /// builds.
    static var buildDate: Date? {
        guard let text = Bundle.main.object(forInfoDictionaryKey: "CitronBuildDate") as? String,
              !text.isEmpty else { return nil }
        return try? Date(text, strategy: .iso8601)
    }

    func refreshOldBuildReminder() {
        guard isAvailable, !automaticallyChecks, let built = Self.buildDate else {
            showsOldBuildReminder = false
            return
        }
        let snoozedUntil = UserDefaults.standard.object(forKey: Self.snoozedUntilKey) as? Date ?? .distantPast
        showsOldBuildReminder = Date().timeIntervalSince(built) > Self.reminderAge && Date() > snoozedUntil
    }

    func snoozeOldBuildReminder() {
        UserDefaults.standard.set(Date().addingTimeInterval(Self.reminderSnooze), forKey: Self.snoozedUntilKey)
        showsOldBuildReminder = false
    }
}
