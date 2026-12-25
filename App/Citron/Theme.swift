import AppKit
import Foundation
import Observation
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Theme

/// Colours and font for the message area. A nil colour means "use the
/// system colour" (follows Light/Dark mode).
struct Theme: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var background: String? = nil
    var text: String? = nil
    /// Joins, parts, quits, modes, info lines.
    var events: String? = nil
    var timestamp: String? = nil
    var link: String? = nil
    /// Background of lines that mention you.
    var highlight: String? = nil
    var ownNick: String? = nil
    var notice: String? = nil
    var error: String? = nil
    /// Colours for other people's nicknames (nil = Citron's default palette).
    var nickColors: [String]? = nil
    /// nil = system font, "monospaced" = system monospaced, otherwise a font family name.
    var fontName: String? = nil
    var fontSize: Double = 13

    /// `.citrontheme` files (JSON) for Settings → Import / Export.
    /// Declared in Info.plist (UTExportedTypeDeclarations) so macOS knows the type.
    static let fileType = UTType(exportedAs: "com.ridzria.citron.theme", conformingTo: .json)

    static let citron = Theme(id: "citron", name: "Citron (follows macOS)")

    static let matrix = Theme(
        id: "matrix", name: "Matrix",
        background: "#000000", text: "#00FF41", events: "#008F11", timestamp: "#006B0D",
        link: "#39FF14", highlight: "#003B10", ownNick: "#ADFF2F", notice: "#7CFC00", error: "#FF3B30",
        nickColors: ["#00FF41", "#39FF14", "#7CFC00", "#00C853", "#64DD17", "#B2FF59"],
        fontName: "monospaced", fontSize: 13
    )

    static let mircClassic = Theme(
        id: "mirc", name: "mIRC Classic",
        background: "#FFFFFF", text: "#000000", events: "#009300", timestamp: "#7F7F7F",
        link: "#0000FC", highlight: "#FFF59D", ownNick: "#000000", notice: "#7F0000", error: "#FC0000",
        nickColors: ["#00007F", "#009300", "#FF0000", "#7F0000", "#9C009C", "#FC7F00", "#009393", "#0000FC", "#FF00FF", "#7F7F7F"],
        fontName: "monospaced", fontSize: 12
    )

    static let limeNight = Theme(
        id: "lime-night", name: "Lime Night",
        background: "#1B1D1A", text: "#E2E6DC", events: "#7FA36B", timestamp: "#6E7468",
        link: "#7CC4F0", highlight: "#3A3F12", ownNick: "#C6F36B", notice: "#E8B04A", error: "#FF5F56",
        nickColors: ["#9CCC65", "#4FC3F7", "#FFB74D", "#BA68C8", "#4DB6AC", "#F06292", "#D4E157", "#FFD54F"],
        fontName: nil, fontSize: 13
    )

    static let solarizedLight = Theme(
        id: "solarized-light", name: "Solarized Light",
        background: "#FDF6E3", text: "#586E75", events: "#93A1A1", timestamp: "#93A1A1",
        link: "#268BD2", highlight: "#EEE8D5", ownNick: "#6C71C4", notice: "#CB4B16", error: "#DC322F",
        nickColors: ["#B58900", "#CB4B16", "#D33682", "#6C71C4", "#268BD2", "#2AA198", "#859900"],
        fontName: nil, fontSize: 13
    )

    static let solarizedDark = Theme(
        id: "solarized-dark", name: "Solarized Dark",
        background: "#002B36", text: "#93A1A1", events: "#586E75", timestamp: "#586E75",
        link: "#268BD2", highlight: "#073642", ownNick: "#6C71C4", notice: "#CB4B16", error: "#DC322F",
        nickColors: ["#B58900", "#CB4B16", "#D33682", "#6C71C4", "#268BD2", "#2AA198", "#859900"],
        fontName: nil, fontSize: 13
    )

    static let monokai = Theme(
        id: "monokai", name: "Monokai",
        background: "#272822", text: "#F8F8F2", events: "#75715E", timestamp: "#75715E",
        link: "#66D9EF", highlight: "#49483E", ownNick: "#A6E22E", notice: "#FD971F", error: "#F92672",
        nickColors: ["#A6E22E", "#66D9EF", "#FD971F", "#AE81FF", "#E6DB74", "#F92672"],
        fontName: "monospaced", fontSize: 13
    )

    static let highContrast = Theme(
        id: "high-contrast", name: "High Contrast",
        background: "#000000", text: "#FFFFFF", events: "#C8C8C8", timestamp: "#C8C8C8",
        link: "#00FFFF", highlight: "#5A4A00", ownNick: "#FFFF00", notice: "#FFA500", error: "#FF4040",
        nickColors: ["#00FFFF", "#FFFF00", "#FF80FF", "#80FF80", "#FFA500", "#80C0FF"],
        fontName: nil, fontSize: 15
    )

    static let builtIn: [Theme] = [
        .citron, .matrix, .mircClassic, .limeNight, .solarizedLight, .solarizedDark, .monokai, .highContrast,
    ]
}

