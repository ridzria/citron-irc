import Foundation
import IRCKit
import Network

/// One TCP/TLS socket to an IRC server, delivering received lines in order.
///
/// Each `connect` returns a fresh event stream that ends with `.disconnected`.
/// Callbacks from an older socket are ignored (tracked by `generation`).
public actor IRCConnection {
    public enum Event: Sendable, Equatable {
        case connected
        case line(String)
        case disconnected(reason: String?)
    }

    private enum StateUpdate: Sendable {
        case ready
        case failed(String)
        case cancelled
    }

    private let queue = DispatchQueue(label: "io.github.ridzria.citron.connection")
    private var connection: NWConnection?
    private var generation = 0
    private var lineBuffer = IRCLineBuffer()
    private var continuation: AsyncStream<Event>.Continuation?

    public init() {}

    public func connect(
        host: String,
        port: UInt16,
        useTLS: Bool,
        proxy: IRCServerConfig.Proxy = .system,
        allowInvalidCertificates: Bool = false,
        fallbackEncoding: String.Encoding = .isoLatin1
    ) -> AsyncStream<Event> {
        close(reason: nil)
        lineBuffer = IRCLineBuffer(fallbackEncoding: fallbackEncoding)
        generation += 1
        let currentGeneration = generation
        let (stream, continuation) = AsyncStream.makeStream(of: Event.self)
        self.continuation = continuation

        guard let endpointPort = NWEndpoint.Port(rawValue: port) else {
            close(reason: "Invalid port \(port).")
            return stream
        }

        let parameters = Self.parameters(
            useTLS: useTLS, proxy: proxy, allowInvalidCertificates: allowInvalidCertificates, queue: queue
        )

        let newConnection = NWConnection(host: NWEndpoint.Host(host), port: endpointPort, using: parameters)
        newConnection.stateUpdateHandler = { [weak self] state in
            let update: StateUpdate
            switch state {
            case .ready: update = .ready
            case .failed(let error): update = .failed(IRCConnection.describe(error))
            case .waiting(let error): update = .failed(IRCConnection.describe(error))
            case .cancelled: update = .cancelled
            default: return
            }
            guard let self else { return }
            Task { await self.handleState(update, generation: currentGeneration) }
        }
        connection = newConnection
        newConnection.start(queue: queue)
        return stream
    }

    public func send(_ message: IRCMessage) {
        guard let connection else { return }
        let currentGeneration = generation
        connection.send(content: message.wireData, completion: .contentProcessed { [weak self] error in
            guard let error, let self else { return }
            let reason = IRCConnection.describe(error)
            Task { await self.fail(reason, generation: currentGeneration) }
        })
    }

    /// TCP keepalive, optional TLS (optionally accepting invalid
    /// certificates) and the proxy choice.
    static func parameters(
        useTLS: Bool,
        proxy: IRCServerConfig.Proxy,
        allowInvalidCertificates: Bool,
        queue: DispatchQueue
    ) -> NWParameters {
        let tcp = NWProtocolTCP.Options()
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 60

        let parameters: NWParameters
        if useTLS {
            let tls = NWProtocolTLS.Options()
            if allowInvalidCertificates {
                sec_protocol_options_set_verify_block(tls.securityProtocolOptions, { _, _, complete in
                    complete(true)
                }, queue)
            }
            parameters = NWParameters(tls: tls, tcp: tcp)
        } else {
            parameters = NWParameters(tls: nil, tcp: tcp)
        }

        switch proxy {
        case .system:
            break
        case .none:
            parameters.preferNoProxies = true
        case .socks5(let host, let port, let username, let password):
            if let proxyPort = NWEndpoint.Port(rawValue: port), !host.isEmpty {
                let configuration = ProxyConfiguration(socksv5Proxy: .hostPort(host: NWEndpoint.Host(host), port: proxyPort))
                if let username, !username.isEmpty {
                    configuration.applyCredential(username: username, password: password ?? "")
                }
                let context = NWParameters.PrivacyContext(description: "Citron proxy")
                context.proxyConfigurations = [configuration]
                parameters.setPrivacyContext(context)
            }
        }
        return parameters
    }

    /// Sends a last message (QUIT) and waits until the network stack has
    /// taken it, so closing straight afterwards doesn't drop it.
    public func sendFinal(_ message: IRCMessage) async {
        guard let connection else { return }
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            connection.send(content: message.wireData, completion: .contentProcessed { _ in
                done.resume()
            })
        }
    }

    /// Closes the socket. `reason` is reported in the final `.disconnected` event.
    public func disconnect(reason: String? = nil) {
        close(reason: reason)
    }

    /// Plain-English text for a Network.framework error.
    static func describe(_ error: NWError) -> String {
        switch error {
        case .posix(let code):
            switch code {
            case .ENOTCONN, .ENETDOWN, .ENETUNREACH, .ENETRESET:
                return "Connection lost (network unavailable)."
            case .ECONNRESET, .EPIPE, .ECONNABORTED:
                return "The connection was reset."
            case .ECONNREFUSED:
                return "The server refused the connection. Check the address and port."
            case .ETIMEDOUT:
                return "Connection timed out."
            case .EHOSTUNREACH, .EHOSTDOWN:
                return "The server can't be reached."
            default:
                return "Connection error: \(String(cString: strerror(code.rawValue)))."
            }
        case .dns:
            return "Couldn't find the server. Check the address and your internet connection."
        case .tls:
            return "The secure (TLS) connection failed. Check that the port supports TLS (usually 6697)."
        default: // .wifiAware and future cases
            return error.localizedDescription
        }
    }

    // MARK: - Private

    private func handleState(_ update: StateUpdate, generation updateGeneration: Int) {
        guard updateGeneration == generation else { return }
        switch update {
        case .ready:
            continuation?.yield(.connected)
            receiveNext(generation: updateGeneration)
        case .failed(let reason):
            close(reason: reason)
        case .cancelled:
            close(reason: nil)
        }
    }

    private func fail(_ reason: String, generation failedGeneration: Int) {
        guard failedGeneration == generation else { return }
        close(reason: reason)
    }

    private func receiveNext(generation receiveGeneration: Int) {
        connection?.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, isComplete, error in
            let reason = error.map(IRCConnection.describe)
            guard let self else { return }
            Task { await self.received(data, isComplete: isComplete, error: reason, generation: receiveGeneration) }
        }
    }

    private func received(_ data: Data?, isComplete: Bool, error: String?, generation receiveGeneration: Int) {
        guard receiveGeneration == generation else { return }
        if let data, !data.isEmpty {
            for line in lineBuffer.append(data) {
                continuation?.yield(.line(line))
            }
        }
        if let error {
            close(reason: error)
        } else if isComplete {
            close(reason: "The server closed the connection.")
        } else {
            receiveNext(generation: receiveGeneration)
        }
    }

    private func close(reason: String?) {
        generation += 1
        connection?.stateUpdateHandler = nil
        connection?.cancel()
        connection = nil
        lineBuffer = IRCLineBuffer(fallbackEncoding: lineBuffer.fallbackEncoding)
        continuation?.yield(.disconnected(reason: reason))
        continuation?.finish()
        continuation = nil
    }
}
