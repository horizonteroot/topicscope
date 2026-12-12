import Foundation

/// JSON helpers that keep the key order of the original document.
public enum JSONFormatter {
    /// Whether the text is a JSON object or array (as opposed to a bare scalar).
    public static func isContainer(_ text: String) -> Bool {
        guard let first = text.unicodeScalars.first(where: { !CharacterSet.whitespacesAndNewlines.contains($0) }) else {
            return false
        }
        return first == "{" || first == "["
    }

    public static func isValid(_ text: String) -> Bool {
        guard let data = text.data(using: .utf8) else { return false }
        return (try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])) != nil
    }

    /// Re-indents a JSON document without reordering its keys. Returns `nil` for invalid JSON.
    public static func prettyPrint(_ text: String, indent: String = "  ") -> String? {
        guard isValid(text) else { return nil }
        var out = ""
        out.reserveCapacity(text.utf8.count * 2)
        var depth = 0
        var inString = false
        var escaped = false
        var previousSignificant: Character = " "
        let characters = Array(text)
        var index = 0

        func newline() {
            out.append("\n")
            for _ in 0..<depth { out.append(indent) }
        }

        func nextSignificant(after position: Int) -> Character? {
            var cursor = position + 1
            while cursor < characters.count {
                if !characters[cursor].isWhitespace { return characters[cursor] }
                cursor += 1
            }
            return nil
        }

        while index < characters.count {
            let character = characters[index]
            if inString {
                out.append(character)
                if escaped {
                    escaped = false
                } else if character == "\\" {
                    escaped = true
                } else if character == "\"" {
                    inString = false
                }
                index += 1
                continue
            }
            switch character {
            case "\"":
                inString = true
                out.append(character)
            case "{", "[":
                out.append(character)
                let closing: Character = character == "{" ? "}" : "]"
                if nextSignificant(after: index) == closing {
                    // Keep empty containers on one line.
                    var cursor = index + 1
                    while characters[cursor] != closing { cursor += 1 }
                    out.append(closing)
                    index = cursor
                } else {
                    depth += 1
                    newline()
                }
            case "}", "]":
                depth = max(0, depth - 1)
                newline()
                out.append(character)
            case ",":
                out.append(character)
                newline()
            case ":":
                out.append(": ")
            default:
                if !character.isWhitespace { out.append(character) }
            }
            if !character.isWhitespace { previousSignificant = character }
            index += 1
        }
        _ = previousSignificant
        return out
    }

    /// Follows a dot path (`a.b.0.c`) into a JSON document.
    public static func value(in text: String, at path: String) -> Any? {
        guard let data = text.data(using: .utf8),
              var current = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        else { return nil }
        for component in path.split(separator: ".").map(String.init) {
            if let dictionary = current as? [String: Any], let next = dictionary[component] {
                current = next
            } else if let array = current as? [Any], let position = Int(component), array.indices.contains(position) {
                current = array[position]
            } else {
                return nil
            }
        }
        return current
    }

    public static func number(in text: String, at path: String) -> Double? {
        guard let value = value(in: text, at: path) else { return nil }
        if let number = value as? NSNumber { return number.doubleValue }
        if let string = value as? String { return Double(string) }
        return nil
    }

    /// Dot paths of every numeric (or boolean) leaf of a JSON document, in document order.
    public static func numericPaths(in text: String, limit: Int = 200) -> [String] {
        guard let data = text.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        else { return [] }
        var found: [String] = []
        func walk(_ value: Any, _ path: String) {
            guard found.count < limit else { return }
            if let dictionary = value as? [String: Any] {
                for key in orderedKeys(of: dictionary, in: text) {
                    walk(dictionary[key]!, path.isEmpty ? key : path + "." + key)
                }
            } else if let array = value as? [Any] {
                for (index, element) in array.enumerated() {
                    walk(element, path.isEmpty ? String(index) : path + "." + String(index))
                }
            } else if value is NSNumber, !path.isEmpty {
                found.append(path)
            }
        }
        walk(root, "")
        return found
    }

    /// Orders dictionary keys by their first appearance in the source text.
    private static func orderedKeys(of dictionary: [String: Any], in text: String) -> [String] {
        dictionary.keys.sorted { lhs, rhs in
            let left = text.range(of: "\"\(lhs)\"")?.lowerBound ?? text.endIndex
            let right = text.range(of: "\"\(rhs)\"")?.lowerBound ?? text.endIndex
            return left == right ? lhs < rhs : left < right
        }
    }
}
