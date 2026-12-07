import AppKit
import SessionKit

/// One row of Settings → Notifications → Events.
struct EventSetting: Codable, Equatable {
    var notify: Bool
    /// "" = no sound, "Default" = the notification sound, else a macOS sound name.
    var sound: String
}

/// Settings → Notifications → Events, like LimeChat's Preferences → Event.
enum EventSettings {
    private static let key = "events.v1"
    static let bounceKey = "events.bounceOnPrivateMessage"
    static let quietKey = "events.quietWhileActive"
    static let autoJoinKey = "events.joinWhenInvited"

    /// macOS's built-in alert sounds (/System/Library/Sounds).
    static let sounds = ["Basso", "Blow", "Bottle", "Frog", "Funk", "Glass", "Hero", "Morse",
                         "Ping", "Pop", "Purr", "Sosumi", "Submarine", "Tink"]

    static func title(_ kind: ChatEvent.Kind) -> String {
        switch kind {
        case .highlight: "Highlight (your nickname or a highlight word)"
        case .newPrivateMessage: "New private message"
        case .privateMessage: "Private message"
        case .privateNotice: "Private notice"
        case .channelMessage: "Channel message"
        case .channelNotice: "Channel notice"
        case .kicked: "Kicked"
        case .invited: "Invited"
        case .loggedIn: "Logged in"
        case .disconnected: "Disconnected"
        }
    }

    /// What Citron did before this setting existed: mentions and private messages notify.
    static func defaultSetting(_ kind: ChatEvent.Kind) -> EventSetting {
        switch kind {
        case .highlight, .newPrivateMessage, .privateMessage: EventSetting(notify: true, sound: "Default")
        case .invited, .kicked: EventSetting(notify: true, sound: "")
        default: EventSetting(notify: false, sound: "")
        }
    }

    static var all: [ChatEvent.Kind: EventSetting] {
        get {
            let saved = UserDefaults.standard.data(forKey: key)
                .flatMap { try? JSONDecoder().decode([String: EventSetting].self, from: $0) } ?? [:]
            return Dictionary(uniqueKeysWithValues: ChatEvent.Kind.allCases.map { kind in
                (kind, saved[kind.rawValue] ?? defaultSetting(kind))
            })
        }
        set {
            let raw = Dictionary(uniqueKeysWithValues: newValue.map { ($0.key.rawValue, $0.value) })
            if let data = try? JSONEncoder().encode(raw) {
                UserDefaults.standard.set(data, forKey: key)
            }
        }
    }

    static func setting(for kind: ChatEvent.Kind) -> EventSetting {
        all[kind] ?? defaultSetting(kind)
    }

    static var bounceOnPrivateMessage: Bool { UserDefaults.standard.object(forKey: bounceKey) as? Bool ?? true }
    static var quietWhileActive: Bool { UserDefaults.standard.object(forKey: quietKey) as? Bool ?? false }
    static var joinWhenInvited: Bool { UserDefaults.standard.object(forKey: autoJoinKey) as? Bool ?? false }

    /// Plays a macOS sound by name (no-op for "" and "Default").
    @MainActor
    static func play(_ sound: String) {
        guard !sound.isEmpty, sound != "Default" else { return }
        NSSound(named: NSSound.Name(sound))?.play()
    }
}

/// One entry in the Mentions window.
struct Mention: Identifiable, Equatable {
    let id = UUID()
    let ref: BufferRef
    let serverName: String
    let bufferName: String
    let nick: String
    let text: String
    let date: Date
    let isPrivate: Bool
}
