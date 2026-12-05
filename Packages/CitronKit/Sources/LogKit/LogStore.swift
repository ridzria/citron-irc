import Foundation
import SQLite3

/// One saved line.
public struct LogEntry: Sendable, Hashable, Identifiable {
    public var id: Int64
    /// Server ID (UUID string).
    public var server: String
    /// Case-folded buffer ID, e.g. "#citron" or "alice".
    public var buffer: String
    /// Buffer name as shown, e.g. "#Citron".
    public var bufferName: String
    public var date: Date
    /// `ChatLine.Kind` raw value ("message", "action", "join", …).
    public var kind: String
    public var nick: String?
    /// Raw text (may contain mIRC formatting codes).
    public var text: String
    public var isSelf: Bool
    public var isHighlight: Bool

    public init(
        id: Int64 = 0,
        server: String,
        buffer: String,
        bufferName: String,
        date: Date,
        kind: String,
        nick: String?,
        text: String,
        isSelf: Bool = false,
        isHighlight: Bool = false
    ) {
        self.id = id
        self.server = server
        self.buffer = buffer
        self.bufferName = bufferName
        self.date = date
        self.kind = kind
        self.nick = nick
        self.text = text
        self.isSelf = isSelf
        self.isHighlight = isHighlight
    }
}

/// A buffer that has saved lines.
public struct LogBufferSummary: Sendable, Hashable {
    public let buffer: String
    public let bufferName: String
    public let lastDate: Date
}

public enum LogStoreError: Error, Sendable {
    case open(String)
    case statement(String)
}

