import Foundation
import MQTTNIO
import NIOCore
import NIOPosix
import NIOSSL

/// Connection state reported to the user interface.
public struct SessionState: Equatable {
    public var connecting = false
    public var connected = false
    public var error: String?

    public init(connecting: Bool = false, connected: Bool = false, error: String? = nil) {
        self.connecting = connecting
        self.connected = connected
        self.error = error
    }
}

public struct IncomingMessage {
    public let topic: String
    public let payload: Data
    public let qos: Int
    public let retain: Bool
    public let received: Date

    public init(topic: String, payload: Data, qos: Int = 0, retain: Bool = false, received: Date = Date()) {
        self.topic = topic
        self.payload = payload
        self.qos = qos
        self.retain = retain
        self.received = received
    }
}

/// One connection to a broker. Reconnects automatically until `stop()` is called.
///
/// Incoming messages are buffered and handed over in batches through `drain()`, so a busy broker
/// never forces more user interface updates than the interface asks for.
public final class MQTTSession {
    public let profile: ConnectionProfile
    /// Called on an arbitrary thread whenever the connection state changes.
    public var onStateChange: ((SessionState) -> Void)?

    static let bufferLimit = 200_000

    private let lock = NSLock()
    private var buffer: [IncomingMessage] = []
    private var state = SessionState()
    private var client: MQTTClient?
    private var runner: Task<Void, Never>?
    private var stopped = false

    public init(profile: ConnectionProfile) {
        self.profile = profile
    }

    deinit {
        runner?.cancel()
    }

    public var currentState: SessionState {
        lock.lock()
        defer { lock.unlock() }
        return state
    }

    /// Removes and returns everything received since the last call.
    public func drain() -> [IncomingMessage] {
        lock.lock()
        defer { lock.unlock() }
        guard !buffer.isEmpty else { return [] }
        let messages = buffer
        buffer.removeAll(keepingCapacity: true)
        return messages
    }

    public func start() {
        guard runner == nil else { return }
        runner = Task { [weak self] in await self?.run() }
    }

    public func stop() {
        lock.lock()
        stopped = true
        let client = self.client
        self.client = nil
        lock.unlock()
        runner?.cancel()
        runner = nil
        if let client {
            Task.detached {
                try? await client.disconnect()
                try? await client.shutdown()
            }
        }
        update { $0 = SessionState() }
    }

    public func publish(topic: String, payload: Data, qos: Int, retain: Bool) {
        lock.lock()
        let client = self.client
        lock.unlock()
        guard let client else { return }
        Task { [weak self] in
            do {
                try await client.publish(
                    to: topic,
                    payload: ByteBuffer(bytes: payload),
                    qos: MQTTQoS(rawValue: UInt8(max(0, min(2, qos)))) ?? .atMostOnce,
                    retain: retain
                )
            } catch {
                self?.update { $0.error = MQTTSession.describe(error) }
            }
        }
    }

    // MARK: - Connection loop

    private var isStopped: Bool {
        lock.lock()
        defer { lock.unlock() }
        return stopped
    }

    private func update(_ change: (inout SessionState) -> Void) {
        lock.lock()
        let before = state
        change(&state)
        let after = state
        lock.unlock()
        if before != after { onStateChange?(after) }
    }

    private func run() async {
        let client: MQTTClient
        do {
            client = try makeClient()
        } catch {
            update { $0 = SessionState(error: MQTTSession.describe(error)) }
            return
        }
        lock.withLock { self.client = client }

        client.addPublishListener(named: "topicscope") { [weak self] result in
            guard let self, case .success(let info) = result else { return }
            let message = IncomingMessage(
                topic: info.topicName,
                payload: Data(info.payload.readableBytesView),
                qos: Int(info.qos.rawValue),
                retain: info.retain,
                received: Date()
            )
            self.lock.lock()
            self.buffer.append(message)
            if self.buffer.count > MQTTSession.bufferLimit {
                // Nobody is draining (for example while the app naps): keep the most recent messages.
                self.buffer.removeFirst(self.buffer.count - MQTTSession.bufferLimit / 2)
            }
            self.lock.unlock()
        }

        var delay: UInt64 = 1
        while !isStopped, !Task.isCancelled {
            update { $0.connecting = true; $0.connected = false }
            do {
                let closed = AsyncStream<Void> { continuation in
                    client.addCloseListener(named: "topicscope") { _ in
                        continuation.yield()
                        continuation.finish()
                    }
                }
                try await client.connect(cleanSession: true)
                update { $0 = SessionState(connected: true) }
                delay = 1

                let subscriptions = profile.subscriptions
                    .filter { !$0.topic.isEmpty }
                    .map { MQTTSubscribeInfo(topicFilter: $0.topic, qos: MQTTQoS(rawValue: UInt8(max(0, min(2, $0.qos)))) ?? .atMostOnce) }
                for subscription in subscriptions {
                    // Subscribe one by one so a rejected filter does not take the others down.
                    do {
                        let ack = try await client.subscribe(to: [subscription])
                        if ack.returnCodes.contains(.failure) {
                            update { $0.error = "Subscription to \(subscription.topicFilter) was rejected by the broker" }
                        }
                    } catch {
                        update { $0.error = MQTTSession.describe(error) }
                    }
                }

                for await _ in closed { break }
                client.removeCloseListener(named: "topicscope")
                if isStopped { break }
                update { $0.connected = false; $0.connecting = true }
            } catch {
                client.removeCloseListener(named: "topicscope")
                if isStopped { break }
                update { $0 = SessionState(connecting: true, error: MQTTSession.describe(error)) }
            }
            try? await Task.sleep(nanoseconds: delay * 1_000_000_000)
            delay = min(delay * 2, 8)
        }
    }

