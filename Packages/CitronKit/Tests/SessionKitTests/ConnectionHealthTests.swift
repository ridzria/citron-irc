import Network
import Testing
@testable import SessionKit

@Suite("Connection health")
struct ConnectionHealthTests {
    @Test func watchdogPingsAfterSilenceThenTimesOut() {
        let start = ContinuousClock.now
        #expect(IRCSession.watchdogAction(now: start + .seconds(30), lastActivity: start, pingDeadline: nil) == .none)
        #expect(IRCSession.watchdogAction(now: start + .seconds(90), lastActivity: start, pingDeadline: nil) == .sendPing)
        let deadline = start + .seconds(150)
        #expect(IRCSession.watchdogAction(now: start + .seconds(120), lastActivity: start, pingDeadline: deadline) == .none)
        #expect(IRCSession.watchdogAction(now: start + .seconds(150), lastActivity: start, pingDeadline: deadline) == .timeOut)
    }

    @Test func friendlyErrorText() {
        #expect(IRCConnection.describe(.posix(.ENOTCONN)) == "Connection lost (network unavailable).")
        #expect(IRCConnection.describe(.posix(.ECONNREFUSED)) == "The server refused the connection. Check the address and port.")
        #expect(IRCConnection.describe(.posix(.ETIMEDOUT)) == "Connection timed out.")
    }
}