/// Chat logs in one SQLite database, with full-text search (FTS5) when the
/// system SQLite supports it, and a LIKE-based fallback when it doesn't.
public actor LogStore {
    private let db: OpaquePointer
    /// True when FTS5 is available (fast word search with prefixes).
    public nonisolated let hasFullTextSearch: Bool

    public init(url: URL) throws {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        guard sqlite3_open_v2(url.path, &handle, flags, nil) == SQLITE_OK, let handle else {
            let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "unknown error"
            sqlite3_close(handle)
            throw LogStoreError.open(message)
        }
        db = handle
        try Self.exec(handle, Self.schema)
        hasFullTextSearch = (try? Self.exec(handle, Self.fullTextSchema)) != nil
    }

    // MARK: - Writing

    public func append(_ entries: [LogEntry]) {
        guard !entries.isEmpty else { return }
        try? Self.exec(db, "BEGIN")
        do {
            let statement = try prepare("""
                INSERT INTO lines(server, buffer, buffer_name, date, kind, nick, text, is_self, is_highlight)
                VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?)
                """)
            defer { sqlite3_finalize(statement) }
            for entry in entries {
                bind(statement, 1, entry.server)
                bind(statement, 2, entry.buffer)
                bind(statement, 3, entry.bufferName)
                sqlite3_bind_double(statement, 4, entry.date.timeIntervalSince1970)
                bind(statement, 5, entry.kind)
                bind(statement, 6, entry.nick)
                bind(statement, 7, entry.text)
                sqlite3_bind_int(statement, 8, entry.isSelf ? 1 : 0)
                sqlite3_bind_int(statement, 9, entry.isHighlight ? 1 : 0)
                sqlite3_step(statement)
                sqlite3_reset(statement)
            }
            try? Self.exec(db, "COMMIT")
        } catch {
            try? Self.exec(db, "ROLLBACK")
        }
    }

    /// Deletes one server's logs, or everything when `server` is nil.
    public func deleteAll(server: String? = nil) {
        if let server {
            run("DELETE FROM lines WHERE server = ?", [server])
        } else {
            run("DELETE FROM lines", [])
        }
    }

    // MARK: - Reading

    /// The last `limit` lines of a buffer, oldest first.
    public func recent(server: String, buffer: String, limit: Int) -> [LogEntry] {
        query("""
            SELECT \(Self.columns) FROM lines WHERE server = ? AND buffer = ?
            ORDER BY date DESC, id DESC LIMIT \(max(limit, 0))
            """, [server, buffer]).reversed()
    }

    /// Buffers with lines since `date`, most recent first.
    public func recentBuffers(server: String, since date: Date, limit: Int) -> [LogBufferSummary] {
        var result: [LogBufferSummary] = []
        guard let statement = try? prepare("""
            SELECT buffer, buffer_name, MAX(date) FROM lines
            WHERE server = ? AND date >= ? GROUP BY buffer ORDER BY MAX(date) DESC LIMIT \(max(limit, 0))
            """) else { return [] }
        defer { sqlite3_finalize(statement) }
        bind(statement, 1, server)
        sqlite3_bind_double(statement, 2, date.timeIntervalSince1970)
        while sqlite3_step(statement) == SQLITE_ROW {
            result.append(LogBufferSummary(
                buffer: text(statement, 0) ?? "",
                bufferName: text(statement, 1) ?? "",
                lastDate: Date(timeIntervalSince1970: sqlite3_column_double(statement, 2))
            ))
        }
        return result
    }

    /// Lines containing every word of `text` (prefix match), newest first.
    public func search(_ text: String, server: String? = nil, limit: Int = 300) -> [LogEntry] {
        let words = text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard !words.isEmpty else { return [] }
        let serverFilter = server == nil ? "" : " AND l.server = ?"
        if hasFullTextSearch {
            // Each word quoted (so punctuation can't break the query) and prefix-matched.
            let match = words.map { "\"" + $0.replacingOccurrences(of: "\"", with: "") + "\"*" }.joined(separator: " ")
            return query("""
                SELECT \(Self.qualifiedColumns("l")) FROM lines_fts f JOIN lines l ON l.id = f.rowid
                WHERE lines_fts MATCH ?\(serverFilter) ORDER BY l.date DESC LIMIT \(max(limit, 0))
                """, [match] + (server.map { [$0] } ?? []))
        }
        let likes = words.map { "%" + Self.escapeLike($0) + "%" }
        let conditions = likes.map { _ in "(l.text LIKE ? ESCAPE '\\' OR l.nick LIKE ? ESCAPE '\\')" }.joined(separator: " AND ")
        return query("""
            SELECT \(Self.qualifiedColumns("l")) FROM lines l WHERE \(conditions)\(serverFilter)
            ORDER BY l.date DESC LIMIT \(max(limit, 0))
            """, likes.flatMap { [$0, $0] } + (server.map { [$0] } ?? []))
    }

    /// Lines around a saved line (same buffer), oldest first.
    public func context(around id: Int64, before: Int, after: Int) -> [LogEntry] {
        guard let center = query("SELECT \(Self.columns) FROM lines WHERE id = ?", [String(id)]).first else { return [] }
        let earlier: [LogEntry] = query("""
            SELECT \(Self.columns) FROM lines WHERE server = ? AND buffer = ? AND id < ?
            ORDER BY id DESC LIMIT \(max(before, 0))
            """, [center.server, center.buffer, String(id)]).reversed()
        let later = query("""
            SELECT \(Self.columns) FROM lines WHERE server = ? AND buffer = ? AND id > ?
            ORDER BY id ASC LIMIT \(max(after, 0))
            """, [center.server, center.buffer, String(id)])
        return earlier + [center] + later
    }

    public func count() -> Int {
        guard let statement = try? prepare("SELECT COUNT(*) FROM lines") else { return 0 }
        defer { sqlite3_finalize(statement) }
        return sqlite3_step(statement) == SQLITE_ROW ? Int(sqlite3_column_int64(statement, 0)) : 0
    }

    // MARK: - Schema

    private static let schema = """
        PRAGMA journal_mode = WAL;
        PRAGMA synchronous = NORMAL;
        CREATE TABLE IF NOT EXISTS lines(
            id INTEGER PRIMARY KEY,
            server TEXT NOT NULL,
            buffer TEXT NOT NULL,
            buffer_name TEXT NOT NULL,
            date REAL NOT NULL,
            kind TEXT NOT NULL,
            nick TEXT,
            text TEXT NOT NULL,
            is_self INTEGER NOT NULL DEFAULT 0,
            is_highlight INTEGER NOT NULL DEFAULT 0
        );
        CREATE INDEX IF NOT EXISTS lines_by_buffer ON lines(server, buffer, date);
        CREATE INDEX IF NOT EXISTS lines_by_date ON lines(date);
        """

    private static let fullTextSchema = """
        CREATE VIRTUAL TABLE IF NOT EXISTS lines_fts USING fts5(
            text, nick, content = 'lines', content_rowid = 'id', tokenize = 'unicode61'
        );
        CREATE TRIGGER IF NOT EXISTS lines_after_insert AFTER INSERT ON lines BEGIN
            INSERT INTO lines_fts(rowid, text, nick) VALUES (new.id, new.text, new.nick);
        END;
        CREATE TRIGGER IF NOT EXISTS lines_after_delete AFTER DELETE ON lines BEGIN
            INSERT INTO lines_fts(lines_fts, rowid, text, nick) VALUES ('delete', old.id, old.text, old.nick);
        END;
        """

    private static let columns = "id, server, buffer, buffer_name, date, kind, nick, text, is_self, is_highlight"

    private static func qualifiedColumns(_ table: String) -> String {
        columns.split(separator: ",").map { "\(table).\($0.trimmingCharacters(in: .whitespaces))" }.joined(separator: ", ")
    }

    private static func escapeLike(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "%", with: "\\%")
            .replacingOccurrences(of: "_", with: "\\_")
    }

    // MARK: - SQLite helpers

    private static func exec(_ db: OpaquePointer, _ sql: String) throws {
        var error: UnsafeMutablePointer<CChar>?
        guard sqlite3_exec(db, sql, nil, nil, &error) == SQLITE_OK else {
            let message = error.map { String(cString: $0) } ?? "unknown error"
            sqlite3_free(error)
            throw LogStoreError.statement(message)
        }
    }

    private func prepare(_ sql: String) throws -> OpaquePointer {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw LogStoreError.statement(String(cString: sqlite3_errmsg(db)))
        }
        return statement
    }

    private func bind(_ statement: OpaquePointer, _ index: Int32, _ value: String?) {
        if let value {
            sqlite3_bind_text(statement, index, value, -1, sqliteTransient)
        } else {
            sqlite3_bind_null(statement, index)
        }
    }

    private func text(_ statement: OpaquePointer, _ column: Int32) -> String? {
        sqlite3_column_text(statement, column).map { String(cString: $0) }
    }

    private func run(_ sql: String, _ arguments: [String]) {
        guard let statement = try? prepare(sql) else { return }
        defer { sqlite3_finalize(statement) }
        for (index, argument) in arguments.enumerated() {
            bind(statement, Int32(index + 1), argument)
        }
        sqlite3_step(statement)
    }

    private func query(_ sql: String, _ arguments: [String]) -> [LogEntry] {
        guard let statement = try? prepare(sql) else { return [] }
        defer { sqlite3_finalize(statement) }
        for (index, argument) in arguments.enumerated() {
            bind(statement, Int32(index + 1), argument)
        }
        var entries: [LogEntry] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            entries.append(LogEntry(
                id: sqlite3_column_int64(statement, 0),
                server: text(statement, 1) ?? "",
                buffer: text(statement, 2) ?? "",
                bufferName: text(statement, 3) ?? "",
                date: Date(timeIntervalSince1970: sqlite3_column_double(statement, 4)),
                kind: text(statement, 5) ?? "message",
                nick: text(statement, 6),
                text: text(statement, 7) ?? "",
                isSelf: sqlite3_column_int(statement, 8) != 0,
                isHighlight: sqlite3_column_int(statement, 9) != 0
            ))
        }
        return entries
    }
}

/// SQLITE_TRANSIENT: SQLite copies bound strings immediately.
private var sqliteTransient: sqlite3_destructor_type {
    unsafeBitCast(-1, to: sqlite3_destructor_type.self)
}