    private func makeClient() throws -> MQTTClient {
        var tlsConfiguration: MQTTClient.TLSConfigurationType?
        if profile.encryption {
            var tls = TLSConfiguration.makeClientConfiguration()
            if !profile.validateCertificate {
                tls.certificateVerification = .none
            }
            if let authority = profile.certificateAuthority {
                tls.additionalTrustRoots = [.certificates(try MQTTSession.certificates(from: authority))]
            }
            if let certificate = profile.clientCertificate, let key = profile.clientKey {
                tls.certificateChain = try MQTTSession.certificates(from: certificate).map { .certificate($0) }
                tls.privateKey = .privateKey(try MQTTSession.privateKey(from: key))
            }
            tlsConfiguration = .niossl(tls)
        }

        let path = "/" + profile.basePath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let configuration = MQTTClient.Configuration(
            version: .v3_1_1,
            keepAliveInterval: .seconds(60),
            connectTimeout: .seconds(10),
            userName: profile.username.isEmpty ? nil : profile.username,
            password: profile.password.isEmpty ? nil : profile.password,
            useSSL: profile.encryption,
            useWebSockets: profile.transport == .ws,
            tlsConfiguration: tlsConfiguration,
            webSocketURLPath: profile.transport == .ws ? path : nil,
            webSocketMaxFrameSize: 1 << 20
        )
        let host = profile.host.trimmingCharacters(in: .whitespaces)
        guard !host.isEmpty else { throw SessionError.missingHost }
        return MQTTClient(
            host: host,
            port: profile.port,
            identifier: profile.clientId.isEmpty ? ConnectionProfile.randomClientId() : profile.clientId,
            eventLoopGroupProvider: .shared(MultiThreadedEventLoopGroup.singleton),
            configuration: configuration
        )
    }

    // MARK: - Helpers

    enum SessionError: LocalizedError {
        case missingHost
        case unreadableCertificate(String)

        var errorDescription: String? {
            switch self {
            case .missingHost: return "No host given"
            case .unreadableCertificate(let name): return "Could not read \(name) as PEM or DER"
            }
        }
    }

    static func certificates(from file: CertificateFile) throws -> [NIOSSLCertificate] {
        if let certificates = try? NIOSSLCertificate.fromPEMBytes(Array(file.data)), !certificates.isEmpty {
            return certificates
        }
        if let certificate = try? NIOSSLCertificate(bytes: Array(file.data), format: .der) {
            return [certificate]
        }
        throw SessionError.unreadableCertificate(file.name)
    }

    static func privateKey(from file: CertificateFile) throws -> NIOSSLPrivateKey {
        if let key = try? NIOSSLPrivateKey(bytes: Array(file.data), format: .pem) { return key }
        if let key = try? NIOSSLPrivateKey(bytes: Array(file.data), format: .der) { return key }
        throw SessionError.unreadableCertificate(file.name)
    }

    static func describe(_ error: Error) -> String {
        if let error = error as? SessionError { return error.errorDescription ?? "Connection error" }
        if let error = error as? MQTTError {
            switch error {
            case .connectionError(let code):
                switch code {
                case .unacceptableProtocolVersion: return "Connection refused: unacceptable protocol version"
                case .identifierRejected: return "Connection refused: client identifier rejected"
                case .serverUnavailable: return "Connection refused: server unavailable"
                case .badUserNameOrPassword: return "Connection refused: bad user name or password"
                case .notAuthorized: return "Connection refused: not authorized"
                default: return "Connection refused"
                }
            case .timeout: return "The broker did not answer in time"
            case .noConnection: return "Not connected"
            case .serverClosedConnection: return "The broker closed the connection"
            case .alreadyConnected: return "Already connected"
            default: return "MQTT error: \(error)"
            }
        }
        let text = String(describing: error)
        if text.contains("connectTimeout") { return "Connection timed out" }
        if text.contains("ECONNREFUSED") || text.contains("Connection refused") { return "Connection refused" }
        if text.contains("NoSuchRecord") || text.contains("nodename nor servname") || text.contains("-65554") {
            return "Host not found"
        }
        if text.lowercased().contains("certificate") || text.contains("handshakeFailed") {
            return "TLS handshake failed: \(text)"
        }
        return text
    }
}
