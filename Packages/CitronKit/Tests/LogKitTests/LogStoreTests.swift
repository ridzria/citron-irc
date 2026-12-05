import Foundation
import Testing
@testable import LogKit

private func temporaryStore() throws -> LogStore {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("citron-tests-\(UUID().uuidString)")
        .appendingPathComponent("logs.sqlite")
    return try LogStore(url: url)
}

private func entry(_ server: String, _ buffer: String, _ seconds: Double, _ nick: String?, _ text: String, kind: String = "message") -> LogEntry {
    LogEntry(server: server, buffer: buffer, bufferName: buffer, date: Date(timeIntervalSince1970: seconds), kind: kind, nick: nick, text: text)
}

@Suite("Log store")
struct LogStoreTests {
    @Test func appendAndRecentInOrder() async throws {
        let store = try temporaryStore()
        await store.append([
            entry("s1", "#c", 1, "alice", "one"),
            entry("s1", "#c", 2, "bob", "two"),
            entry("s1", "#c", 3, "alice", "three"),
            entry("s1", "#other", 4, "carol", "elsewhere"),
        ])
        let recent = await store.recent(server: "s1", buffer: "#c", limit: 2)
        #expect(recent.map(\.text) == ["two", "three"])
        #expect(await store.count() == 4)
    }

    @Test func searchFindsWordsAndPrefixes() async throws {
        let store = try temporaryStore()
        await store.append([
            entry("s1", "#c", 1, "alice", "Hello \u{02}world\u{02}, citron rocks"),
            entry("s1", "#c", 2, "bob", "swift is great"),
            entry("s2", "#c", 3, "carol", "hello from rizon"),
        ])
        #expect(await store.search("hel").map(\.nick) == ["carol", "alice"])
        #expect(await store.search("hel", server: "s1").map(\.nick) == ["alice"])
        #expect(await store.search("world citron").count == 1)
        #expect(await store.search("alice").map(\.text) == ["Hello \u{02}world\u{02}, citron rocks"])
        #expect(await store.search("   ").isEmpty)
        #expect(await store.search("nothing-like-this").isEmpty)
    }

    @Test func searchSurvivesPunctuationAndQuotes() async throws {
        let store = try temporaryStore()
        await store.append([entry("s1", "#c", 1, "alice", "it's 100% \"quoted\"")])
        _ = await store.search("\"quoted")
        _ = await store.search("100%")
        _ = await store.search("AND OR NOT ( ) *")
        #expect(await store.search("quoted").count == 1)
    }

    @Test func contextAroundALine() async throws {
        let store = try temporaryStore()
        await store.append((1...10).map { entry("s1", "#c", Double($0), "n", "line \($0)") })
        await store.append([entry("s1", "#elsewhere", 5.5, "n", "other buffer")])
        let middle = try #require(await store.search("other").first)
        #expect(middle.text == "other buffer")
        let target = try #require(await store.recent(server: "s1", buffer: "#c", limit: 10).first { $0.text == "line 5" })
        let context = await store.context(around: target.id, before: 2, after: 2)
        #expect(context.map(\.text) == ["line 3", "line 4", "line 5", "line 6", "line 7"])
    }

    @Test func recentBuffersAndDelete() async throws {
        let store = try temporaryStore()
        await store.append([
            entry("s1", "#old", 10, "a", "x"),
            entry("s1", "zoe", 50, "zoe", "hi"),
            entry("s1", "#new", 40, "a", "y"),
            entry("s2", "#rizon", 60, "a", "z"),
        ])
        let buffers = await store.recentBuffers(server: "s1", since: Date(timeIntervalSince1970: 20), limit: 10)
        #expect(buffers.map(\.buffer) == ["zoe", "#new"])
        await store.deleteAll(server: "s1")
        #expect(await store.count() == 1)
        #expect(await store.search("x").isEmpty)
        await store.deleteAll()
        #expect(await store.count() == 0)
    }
}
