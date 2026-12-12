import Foundation

/// A single MQTT message as received from (or sent to) the broker.
public struct Message: Equatable {
    /// Payloads larger than this are truncated before they are stored.
    public static let maxStoredPayload = 20_000

    public let payload: Data
    public let qos: Int
    public let retain: Bool
    public let received: Date
    /// Sequence number of the message within the session.
    public let number: Int
    /// Size of the payload on the wire, before truncation.
    public let originalSize: Int

    public init(payload: Data, qos: Int = 0, retain: Bool = false, received: Date = Date(), number: Int = 0) {
        self.originalSize = payload.count
        self.payload = payload.count > Message.maxStoredPayload ? payload.prefix(Message.maxStoredPayload) : payload
        self.qos = qos
        self.retain = retain
        self.received = received
        self.number = number
    }

    public var isTruncated: Bool { originalSize > payload.count }

    /// The payload as UTF-8 text, or `nil` when it is binary.
    public var text: String? { String(data: payload, encoding: .utf8) }
}

/// How the payload of a topic should be presented.
public enum PayloadFormat: String, CaseIterable, Identifiable, Codable {
    case auto, string, json, hex, sparkplug

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .auto: return "Auto"
        case .string: return "String"
        case .json: return "JSON"
        case .hex: return "Hex"
        case .sparkplug: return "Sparkplug B"
        }
    }
}

public enum PayloadRenderer {
    /// Renders a payload for display. Returns the text and whether it is JSON.
    public static func render(_ message: Message, topic: String, format: PayloadFormat) -> (text: String, isJSON: Bool) {
        switch format {
        case .hex:
            return (hex(message.payload), false)
        case .string:
            return (message.text ?? hex(message.payload), false)
        case .json:
            if let text = message.text, let pretty = JSONFormatter.prettyPrint(text) { return (pretty, true) }
            return (message.text ?? hex(message.payload), false)
        case .sparkplug:
            if let decoded = Sparkplug.decodeToJSON(message.payload) { return (decoded, true) }
            return (message.text ?? hex(message.payload), false)
        case .auto:
            if topic.hasPrefix("spBv1.0/"), let decoded = Sparkplug.decodeToJSON(message.payload) {
                return (decoded, true)
            }
            guard let text = message.text else { return (hex(message.payload), false) }
            if let pretty = JSONFormatter.prettyPrint(text), JSONFormatter.isContainer(text) { return (pretty, true) }
            return (text, false)
        }
    }

    /// One-line preview used in the topic tree.
    public static func preview(_ message: Message, topic: String, limit: Int = 120) -> String {
        if topic.hasPrefix("spBv1.0/"), message.text == nil, let decoded = Sparkplug.decodeToJSON(message.payload, pretty: false) {
            return clip(decoded, limit)
        }
        guard let text = message.text else { return clip(hex(message.payload.prefix(48)), limit) }
        return clip(text, limit)
    }

    private static func clip(_ text: String, _ limit: Int) -> String {
        var out = String(text.prefix(limit))
        if out.contains(where: \.isNewline) {
            out = out.split(whereSeparator: \.isNewline).joined(separator: " ")
        }
        return text.count > limit ? out + "…" : out
    }

    public static func hex(_ data: Data) -> String {
        var out = ""
        out.reserveCapacity(data.count * 5)
        for (index, byte) in data.enumerated() {
            if index > 0 { out.append(" ") }
            out.append("0x")
            out.append(String(byte, radix: 16, uppercase: true).leftPadded(to: 2))
        }
        return out
    }

    /// Extracts a number from a payload, optionally following a dot path into a JSON document.
    public static func number(_ message: Message, topic: String, path: String?) -> Double? {
        var text = message.text
        if topic.hasPrefix("spBv1.0/") || text == nil {
            text = Sparkplug.decodeToJSON(message.payload, pretty: false) ?? text
        }
        guard let text else { return nil }
        if let path, !path.isEmpty {
            return JSONFormatter.number(in: text, at: path)
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let value = Double(trimmed), value.isFinite { return value }
        switch trimmed.lowercased() {
        case "true", "on": return 1
        case "false", "off": return 0
        default: return nil
        }
    }
}

extension String {
    func leftPadded(to length: Int, with character: Character = "0") -> String {
        count >= length ? self : String(repeating: character, count: length - count) + self
    }
}