// MARK: - User choices

enum TimestampFormat: String, Codable, CaseIterable, Identifiable {
    case none, hoursMinutes, hoursMinutesSeconds
    var id: String { rawValue }
    var label: String {
        switch self {
        case .none: "Off"
        case .hoursMinutes: "14:05"
        case .hoursMinutesSeconds: "14:05:09"
        }
    }
    var dateFormat: String? {
        switch self {
        case .none: nil
        case .hoursMinutes: "HH:mm"
        case .hoursMinutesSeconds: "HH:mm:ss"
        }
    }
}

enum NickStyle: String, Codable, CaseIterable, Identifiable {
    case plain, angle, colon
    var id: String { rawValue }
    var label: String {
        switch self {
        case .plain: "nick"
        case .angle: "<nick>"
        case .colon: "nick:"
        }
    }
    func format(_ nick: String) -> String {
        switch self {
        case .plain: nick
        case .angle: "<\(nick)>"
        case .colon: "\(nick):"
        }
    }
}

enum LineSpacing: Double, Codable, CaseIterable, Identifiable {
    case compact = 0, normal = 2, relaxed = 5
    var id: Double { rawValue }
    var label: String {
        switch self {
        case .compact: "Compact"
        case .normal: "Normal"
        case .relaxed: "Relaxed"
        }
    }
}

/// Settings → Appearance. Saved in UserDefaults.
@MainActor
@Observable
final class AppearanceStore {
    static let shared = AppearanceStore()

    var themeID: String { didSet { changed() } }
    /// nil = the theme's font.
    var fontName: String? { didSet { changed() } }
    /// nil = the theme's size.
    var fontSize: Double? { didSet { changed() } }
    var lineSpacing: LineSpacing { didSet { changed() } }
    var timestampFormat: TimestampFormat { didSet { changed() } }
    var nickStyle: NickStyle { didSet { changed() } }
    var colorNicknames: Bool { didSet { changed() } }
    var showJoinsParts: Bool { didSet { changed() } }
    /// Put a ★ after your own nickname on your messages (like LimeChat).
    var markOwnNick: Bool { didSet { changed() } }
    /// Themes the user made (Duplicate / Import), saved separately.
    var customThemes: [Theme] { didSet { saveCustomThemes(); changed() } }

    /// Everything the message area needs, resolved to fonts and colours.
    private(set) var style: RenderStyle

    @ObservationIgnored private var version = 0

    var theme: Theme {
        allThemes.first { $0.id == themeID } ?? .citron
    }

    var allThemes: [Theme] { Theme.builtIn + customThemes }

    func isCustom(_ id: String) -> Bool {
        customThemes.contains { $0.id == id }
    }

    /// Settings → Appearance as saved (also used by settings export).
    struct Saved: Codable, Equatable {
        var themeID = Theme.citron.id
        var fontName: String?
        var fontSize: Double?
        var lineSpacing = LineSpacing.normal
        var timestampFormat = TimestampFormat.hoursMinutes
        var nickStyle = NickStyle.plain
        var colorNicknames = true
        var showJoinsParts = true
        var markOwnNick = true

