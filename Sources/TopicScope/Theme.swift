import SwiftUI

enum Theme {
    static let header = Color(red: 0.13, green: 0.36, blue: 0.47)
    static let accent = Color(red: 0.17, green: 0.63, blue: 0.72)
    static let activity = Color(red: 0.98, green: 0.75, blue: 0.18)
    static let added = Color.green
    static let removed = Color.red

    static func mono(_ size: CGFloat) -> Font { .system(size: size, design: .monospaced) }
}

/// A titled, collapsible section of the sidebar.
struct Panel<Content: View, Accessory: View>: View {
    let title: String
    @State private var expanded: Bool
    @ViewBuilder var accessory: () -> Accessory
    @ViewBuilder var content: () -> Content

    init(_ title: String, expanded: Bool = true, @ViewBuilder accessory: @escaping () -> Accessory, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        _expanded = State(initialValue: expanded || CommandLine.arguments.contains("--expand-panels"))
        self.accessory = accessory
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) { expanded.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .rotationEffect(.degrees(expanded ? 90 : 0))
                        Text(title).font(.headline)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Spacer()
                if expanded { accessory() }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            if expanded {
                content()
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
            }
            Divider()
        }
    }
}

extension Panel where Accessory == EmptyView {
    init(_ title: String, expanded: Bool = true, @ViewBuilder content: @escaping () -> Content) {
        self.init(title, expanded: expanded, accessory: { EmptyView() }, content: content)
    }
}

struct IconButton: View {
    let systemName: String
    let help: String
    var tint: Color?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .foregroundStyle(tint ?? .secondary)
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

struct Badge: View {
    let text: String
    var color: Color = .secondary

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.2), in: Capsule())
            .foregroundStyle(color)
    }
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
