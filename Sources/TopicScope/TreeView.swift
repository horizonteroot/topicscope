import SwiftUI
import TopicScopeCore

struct TreeView: View {
    @EnvironmentObject private var model: AppModel
    @FocusState private var focused: Bool

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(model.rows) { row in
                        TreeRowView(
                            row: row,
                            revision: model.revision,
                            isSelected: row.node === model.selected,
                            highlight: model.highlightActivity,
                            fontSize: 13 * model.fontScale
                        )
                        .id(row.id)
                    }
                }
                .padding(.vertical, 6)
            }
            .background(Color(nsColor: .textBackgroundColor))
            .focusable()
            .focusEffectDisabled()
            .focused($focused)
            .onKeyPress(.downArrow) { move(1, proxy) }
            .onKeyPress(.upArrow) { move(-1, proxy) }
            .onKeyPress(.leftArrow) { model.collapseOrSelectParent(); return .handled }
            .onKeyPress(.rightArrow) { model.expandSelection(); return .handled }
            .onAppear { focused = true }
            .overlay {
                if model.rows.count <= 1, model.activeProfile != nil {
                    Text(model.search.isEmpty ? "Waiting for messages…" : "No topic matches the search")
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func move(_ offset: Int, _ proxy: ScrollViewProxy) -> KeyPress.Result {
        model.moveSelection(by: offset)
        if let selected = model.selected { proxy.scrollTo(ObjectIdentifier(selected)) }
        return .handled
    }
}

struct TreeRowView: View {
    @EnvironmentObject private var model: AppModel
    let row: TreeRow
    /// Not read directly; a new value makes SwiftUI re-evaluate the row with fresh node data.
    let revision: Int
    let isSelected: Bool
    let highlight: Bool
    let fontSize: CGFloat

    var body: some View {
        let node = row.node
        let active = highlight && Date().timeIntervalSince(node.lastActivity) < 0.6

        HStack(spacing: 4) {
            Image(systemName: "arrowtriangle.right.fill")
                .font(.system(size: fontSize * 0.6))
                .rotationEffect(.degrees(row.isExpanded ? 90 : 0))
                .opacity(node.hasChildren ? 0.8 : 0)
                .frame(width: fontSize, height: fontSize + 6)
                .contentShape(Rectangle())
                .onTapGesture { model.toggle(row) }

            Text(node.isRoot ? node.name : (node.name.isEmpty ? "(empty)" : node.name))
                .fontWeight(node.hasChildren ? .semibold : .regular)
                .foregroundStyle(node.name.isEmpty && !node.isRoot ? .secondary : .primary)

            if node.hasChildren, !row.isExpanded || node.isRoot {
                Text("(\(node.subtreeTopicCount) \(node.subtreeTopicCount == 1 ? "topic" : "topics"), \(node.subtreeMessageCount) \(node.subtreeMessageCount == 1 ? "message" : "messages"))")
                    .foregroundStyle(.secondary)
            }

            if let message = node.message {
                Text("=").foregroundStyle(.secondary)
                Text(PayloadRenderer.preview(message, topic: node.path))
                    .foregroundStyle(Theme.accent)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            Spacer(minLength: 0)
        }
        .font(Theme.mono(fontSize))
        .lineLimit(1)
        .padding(.leading, CGFloat(row.depth) * fontSize * 1.2 + 8)
        .padding(.trailing, 8)
        .padding(.vertical, 1.5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            isSelected ? Theme.accent.opacity(0.28) : (active ? Theme.activity.opacity(0.3) : Color.clear)
        )
        .animation(.easeOut(duration: 0.5), value: active)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { model.toggle(row) }
        .onTapGesture {
            model.selected = node
            if node.hasChildren, !row.isExpanded { model.toggle(row) }
        }
        .contextMenu {
            if !node.isRoot {
                Button("Copy Topic") { copyToPasteboard(node.path) }
                if let text = node.message?.text {
                    Button("Copy Value") { copyToPasteboard(text) }
                }
            }
            if node.hasChildren {
                Button(row.isExpanded ? "Collapse" : "Expand") { model.toggle(row) }
            }
        }
    }
}
