/// A colour from mIRC formatting: one of the 99 numbered colours or an RGB hex colour.
public enum IRCColor: Sendable, Hashable {
    /// 0–98. 0–15 are the classic mIRC colours.
    case palette(Int)
    /// 0xRRGGBB, from the `\u{04}` hex colour code.
    case rgb(UInt32)
}

/// Text style in effect for a run of characters.
public struct IRCTextStyle: Sendable, Hashable {
    public var bold = false
    public var italic = false
    public var underline = false
    public var strikethrough = false
    public var monospace = false
    public var reverse = false
    public var foreground: IRCColor?
    public var background: IRCColor?

    public init() {}
}

/// A piece of message text with one style.
public struct IRCStyledRun: Sendable, Hashable {
    public var text: String
    public var style: IRCTextStyle

    public init(text: String, style: IRCTextStyle) {
        self.text = text
        self.style = style
    }
}

/// mIRC text formatting codes (https://modern.ircdocs.horse/formatting):
/// `\u{02}` bold, `\u{1D}` italic, `\u{1F}` underline, `\u{1E}` strikethrough,
/// `\u{11}` monospace, `\u{16}` reverse, `\u{03}fg[,bg]` colour,
/// `\u{04}RRGGBB[,RRGGBB]` hex colour, `\u{0F}` reset.
public enum IRCFormatting {
    /// Splits text into styled runs, removing the control codes.
    public static func parse(_ text: String) -> [IRCStyledRun] {
        let scalars = Array(text.unicodeScalars)
        var runs: [IRCStyledRun] = []
        var style = IRCTextStyle()
        var current = String.UnicodeScalarView()
        var index = 0

        func flush() {
            guard !current.isEmpty else { return }
            runs.append(IRCStyledRun(text: String(current), style: style))
            current = String.UnicodeScalarView()
        }

        while index < scalars.count {
            let scalar = scalars[index]
            switch scalar.value {
            case 0x02: flush(); style.bold.toggle(); index += 1
            case 0x1D: flush(); style.italic.toggle(); index += 1
            case 0x1F: flush(); style.underline.toggle(); index += 1
            case 0x1E: flush(); style.strikethrough.toggle(); index += 1
            case 0x11: flush(); style.monospace.toggle(); index += 1
            case 0x16: flush(); style.reverse.toggle(); index += 1
            case 0x0F: flush(); style = IRCTextStyle(); index += 1

            case 0x03:
                flush()
                index += 1
                let (foreground, foregroundLength) = number(in: scalars, at: index)
                guard let foreground else {
                    style.foreground = nil
                    style.background = nil
                    continue
                }
                index += foregroundLength
                style.foreground = paletteColor(foreground)
                if index + 1 < scalars.count, scalars[index] == ",", isDigit(scalars[index + 1]) {
                    let (background, backgroundLength) = number(in: scalars, at: index + 1)
                    if let background {
                        style.background = paletteColor(background)
                        index += 1 + backgroundLength
                    }
                }

            case 0x04:
                flush()
                index += 1
                guard let foreground = hex(in: scalars, at: index) else {
                    style.foreground = nil
                    style.background = nil
                    continue
                }
                index += 6
                style.foreground = .rgb(foreground)
                if index < scalars.count, scalars[index] == ",", let background = hex(in: scalars, at: index + 1) {
                    style.background = .rgb(background)
                    index += 7
                }

            default:
                current.append(scalar)
                index += 1
            }
        }
        flush()
        return runs
    }

    /// A piece of the original text (including its control codes), for
    /// showing formatting live in the message box. Ranges are UTF-16 offsets
    /// into the original string, so they map straight onto an NSTextView.
    public struct AnnotatedRun: Sendable, Hashable {
        public var location: Int
        public var length: Int
        public var style: IRCTextStyle
        /// True for a formatting code (with its colour digits), false for text.
        public var isCode: Bool
    }

