import AppKit
import SwiftUI
import TopicScopeCore

private func dynamic(light: NSColor, dark: NSColor) -> Color {
    Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
    })
}

private func rgb(_ hex: UInt32, alpha: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

enum Theme {
    // Brand
    static let accent = dynamic(light: rgb(0x006FFF), dark: rgb(0x4D94FF))
    static let accentStrong = Color(nsColor: rgb(0x006FFF))
    static let activity = dynamic(light: rgb(0xE08A00), dark: rgb(0xFFB547))

    // Surfaces
    static let backdropTop = dynamic(light: rgb(0xF2F6FC), dark: rgb(0x070D1A))
    static let backdropBottom = dynamic(light: rgb(0xE2EBF7), dark: rgb(0x0B2140))
    static let surface = dynamic(light: rgb(0xFFFFFF, alpha: 0.82), dark: rgb(0xFFFFFF, alpha: 0.045))
    static let surfaceRaised = dynamic(light: rgb(0xFFFFFF), dark: rgb(0xFFFFFF, alpha: 0.075))
    static let well = dynamic(light: rgb(0x0B2547, alpha: 0.05), dark: rgb(0x000000, alpha: 0.28))
    static let stroke = dynamic(light: rgb(0x0B2547, alpha: 0.10), dark: rgb(0xFFFFFF, alpha: 0.09))
    static let guide = dynamic(light: rgb(0x0B2547, alpha: 0.10), dark: rgb(0xFFFFFF, alpha: 0.07))

    // Text
    static let textDim = dynamic(light: rgb(0x52627A), dark: rgb(0x8FA3BF))
    static let textFaint = dynamic(light: rgb(0x8493A8), dark: rgb(0x5F7391))

    // Value kinds
    static let number = accent
    static let string = dynamic(light: rgb(0x0E8F62), dark: rgb(0x5FD39A))
    static let truthy = dynamic(light: rgb(0x0E8F62), dark: rgb(0x5FD39A))
    static let falsy = dynamic(light: rgb(0x8493A8), dark: rgb(0x7C8CA5))
    static let json = dynamic(light: rgb(0x7A3FD1), dark: rgb(0xB79CFF))
    static let binary = dynamic(light: rgb(0xB5651D), dark: rgb(0xE0A66B))

    static let added = dynamic(light: rgb(0x0E8F62), dark: rgb(0x5FD39A))
    static let removed = dynamic(light: rgb(0xD1343F), dark: rgb(0xFF7A85))
    static let good = Color(nsColor: rgb(0x34C77B))
    static let warning = Color(nsColor: rgb(0xFFB547))
    static let bad = Color(nsColor: rgb(0xFF5F6B))

    static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }

    static func display(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

/// The window background: a deep gradient with a soft glow behind the content.
struct Backdrop: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.backdropTop, Theme.backdropBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(
                colors: [Theme.accentStrong.opacity(0.22), .clear], center: UnitPoint(x: 0.82, y: 0.08),
                startRadius: 0, endRadius: 620)
            RadialGradient(
                colors: [Theme.accentStrong.opacity(0.10), .clear], center: UnitPoint(x: 0.05, y: 1.0),
                startRadius: 0, endRadius: 520)
        }
        .ignoresSafeArea()
    }
}

/// The translucent card every part of the interface sits on.
struct Card: ViewModifier {
    var radius: CGFloat = 14
    var raised = false

    func body(content: Content) -> some View {
        content
            .background(raised ? Theme.surfaceRaised : Theme.surface, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.stroke))
    }
}

extension View {
    func card(radius: CGFloat = 14, raised: Bool = false) -> some View {
        modifier(Card(radius: radius, raised: raised))
    }

