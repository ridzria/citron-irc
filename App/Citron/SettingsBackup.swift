import AppKit
import UniformTypeIdentifiers

/// File → Export Settings… / Import Settings…: a `.citronsettings` file (JSON)
/// with the server list, appearance and custom themes. Never passwords —
/// those stay in the Keychain and are entered again after importing.
struct SettingsBackup: Codable {
    static let fileType = UTType(exportedAs: "io.github.ridzria.citron.settings", conformingTo: .json)
    static let formatName = "citron-settings"

    var format = Self.formatName
    var version = 1
    var exportedAt = Date()
    var appVersion = ServerSettings.appVersion
    var servers: [ServerSettings]
    var appearance: AppearanceStore.Saved
    var customThemes: [Theme]
    var logRestoreCount: Int?

    enum BackupError: LocalizedError {
        case notCitronSettings
        var errorDescription: String? { "That file isn't a Citron settings file." }
    }

    static func read(from url: URL) throws -> SettingsBackup {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let backup = try? decoder.decode(SettingsBackup.self, from: Data(contentsOf: url)),
              backup.format == formatName else {
            throw BackupError.notCitronSettings
        }
        return backup
    }

    func write(to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: url, options: .atomic)
    }
}

/// The panels and questions around export and import.
@MainActor
enum SettingsBackupUI {
    static func exportSettings(model: AppModel) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [SettingsBackup.fileType]
        panel.nameFieldStringValue = "Citron Settings.citronsettings"
        panel.message = "Servers, appearance and custom themes. Passwords are not included."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try model.makeSettingsBackup().write(to: url)
        } catch {
            show("Couldn't export settings", error.localizedDescription)
        }
    }

    static func importSettings(model: AppModel) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        // Any file: a downloaded copy may not carry the type yet; we check the contents.
        panel.message = "Choose a Citron settings file (.citronsettings)"
        guard panel.runModal() == .OK, let url = panel.url else { return }

        let backup: SettingsBackup
        do {
            backup = try SettingsBackup.read(from: url)
        } catch {
            show("Couldn't import settings", error.localizedDescription)
            return
        }

        let ask = NSAlert()
        ask.messageText = "Import \(backup.servers.count) server\(backup.servers.count == 1 ? "" : "s") and appearance?"
        ask.informativeText = "Add: keeps your current servers and adds the new ones (servers you already have are skipped).\nReplace: removes your current servers first.\n\nPasswords aren't in the file — enter them in Server Properties (⌘U) afterwards."
        ask.addButton(withTitle: "Add")
        ask.addButton(withTitle: "Replace…")
        ask.addButton(withTitle: "Cancel")
        let answer = ask.runModal()
        if answer == .alertThirdButtonReturn { return }
        let replace = answer == .alertSecondButtonReturn

        if replace {
            let confirm = NSAlert()
            confirm.alertStyle = .warning
            confirm.messageText = "Replace all servers?"
            confirm.informativeText = "Your current \(model.servers.count) server(s) and their saved passwords will be removed. You can't undo this."
            confirm.addButton(withTitle: "Replace")
            confirm.addButton(withTitle: "Cancel")
            guard confirm.runModal() == .alertFirstButtonReturn else { return }
        }

        let added = model.applySettingsBackup(backup, replace: replace)
        if added == 0 {
            show("No new servers", "All the servers in that file are already in Citron. Appearance and themes were updated.")
        } else {
            show(
                added == 1 ? "Imported 1 server" : "Imported \(added) servers",
                "Appearance and themes were updated too. Enter any passwords in Server Properties (⌘U) before connecting."
            )
        }
    }

    private static func show(_ title: String, _ text: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.runModal()
    }
}