    /// The whole text split into codes and styled text, nothing removed.
    public static func annotate(_ text: String) -> [AnnotatedRun] {
        let scalars = Array(text.unicodeScalars)
        var runs: [AnnotatedRun] = []
        var style = IRCTextStyle()
        var index = 0
        var offset = 0 // UTF-16 offset of scalars[index]

        func width(_ from: Int, _ to: Int) -> Int {
            scalars[from..<to].reduce(0) { $0 + $1.utf16.count }
        }
        func add(_ start: Int, _ end: Int, isCode: Bool) {
            let length = width(start, end)
            guard length > 0 else { return }
            if !isCode, let last = runs.last, !last.isCode, last.style == style,
               last.location + last.length == offset {
                runs[runs.count - 1].length += length
            } else {
                runs.append(AnnotatedRun(location: offset, length: length, style: style, isCode: isCode))
            }
            offset += length
        }

        while index < scalars.count {
            let start = index
            switch scalars[index].value {
            case 0x02: style.bold.toggle(); index += 1; add(start, index, isCode: true)
            case 0x1D: style.italic.toggle(); index += 1; add(start, index, isCode: true)
            case 0x1F: style.underline.toggle(); index += 1; add(start, index, isCode: true)
            case 0x1E: style.strikethrough.toggle(); index += 1; add(start, index, isCode: true)
            case 0x11: style.monospace.toggle(); index += 1; add(start, index, isCode: true)
            case 0x16: style.reverse.toggle(); index += 1; add(start, index, isCode: true)
            case 0x0F: style = IRCTextStyle(); index += 1; add(start, index, isCode: true)
            case 0x03:
                index += 1
                let (foreground, foregroundLength) = number(in: scalars, at: index)
                if let foreground {
                    index += foregroundLength
                    style.foreground = paletteColor(foreground)
                    if index + 1 < scalars.count, scalars[index] == ",", isDigit(scalars[index + 1]) {
                        let (background, backgroundLength) = number(in: scalars, at: index + 1)
                        if let background {
                            style.background = paletteColor(background)
                            index += 1 + backgroundLength
                        }
                    }
                } else {
                    style.foreground = nil
                    style.background = nil
                }
                add(start, index, isCode: true)
            case 0x04:
                index += 1
                if let foreground = hex(in: scalars, at: index) {
                    index += 6
                    style.foreground = .rgb(foreground)
                    if index < scalars.count, scalars[index] == ",", let background = hex(in: scalars, at: index + 1) {
                        style.background = .rgb(background)
                        index += 7
                    }
                } else {
                    style.foreground = nil
                    style.background = nil
                }
                add(start, index, isCode: true)
            default:
                var end = index + 1
                while end < scalars.count, !isCodeScalar(scalars[end]) { end += 1 }
                index = end
                add(start, end, isCode: false)
            }
        }
        return runs
    }

    private static func isCodeScalar(_ scalar: Unicode.Scalar) -> Bool {
        [0x02, 0x03, 0x04, 0x0F, 0x11, 0x16, 0x1D, 0x1E, 0x1F].contains(scalar.value)
    }

    /// The 16 classic mIRC colour names (0–15), for the colour palette.
    public static let colorNames = [
        "White", "Black", "Navy", "Green", "Red", "Maroon", "Purple", "Orange",
        "Yellow", "Light green", "Teal", "Cyan", "Blue", "Pink", "Grey", "Light grey",
    ]

    /// The text without any formatting codes.
    public static func strip(_ text: String) -> String {
        parse(text).map(\.text).joined()
    }

    // MARK: - Private

    private static func isDigit(_ scalar: Unicode.Scalar) -> Bool {
        scalar.value >= 0x30 && scalar.value <= 0x39
    }

    /// Up to two digits.
    private static func number(in scalars: [Unicode.Scalar], at start: Int) -> (Int?, Int) {
        var value = 0
        var length = 0
        while length < 2, start + length < scalars.count, isDigit(scalars[start + length]) {
            value = value * 10 + Int(scalars[start + length].value - 0x30)
            length += 1
        }
        return length == 0 ? (nil, 0) : (value, length)
    }

    private static func hex(in scalars: [Unicode.Scalar], at start: Int) -> UInt32? {
        guard start + 6 <= scalars.count else { return nil }
        let text = String(String.UnicodeScalarView(scalars[start..<start + 6]))
        return UInt32(text, radix: 16)
    }

    /// 99 means "default colour".
    private static func paletteColor(_ number: Int) -> IRCColor? {
        number == 99 ? nil : .palette(number)
    }
}