    /// A recessed area for text: values, code, lists.
    func well(radius: CGFloat = 9) -> some View {
        background(Theme.well, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

struct IconButton: View {
    let systemName: String
    let help: String
    var tint: Color?
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(tint ?? (hovering ? Color.primary : Theme.textDim))
                .frame(width: 26, height: 24)
                .background(hovering ? Theme.surfaceRaised : .clear, in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(help)
    }
}

struct Badge: View {
    let text: String
    var color: Color = Theme.textDim

    var body: some View {
        Text(text)
            .font(.system(size: 10.5, weight: .semibold))
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(color.opacity(0.16), in: Capsule())
            .foregroundStyle(color)
    }
}

/// A small figure with its caption, used in rows of statistics.
struct StatTile: View {
    let title: String
    let value: String
    var tint: Color = .primary

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(Theme.display(17, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(title)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Theme.textDim)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .well()
    }
}

/// A row of text tabs with a pill behind the selected one.
struct TabStrip<Value: Hashable>: View {
    let tabs: [(value: Value, title: String)]
    @Binding var selection: Value
    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 2) {
            ForEach(tabs, id: \.value) { tab in
                Button {
                    withAnimation(.spring(duration: 0.28)) { selection = tab.value }
                } label: {
                    Text(tab.title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(selection == tab.value ? Color.white : Theme.textDim)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5)
                        .background {
                            if selection == tab.value {
                                Capsule().fill(Theme.accentStrong).matchedGeometryEffect(id: "pill", in: namespace)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Theme.well, in: Capsule())
    }
}

// MARK: - Values

/// What a payload looks like, which decides its colour.
enum ValueKind {
    case number, truthy, falsy, text, json, binary, empty

    init(_ message: Message) {
        guard let text = message.text else {
            self = .binary
            return
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            self = .empty
        } else if trimmed.first == "{" || trimmed.first == "[" {
            self = .json
        } else if Double(trimmed) != nil {
            self = .number
        } else {
            switch trimmed.lowercased() {
            case "true", "on", "online", "open", "home", "yes": self = .truthy
            case "false", "off", "offline", "closed", "away", "no": self = .falsy
            default: self = .text
            }
        }
    }

    var color: Color {
        switch self {
        case .number: return Theme.number
        case .truthy: return Theme.truthy
        case .falsy: return Theme.falsy
        case .text: return Theme.string
        case .json: return Theme.json
        case .binary: return Theme.binary
        case .empty: return Theme.textFaint
        }
    }

    var title: String {
        switch self {
        case .number: return "number"
        case .truthy, .falsy: return "state"
        case .text: return "text"
        case .json: return "JSON"
        case .binary: return "binary"
        case .empty: return "empty"
        }
    }
}

/// A tiny line chart without axes.
struct Sparkline: View {
    let values: [Double]
    var color: Color = Theme.accent
    var fill = true

    var body: some View {
        Canvas { context, size in
            guard values.count > 1, let low = values.min(), let high = values.max() else { return }
            let span = max(high - low, .ulpOfOne)
            let flat = high - low < 1e-9
            func point(_ index: Int) -> CGPoint {
                let x = size.width * CGFloat(index) / CGFloat(values.count - 1)
                let y = flat ? size.height / 2 : (size.height - 2) * (1 - CGFloat((values[index] - low) / span)) + 1
                return CGPoint(x: x, y: y)
            }
            var line = Path()
            line.move(to: point(0))
            for index in 1..<values.count { line.addLine(to: point(index)) }
            if fill {
                var area = line
                area.addLine(to: CGPoint(x: size.width, y: size.height))
                area.addLine(to: CGPoint(x: 0, y: size.height))
                area.closeSubpath()
                context.fill(
                    area,
                    with: .linearGradient(
                        Gradient(colors: [color.opacity(0.35), color.opacity(0)]), startPoint: .zero,
                        endPoint: CGPoint(x: 0, y: size.height)))
            }
            context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
            let last = point(values.count - 1)
            context.fill(Path(ellipseIn: CGRect(x: last.x - 2.2, y: last.y - 2.2, width: 4.4, height: 4.4)), with: .color(color))
        }
    }
}

/// JSON text with keys, strings, numbers and literals in different colours.
func highlightedJSON(_ text: String) -> AttributedString {
    var result = AttributedString()
    var index = text.startIndex
    func append(_ slice: Substring, _ color: Color?) {
        var part = AttributedString(String(slice))
        if let color { part.foregroundColor = color }
        result += part
    }
    while index < text.endIndex {
        let character = text[index]
        if character == "\"" {
            var end = text.index(after: index)
            while end < text.endIndex, text[end] != "\"" {
                if text[end] == "\\", text.index(after: end) < text.endIndex { end = text.index(after: end) }
                end = text.index(after: end)
            }
            if end < text.endIndex { end = text.index(after: end) }
            // A string followed by a colon is a key.
            var after = end
            while after < text.endIndex, text[after] == " " { after = text.index(after: after) }
            let isKey = after < text.endIndex && text[after] == ":"
            append(text[index..<end], isKey ? Theme.accent : Theme.string)
            index = end
        } else if character.isNumber || character == "-" {
            var end = index
            while end < text.endIndex, text[end].isNumber || "+-.eE".contains(text[end]) { end = text.index(after: end) }
            append(text[index..<end], Theme.activity)
            index = end
        } else if character.isLetter {
            var end = index
            while end < text.endIndex, text[end].isLetter { end = text.index(after: end) }
            append(text[index..<end], Theme.json)
            index = end
        } else {
            var end = index
            while end < text.endIndex, !(text[end] == "\"" || text[end].isNumber || text[end] == "-" || text[end].isLetter) {
                end = text.index(after: end)
            }
            append(text[index..<end], Theme.textDim)
            index = end
        }
    }
    return result
}

func copyToPasteboard(_ text: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
}

/// Formats a number the way it appears in payloads: dot as decimal separator, no grouping.
func formatNumber(_ value: Double) -> String {
    if value == value.rounded(), abs(value) < 1e15 { return String(Int64(value)) }
    return String(format: "%.6g", locale: Locale(identifier: "en_US_POSIX"), value)
}

/// A count in few characters: 950, 12.4k, 3.1M.
func formatCompact(_ value: Int) -> String {
    switch value {
    case ..<1000: return "\(value)"
    case ..<1_000_000: return String(format: "%.1fk", locale: Locale(identifier: "en_US_POSIX"), Double(value) / 1000)
    default: return String(format: "%.1fM", locale: Locale(identifier: "en_US_POSIX"), Double(value) / 1_000_000)
    }
}
