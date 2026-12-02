import Foundation

/// Errors thrown when a line cannot be parsed as an IRC message.
public enum IRCParseError: Error, Sendable, Equatable {
    /// The line was empty (or only a line ending).
    case empty
    /// The line had tags and/or a source but no command.
    case missingCommand
}

/// A single IRC protocol message, including IRCv3 message tags.
///
/// Wire format (see https://modern.ircdocs.horse and the IRCv3 message-tags spec):
///
///     [@tags SPACE] [:source SPACE] COMMAND [params...] [:trailing]
public struct IRCMessage: Sendable, Hashable {
    /// IRCv3 message tags. Tags without a value have an empty string.
    public var tags: [String: String]
    /// Who sent the message (`nick!user@host` or a server name), if present.
    public var source: IRCSource?
    /// Command or three-digit numeric, normalised to uppercase.
    public var command: String
    /// Parameters, with the trailing parameter (if any) as the last element.
    public var params: [String]

    public init(
        tags: [String: String] = [:],
        source: IRCSource? = nil,
        command: String,
        params: [String] = []
    ) {
        self.tags = tags
        self.source = source
        self.command = command.uppercased()
        self.params = params
    }

    /// Parses one line from the server. A trailing CR/LF is ignored.
    public init(parsing line: some StringProtocol) throws {
        var rest = Substring(line)
        while rest.last?.isNewline == true { rest.removeLast() }
        guard !rest.isEmpty else { throw IRCParseError.empty }

        // Tags
        var tags: [String: String] = [:]
        if rest.first == "@" {
            let end = rest.firstIndex(of: " ") ?? rest.endIndex
            let tagPart = rest[rest.index(after: rest.startIndex)..<end]
            for item in tagPart.split(separator: ";") {
                if let eq = item.firstIndex(of: "=") {
                    let key = String(item[..<eq])
                    guard !key.isEmpty else { continue }
                    tags[key] = Self.unescapeTagValue(item[item.index(after: eq)...])
                } else {
                    tags[String(item)] = ""
                }
            }
            rest = rest[end...]
        }
        rest = rest.drop(while: { $0 == " " })

        // Source
        var source: IRCSource?
        if rest.first == ":" {
            let end = rest.firstIndex(of: " ") ?? rest.endIndex
            source = IRCSource(String(rest[rest.index(after: rest.startIndex)..<end]))
            rest = rest[end...].drop(while: { $0 == " " })
        }

        // Command
        let commandEnd = rest.firstIndex(of: " ") ?? rest.endIndex
        let command = rest[..<commandEnd]
        guard !command.isEmpty else { throw IRCParseError.missingCommand }
        rest = rest[commandEnd...]

        // Parameters
        var params: [String] = []
        while true {
            rest = rest.drop(while: { $0 == " " })
            guard let first = rest.first else { break }
            if first == ":" {
                params.append(String(rest.dropFirst()))
                break
            }
            let end = rest.firstIndex(of: " ") ?? rest.endIndex
            params.append(String(rest[..<end]))
            rest = rest[end...]
        }

        self.init(tags: tags, source: source, command: String(command), params: params)
    }

    /// The message encoded for sending, without the trailing CR LF.
    /// Tags are written in sorted key order so output is deterministic.
    public var serialized: String {
        var parts: [String] = []
        if !tags.isEmpty {
            let encoded = tags.keys.sorted().map { key -> String in
                let value = tags[key] ?? ""
                return value.isEmpty ? key : "\(key)=\(Self.escapeTagValue(value))"
            }
            parts.append("@" + encoded.joined(separator: ";"))
        }
        if let source {
            parts.append(":" + source.raw)
        }
        parts.append(command)
        for (index, param) in params.enumerated() {
            let isLast = index == params.count - 1
            if isLast, param.isEmpty || param.hasPrefix(":") || param.contains(" ") {
                parts.append(":" + param)
            } else {
                parts.append(param)
            }
        }
        return parts.joined(separator: " ")
    }

    /// The IRCv3 `server-time` tag, if present and valid.
    public var serverTime: Date? {
        guard let value = tags["time"] else { return nil }
        if let date = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(value) {
            return date
        }
        return try? Date.ISO8601FormatStyle().parse(value)
    }

    // MARK: - Tag value escaping (IRCv3 message-tags)

    static func unescapeTagValue(_ value: Substring) -> String {
        var output = ""
        var iterator = value.unicodeScalars.makeIterator()
        while let scalar = iterator.next() {
            guard scalar == "\\" else {
                output.unicodeScalars.append(scalar)
                continue
            }
            // A lone backslash at the end is dropped.
            guard let next = iterator.next() else { break }
            switch next {
            case ":": output.unicodeScalars.append(";")
            case "s": output.unicodeScalars.append(" ")
            case "\\": output.unicodeScalars.append("\\")
            case "r": output.unicodeScalars.append("\r")
            case "n": output.unicodeScalars.append("\n")
            default: output.unicodeScalars.append(next)
            }
        }
        return output
    }

    static func escapeTagValue(_ value: String) -> String {
        var output = ""
        for scalar in value.unicodeScalars {
            switch scalar {
            case ";": output += "\\:"
            case " ": output += "\\s"
            case "\\": output += "\\\\"
            case "\r": output += "\\r"
            case "\n": output += "\\n"
            default: output.unicodeScalars.append(scalar)
            }
        }
        return output
    }
}

extension IRCMessage: CustomStringConvertible {
    public var description: String { serialized }
}