        init() {}

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            let d = Saved()
            themeID = try c.decodeIfPresent(String.self, forKey: .themeID) ?? d.themeID
            fontName = try c.decodeIfPresent(String.self, forKey: .fontName)
            fontSize = try c.decodeIfPresent(Double.self, forKey: .fontSize)
            lineSpacing = try c.decodeIfPresent(LineSpacing.self, forKey: .lineSpacing) ?? d.lineSpacing
            timestampFormat = try c.decodeIfPresent(TimestampFormat.self, forKey: .timestampFormat) ?? d.timestampFormat
            nickStyle = try c.decodeIfPresent(NickStyle.self, forKey: .nickStyle) ?? d.nickStyle
            colorNicknames = try c.decodeIfPresent(Bool.self, forKey: .colorNicknames) ?? d.colorNicknames
            showJoinsParts = try c.decodeIfPresent(Bool.self, forKey: .showJoinsParts) ?? d.showJoinsParts
            markOwnNick = try c.decodeIfPresent(Bool.self, forKey: .markOwnNick) ?? d.markOwnNick
        }
    }

    /// The current choices, for settings export.
    var saved: Saved {
        var s = Saved()
        s.themeID = themeID
        s.fontName = fontName
        s.fontSize = fontSize
        s.lineSpacing = lineSpacing
        s.timestampFormat = timestampFormat
        s.nickStyle = nickStyle
        s.colorNicknames = colorNicknames
        s.showJoinsParts = showJoinsParts
        s.markOwnNick = markOwnNick
        return s
    }

    /// Settings import: applies appearance choices and adds (or, with
    /// `replace`, replaces) custom themes.
    func apply(_ s: Saved, themes: [Theme], replace: Bool) {
        if replace {
            customThemes = themes
        } else {
            let existing = Set(customThemes.map(\.id))
            customThemes += themes.filter { !existing.contains($0.id) }
        }
        themeID = allThemes.contains { $0.id == s.themeID } ? s.themeID : Theme.citron.id
        fontName = s.fontName
        fontSize = s.fontSize
        lineSpacing = s.lineSpacing
        timestampFormat = s.timestampFormat
        nickStyle = s.nickStyle
        colorNicknames = s.colorNicknames
        showJoinsParts = s.showJoinsParts
        markOwnNick = s.markOwnNick
    }

    private static let defaultsKey = "appearance.v1"
    private static let customThemesKey = "themes.custom.v1"

    private init() {
        let saved = UserDefaults.standard.data(forKey: Self.defaultsKey)
            .flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } ?? Saved()
        themeID = saved.themeID
        fontName = saved.fontName
        fontSize = saved.fontSize
        lineSpacing = saved.lineSpacing
        timestampFormat = saved.timestampFormat
        nickStyle = saved.nickStyle
        colorNicknames = saved.colorNicknames
        showJoinsParts = saved.showJoinsParts
        markOwnNick = saved.markOwnNick
        customThemes = UserDefaults.standard.data(forKey: Self.customThemesKey)
            .flatMap { try? JSONDecoder().decode([Theme].self, from: $0) } ?? []
        style = RenderStyle.placeholder
        style = makeStyle()
    }

    /// Back to the theme's own font and size.
    func resetFont() {
        fontName = nil
        fontSize = nil
    }

    /// View → Make Text Bigger / Smaller (9–32 pt).
    func adjustFontSize(by delta: Double) {
        fontSize = min(max((fontSize ?? theme.fontSize) + delta, 9), 32)
    }

    // MARK: Custom themes

    /// Copies the current theme into a new custom theme and selects it.
    @discardableResult
    func duplicateCurrentTheme() -> Theme {
        var copy = theme
        copy.id = "custom-\(UUID().uuidString)"
        copy.name = "\(theme.name.replacingOccurrences(of: " (follows macOS)", with: "")) copy"
        customThemes.append(copy)
        themeID = copy.id
        return copy
    }

    func saveTheme(_ theme: Theme) {
        guard let index = customThemes.firstIndex(where: { $0.id == theme.id }) else { return }
        customThemes[index] = theme
    }

    func deleteTheme(id: String) {
        customThemes.removeAll { $0.id == id }
        if themeID == id { themeID = Theme.citron.id }
    }

    /// Reads a `.citrontheme` file (JSON) and adds it as a custom theme.
    @discardableResult
    func importTheme(from url: URL) throws -> Theme {
        var theme = try JSONDecoder().decode(Theme.self, from: Data(contentsOf: url))
        if allThemes.contains(where: { $0.id == theme.id }) {
            theme.id = "custom-\(UUID().uuidString)"
        }
        customThemes.append(theme)
        themeID = theme.id
        return theme
    }

    func exportTheme(_ theme: Theme, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(theme).write(to: url, options: .atomic)
    }

    /// The style a theme would have with the current settings (editor preview).
    func previewStyle(for theme: Theme) -> RenderStyle {
        version += 1
        return RenderStyle(
            version: version,
            theme: theme,
            fontName: theme.fontName,
            fontSize: theme.fontSize,
            lineSpacing: lineSpacing.rawValue,
            timestampFormat: timestampFormat,
            nickStyle: nickStyle,
            colorNicknames: colorNicknames,
            markOwnNick: markOwnNick
        )
    }

    private func saveCustomThemes() {
        if let data = try? JSONEncoder().encode(customThemes) {
            UserDefaults.standard.set(data, forKey: Self.customThemesKey)
        }
    }

    private func changed() {
        if let data = try? JSONEncoder().encode(saved) {
            UserDefaults.standard.set(data, forKey: Self.defaultsKey)
        }
        style = makeStyle()
    }

    private func makeStyle() -> RenderStyle {
        version += 1
        let theme = theme
        return RenderStyle(
            version: version,
            theme: theme,
            fontName: fontName ?? theme.fontName,
            fontSize: fontSize ?? theme.fontSize,
            lineSpacing: lineSpacing.rawValue,
            timestampFormat: timestampFormat,
            nickStyle: nickStyle,
            colorNicknames: colorNicknames,
            markOwnNick: markOwnNick
        )
    }
}

