import Foundation

public struct Subscription: Codable, Hashable, Identifiable {
    public var topic: String
    public var qos: Int

    public var id: String { topic }

    public init(topic: String, qos: Int = 0) {
        self.topic = topic
        self.qos = qos
    }
}

/// A certificate or key file selected by the user, stored together with the profile.
public struct CertificateFile: Codable, Equatable {
    public var name: String
    public var data: Data

    public init(name: String, data: Data) {
        self.name = name
        self.data = data
    }
}

public enum TransportProtocol: String, Codable, CaseIterable, Identifiable {
    case mqtt, ws

    public var id: String { rawValue }
    public var title: String { rawValue + "://" }
}

/// Everything needed to connect to one broker.
public struct ConnectionProfile: Codable, Identifiable, Equatable {
    public var id = UUID()
    public var name = "new connection"
    public var transport = TransportProtocol.mqtt
    public var host = ""
    public var port = 1883
    /// Path used for WebSocket connections.
    public var basePath = "ws"
    public var encryption = false
    public var validateCertificate = true
    public var username = ""
    public var password = ""
    public var clientId = ConnectionProfile.randomClientId()
    public var subscriptions = [Subscription(topic: "#"), Subscription(topic: "$SYS/#")]
    public var certificateAuthority: CertificateFile?
    public var clientCertificate: CertificateFile?
    public var clientKey: CertificateFile?

    public init() {}

    public init(name: String, host: String, port: Int = 1883, encryption: Bool = false) {
        self.name = name
        self.host = host
        self.port = port
        self.encryption = encryption
    }

    public static func randomClientId() -> String {
        "topicscope-" + String(UInt32.random(in: 0...UInt32.max), radix: 16).leftPadded(to: 8)
    }

    /// Human readable address, e.g. `mqtts://broker.example:8883`.
    public var address: String {
        let scheme = transport.rawValue + (encryption ? "s" : "")
        let suffix = transport == .ws ? "/" + basePath.trimmingCharacters(in: CharacterSet(charactersIn: "/")) : ""
        return "\(scheme)://\(host):\(port)\(suffix)"
    }

    public static var defaults: [ConnectionProfile] {
        [
            ConnectionProfile(name: "broker.emqx.io", host: "broker.emqx.io"),
            ConnectionProfile(name: "broker.hivemq.com", host: "broker.hivemq.com"),
        ]
    }
}

/// Loads and saves the list of connection profiles as a JSON file.
public final class ProfileStore {
    public let fileURL: URL

    public init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            self.fileURL = base.appendingPathComponent("TopicScope", isDirectory: true).appendingPathComponent("connections.json")
        }
    }

    public func load() -> [ConnectionProfile] {
        guard let data = try? Data(contentsOf: fileURL),
              let profiles = try? JSONDecoder().decode([ConnectionProfile].self, from: data)
        else { return ConnectionProfile.defaults }
        return profiles
    }

    public func save(_ profiles: [ConnectionProfile]) throws {
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(profiles).write(to: fileURL, options: .atomic)
        // The file can contain broker passwords: keep it private to the user.
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
    }
}
