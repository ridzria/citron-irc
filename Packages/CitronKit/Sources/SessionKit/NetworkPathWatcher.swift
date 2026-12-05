import Foundation
import Network

/// Reports whether the Mac currently has a usable network path.
/// Use it to reconnect straight away when Wi-Fi or Ethernet comes back.
public final class NetworkPathWatcher: @unchecked Sendable {
    // @unchecked: NWPathMonitor is thread-safe and only touched in init/deinit.

    /// `true` when a network path is available. Emits on every path change.
    public let availability: AsyncStream<Bool>

    private let monitor = NWPathMonitor()

    public init() {
        let (stream, continuation) = AsyncStream.makeStream(of: Bool.self, bufferingPolicy: .bufferingNewest(1))
        availability = stream
        monitor.pathUpdateHandler = { path in
            continuation.yield(path.status == .satisfied)
        }
        monitor.start(queue: DispatchQueue(label: "io.github.ridzria.citron.network-path"))
    }

    deinit {
        monitor.cancel()
    }
}