// MARK: - Resolved style

/// A theme plus the user's choices, turned into fonts and colours.
/// `version` changes whenever anything changes, so cached logs re-render.
@MainActor
struct RenderStyle {
    let version: Int
    let font: NSFont
    let boldFont: NSFont
    let italicFont: NSFont
    let monospacedFont: NSFont
    let timeFont: NSFont
    let text: NSColor
    let events: NSColor
    let timestamp: NSColor
    let link: NSColor
    let highlight: NSColor
    let ownNick: NSColor
    let notice: NSColor
    let error: NSColor
    /// nil = no background (window default).
    let background: NSColor?
    let nickStyle: NickStyle
    /// Add " ★" after your own nickname.
    let markOwnNick: Bool
    let paragraph: NSParagraphStyle
    private let nickPalette: [NSColor]?
    private let colorNicknames: Bool
    private let timeFormatter: DateFormatter?

    static let placeholder = RenderStyle(
        version: 0, theme: .citron, fontName: nil, fontSize: 13, lineSpacing: 2,
        timestampFormat: .hoursMinutes, nickStyle: .plain, colorNicknames: true
    )

    init(
        version: Int,
        theme: Theme,
        fontName: String?,
        fontSize: Double,
        lineSpacing: Double,
        timestampFormat: TimestampFormat,
        nickStyle: NickStyle,
        colorNicknames: Bool,
        markOwnNick: Bool = true
    ) {
        self.version = version
        self.markOwnNick = markOwnNick
        let size = CGFloat(min(max(fontSize, 9), 32))
        let base: NSFont = switch fontName {
        case nil: .systemFont(ofSize: size)
        case "monospaced": .monospacedSystemFont(ofSize: size, weight: .regular)
        case let family?: NSFontManager.shared.font(withFamily: family, traits: [], weight: 5, size: size)
            ?? .systemFont(ofSize: size)
        }
        font = base
        boldFont = NSFontManager.shared.convert(base, toHaveTrait: .boldFontMask)
        italicFont = NSFontManager.shared.convert(base, toHaveTrait: .italicFontMask)
        monospacedFont = .monospacedSystemFont(ofSize: size, weight: .regular)
        timeFont = fontName == "monospaced"
            ? .monospacedSystemFont(ofSize: size - 1, weight: .regular)
            : .monospacedDigitSystemFont(ofSize: size - 1, weight: .regular)

        text = NSColor(hex: theme.text) ?? .labelColor
        events = NSColor(hex: theme.events) ?? .secondaryLabelColor
        timestamp = NSColor(hex: theme.timestamp) ?? .tertiaryLabelColor
        link = NSColor(hex: theme.link) ?? .linkColor
        highlight = NSColor(hex: theme.highlight) ?? NSColor.systemYellow.withAlphaComponent(0.22)
        ownNick = NSColor(hex: theme.ownNick) ?? .controlAccentColor
        notice = NSColor(hex: theme.notice) ?? .systemOrange
        error = NSColor(hex: theme.error) ?? .systemRed
        background = NSColor(hex: theme.background)
        nickPalette = theme.nickColors?.compactMap { NSColor(hex: $0) }
        self.colorNicknames = colorNicknames
        self.nickStyle = nickStyle

        if let format = timestampFormat.dateFormat {
            let formatter = DateFormatter()
            formatter.dateFormat = format
            timeFormatter = formatter
        } else {
            timeFormatter = nil
        }

        let paragraph = NSMutableParagraphStyle()
        if let format = timestampFormat.dateFormat {
            // Wrapped lines line up after the time column.
            let sample = format.replacingOccurrences(of: "H", with: "0")
                .replacingOccurrences(of: "m", with: "0")
                .replacingOccurrences(of: "s", with: "0") + "  "
            paragraph.headIndent = (sample as NSString).size(withAttributes: [.font: timeFont]).width
        }
        paragraph.paragraphSpacing = lineSpacing
        self.paragraph = paragraph
    }

