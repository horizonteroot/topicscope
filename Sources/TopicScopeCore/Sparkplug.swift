import Foundation

/// A small decoder for Sparkplug B payloads (protobuf), producing JSON text.
public enum Sparkplug {
    private static let dataTypes: [UInt64: String] = [
        1: "Int8", 2: "Int16", 3: "Int32", 4: "Int64", 5: "UInt8", 6: "UInt16", 7: "UInt32", 8: "UInt64",
        9: "Float", 10: "Double", 11: "Boolean", 12: "String", 13: "DateTime", 14: "Text", 15: "UUID",
        16: "DataSet", 17: "Bytes", 18: "File", 19: "Template",
    ]

    public static func decodeToJSON(_ data: Data, pretty: Bool = true) -> String? {
        guard !data.isEmpty, let payload = decodePayload(data) else { return nil }
        let text = serialize(payload)
        return pretty ? (JSONFormatter.prettyPrint(text) ?? text) : text
    }

    // MARK: - Ordered JSON model

    private indirect enum Value {
        case object([(String, Value)])
        case array([Value])
        case string(String)
        case unsigned(UInt64)
        case signed(Int64)
        case double(Double)
        case bool(Bool)
        case null
    }

    private static func serialize(_ value: Value) -> String {
        switch value {
        case .object(let members):
            return "{" + members.map { quote($0.0) + ":" + serialize($0.1) }.joined(separator: ",") + "}"
        case .array(let elements):
            return "[" + elements.map(serialize).joined(separator: ",") + "]"
        case .string(let string): return quote(string)
        case .unsigned(let number): return String(number)
        case .signed(let number): return String(number)
        case .double(let number): return number.isFinite ? String(number) : "null"
        case .bool(let flag): return flag ? "true" : "false"
        case .null: return "null"
        }
    }

    private static func quote(_ string: String) -> String {
        var out = "\""
        for scalar in string.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            default:
                if scalar.value < 0x20 {
                    out += "\\u" + String(scalar.value, radix: 16).leftPadded(to: 4)
                } else {
                    out.unicodeScalars.append(scalar)
                }
            }
        }
        return out + "\""
    }

    // MARK: - Protobuf wire format

    private enum Field {
        case varint(UInt64)
        case fixed64(UInt64)
        case bytes(Data)
        case fixed32(UInt32)
    }

    private struct Reader {
        let bytes: [UInt8]
        var offset = 0

        init(_ data: Data) { bytes = Array(data) }

        var isAtEnd: Bool { offset >= bytes.count }

        mutating func varint() -> UInt64? {
            var result: UInt64 = 0
            var shift: UInt64 = 0
            while offset < bytes.count, shift < 64 {
                let byte = bytes[offset]
                offset += 1
                result |= UInt64(byte & 0x7F) << shift
                if byte & 0x80 == 0 { return result }
                shift += 7
            }
            return nil
        }

        mutating func fixed(_ size: Int) -> UInt64? {
            guard offset + size <= bytes.count else { return nil }
            var result: UInt64 = 0
            for index in 0..<size { result |= UInt64(bytes[offset + index]) << UInt64(8 * index) }
            offset += size
            return result
        }

        mutating func next() -> (number: UInt64, field: Field)? {
            guard let key = varint() else { return nil }
            let number = key >> 3
            guard number > 0 else { return nil }
            switch key & 0x7 {
            case 0:
                guard let value = varint() else { return nil }
                return (number, .varint(value))
            case 1:
                guard let value = fixed(8) else { return nil }
                return (number, .fixed64(value))
            case 2:
                guard let length = varint(), length <= UInt64(bytes.count - offset) else { return nil }
                let slice = Data(bytes[offset..<(offset + Int(length))])
                offset += Int(length)
                return (number, .bytes(slice))
            case 5:
                guard let value = fixed(4) else { return nil }
                return (number, .fixed32(UInt32(value)))
            default:
                return nil
            }
        }
    }

    private static func decodePayload(_ data: Data) -> Value? {
        var reader = Reader(data)
        var timestamp: UInt64?
        var metrics: [Value] = []
        var sequence: UInt64?
        var uuid: String?
        var known = false

        while !reader.isAtEnd {
            guard let (number, field) = reader.next() else { return nil }
            switch (number, field) {
            case (1, .varint(let value)): timestamp = value; known = true
            case (2, .bytes(let bytes)):
                guard let metric = decodeMetric(bytes) else { return nil }
                metrics.append(metric)
                known = true
            case (3, .varint(let value)): sequence = value; known = true
            case (4, .bytes(let bytes)): uuid = String(data: bytes, encoding: .utf8)
            case (5, .bytes): break
            default: return nil
            }
        }
        guard known else { return nil }

        var members: [(String, Value)] = []
        if let timestamp { members.append(("timestamp", .unsigned(timestamp))) }
        members.append(("metrics", .array(metrics)))
        if let sequence { members.append(("seq", .unsigned(sequence))) }
        if let uuid { members.append(("uuid", .string(uuid))) }
        return .object(members)
    }

    private static func decodeMetric(_ data: Data) -> Value? {
        var reader = Reader(data)
        var name: String?
        var alias: UInt64?
        var timestamp: UInt64?
        var dataType: UInt64?
        var isNull = false
        var value: Value?

        while !reader.isAtEnd {
            guard let (number, field) = reader.next() else { return nil }
            switch (number, field) {
            case (1, .bytes(let bytes)): name = String(data: bytes, encoding: .utf8)
            case (2, .varint(let raw)): alias = raw
            case (3, .varint(let raw)): timestamp = raw
            case (4, .varint(let raw)): dataType = raw
            case (7, .varint(let raw)): isNull = raw != 0
            case (10, .varint(let raw)): value = .unsigned(raw)
            case (11, .varint(let raw)): value = .unsigned(raw)
            case (12, .fixed32(let raw)): value = .double(Double(Float(bitPattern: raw)))
            case (13, .fixed64(let raw)): value = .double(Double(bitPattern: raw))
            case (14, .varint(let raw)): value = .bool(raw != 0)
            case (15, .bytes(let bytes)): value = .string(String(data: bytes, encoding: .utf8) ?? "")
            case (16, .bytes(let bytes)): value = .string(bytes.base64EncodedString())
            case (17, .bytes): value = .string("<dataset>")
            case (18, .bytes): value = .string("<template>")
            default: break
            }
        }

        // Signed integer types are transported as two's complement in unsigned fields.
        if case .unsigned(let raw)? = value, let dataType {
            switch dataType {
            case 1: value = .signed(Int64(Int8(truncatingIfNeeded: raw)))
            case 2: value = .signed(Int64(Int16(truncatingIfNeeded: raw)))
            case 3: value = .signed(Int64(Int32(truncatingIfNeeded: raw)))
            case 4: value = .signed(Int64(bitPattern: raw))
            default: break
            }
        }

        var members: [(String, Value)] = []
        if let name { members.append(("name", .string(name))) }
        if let alias { members.append(("alias", .unsigned(alias))) }
        if let timestamp { members.append(("timestamp", .unsigned(timestamp))) }
        if let dataType { members.append(("dataType", .string(dataTypes[dataType] ?? "Unknown"))) }
        members.append(("value", isNull ? .null : (value ?? .null)))
        return .object(members)
    }
}