    /// "14:05  " or nil when timestamps are off.
    func time(_ date: Date) -> String? {
        timeFormatter.map { $0.string(from: date) + "  " }
    }

    func nickColor(_ nick: String, isSelf: Bool) -> NSColor {
        if isSelf { return ownNick }
        guard colorNicknames else { return text }
        if let palette = nickPalette, !palette.isEmpty {
            return palette[NickColor.index(for: nick, count: palette.count)]
        }
        return NSColor(NickColor.color(for: nick))
    }
}

extension NSColor {
    /// "#RRGGBB" → colour; nil for nil or bad input.
    convenience init?(hex: String?) {
        guard var value = hex?.trimmingCharacters(in: .whitespaces), !value.isEmpty else { return nil }
        if value.hasPrefix("#") { value.removeFirst() }
        guard value.count == 6, let rgb = UInt32(value, radix: 16) else { return nil }
        self.init(
            srgbRed: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: 1
        )
    }
}

extension Color {
    /// "#RRGGBB" in sRGB, for saving theme colours.
    var hexString: String? {
        guard let color = NSColor(self).usingColorSpace(.sRGB) else { return nil }
        return String(
            format: "#%02X%02X%02X",
            Int((color.redComponent * 255).rounded()),
            Int((color.greenComponent * 255).rounded()),
            Int((color.blueComponent * 255).rounded())
        )
    }
}

/// Keeps mIRC colours readable: yellow on white or navy on black is nearly
/// invisible, so such a colour is darkened (light background) or lightened
/// (dark background) just enough to reach a 3:1 contrast. Colours that are
/// already readable are left exactly as sent.
enum ReadableColor {
    static let minimumContrast: CGFloat = 3

    /// `background` nil = the window's own background, which follows Light
    /// and Dark mode; the result then adapts too.
    static func adjusted(_ color: NSColor, on background: NSColor?) -> NSColor {
        if let background {
            return adjusted(color, against: background)
        }
        let light = adjusted(color, against: .white)
        let dark = adjusted(color, against: NSColor(srgbRed: 0.12, green: 0.12, blue: 0.12, alpha: 1))
        return NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
        }
    }

    static func adjusted(_ color: NSColor, against background: NSColor) -> NSColor {
        guard let fg = color.usingColorSpace(.sRGB), let bg = background.usingColorSpace(.sRGB) else { return color }
        let bgLuminance = luminance(bg)
        guard contrast(luminance(fg), bgLuminance) < minimumContrast else { return color }
        // Mix towards black on a light background, towards white on a dark one.
        let target: CGFloat = bgLuminance > 0.5 ? 0 : 1
        var mixed = fg
        for step in 1...20 {
            let amount = CGFloat(step) * 0.05
            mixed = NSColor(
                srgbRed: fg.redComponent + (target - fg.redComponent) * amount,
                green: fg.greenComponent + (target - fg.greenComponent) * amount,
                blue: fg.blueComponent + (target - fg.blueComponent) * amount,
                alpha: fg.alphaComponent
            )
            if contrast(luminance(mixed), bgLuminance) >= minimumContrast { break }
        }
        return mixed
    }

    /// WCAG relative luminance (0 = black, 1 = white).
    static func luminance(_ color: NSColor) -> CGFloat {
        func channel(_ value: CGFloat) -> CGFloat {
            value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(color.redComponent) + 0.7152 * channel(color.greenComponent)
            + 0.0722 * channel(color.blueComponent)
    }

    static func contrast(_ a: CGFloat, _ b: CGFloat) -> CGFloat {
        (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }
}

extension Color {
    /// Citron's lime, used for the # beside channels in the sidebar.
    /// Darker in Light mode so it stays readable on a pale sidebar.
    static let citronLime = Color(nsColor: NSColor(name: "citronLime") { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.69, green: 0.88, blue: 0.20, alpha: 1)  // #B0E033
            : NSColor(srgbRed: 0.36, green: 0.55, blue: 0.05, alpha: 1)  // #5C8C0D
    })
}
