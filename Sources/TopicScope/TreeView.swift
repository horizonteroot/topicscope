import SwiftUI
import TopicScopeCore

/// The left side: the topics as a tree, or the messages as they arrive.
struct BrowserCard: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                TabStrip(tabs: BrowserMode.allCases.map { ($0, $0.title) }, selection: $model.browserMode)
                Spacer()
                if model.browserMode == .tree {
                    Menu {
                        Picker("Expand", selection: $model.autoExpandLimit) {
                            ForEach(AutoExpandOption.all) { Text($0.name).tag($0.limit) }
                        }
                        Picker("Order", selection: $model.topicOrder) {
                            ForEach(TopicOrder.allCases) { Text($0.title).tag($0) }
                        }
                    } label: {
                        Label("View", systemImage: "arrow.up.arrow.down")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(Theme.textDim)
                    }
                    .menuStyle(.button)
                    .buttonStyle(.plain)
                    .fixedSize()
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            Divider().overlay(Theme.stroke)

            switch model.browserMode {
            case .tree: TreeView()
            case .feed: FeedView()
            }
        }
        .card()
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// MARK: - Tree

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
                            fontSize: 12.5 * model.fontScale
                        )
                        .id(row.id)
                    }
                }
                .padding(.vertical, 6)
            }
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
                    EmptyNote(
                        symbol: model.search.isEmpty ? "dot.radiowaves.left.and.right" : "magnifyingglass",
                        text: model.search.isEmpty ? "Waiting for messages…" : "No topic matches the search")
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

struct EmptyNote: View {
    let symbol: String
    let text: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(Theme.accent)
                .symbolEffect(.variableColor.iterative, options: .repeating)
            Text(text)
                .foregroundStyle(Theme.textDim)
        }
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
    @State private var hovering = false

    var body: some View {
        let node = row.node
        let active = highlight && Date().timeIntervalSince(node.lastActivity) < 0.6
        let step = fontSize * 1.35
        let rowHeight = fontSize + 13

        HStack(spacing: 6) {
            // Indent guides: one faint line per level above this one.
            HStack(spacing: 0) {
                ForEach(0..<row.depth, id: \.self) { _ in
                    Rectangle()
                        .fill(Theme.guide)
                        .frame(width: 1)
                        .frame(width: step, alignment: .center)
                }
            }
            .frame(height: rowHeight)

            Image(systemName: "chevron.right")
                .font(.system(size: fontSize * 0.7, weight: .bold))
                .foregroundStyle(Theme.textDim)
                .rotationEffect(.degrees(row.isExpanded ? 90 : 0))
                .opacity(node.hasChildren ? 1 : 0)
                .frame(width: fontSize + 2, height: rowHeight)
                .contentShape(Rectangle())
                .onTapGesture { model.toggle(row) }

            if node.isRoot {
                Image(systemName: "server.rack")
                    .font(.system(size: fontSize * 0.85))
                    .foregroundStyle(Theme.accent)
            }
            Text(node.isRoot ? node.name : (node.name.isEmpty ? "(empty)" : node.name))
                .font(Theme.mono(fontSize, weight: node.hasChildren ? .semibold : .regular))
                .foregroundStyle(node.name.isEmpty && !node.isRoot ? Theme.textDim : Color.primary)
                .layoutPriority(2)

            if node.hasChildren, !row.isExpanded || node.isRoot {
                Text(node.isRoot
                    ? "\(formatCompact(node.subtreeTopicCount)) topics · \(formatCompact(node.subtreeMessageCount)) messages"
                    : "\(formatCompact(node.subtreeTopicCount))")
                    .font(.system(size: fontSize * 0.8, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textDim)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Theme.well, in: Capsule())
                    .layoutPriority(1)
            }

            Spacer(minLength: 8)

            if let message = node.message {
                let kind = ValueKind(message)
                if kind == .number {
                    let values = node.history.suffix(28).compactMap { PayloadRenderer.number($0, topic: node.path, path: nil) }
                    if values.count > 2 {
                        Sparkline(values: values, color: kind.color.opacity(0.9))
                            .frame(width: 58, height: fontSize + 3)
                    }
                }
                Text(PayloadRenderer.preview(message, topic: node.path, limit: 90))
                    .font(Theme.mono(fontSize * 0.95, weight: kind == .number ? .medium : .regular))
                    .foregroundStyle(kind.color)
                    .truncationMode(.tail)
                    .frame(maxWidth: 360, alignment: .trailing)
            }

            Circle()
                .fill(Theme.activity)
                .frame(width: 6, height: 6)
                .shadow(color: Theme.activity.opacity(0.9), radius: active ? 5 : 0)
                .opacity(active ? 1 : 0)
        }
        .lineLimit(1)
        .padding(.leading, 6)
        .padding(.trailing, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack(alignment: .leading) {
                if isSelected {
                    RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.accentStrong.opacity(0.26))
                    Capsule().fill(Theme.accent).frame(width: 3).padding(.vertical, 5)
                } else if hovering {
                    RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.surfaceRaised)
                }
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Theme.activity.opacity(0), Theme.activity.opacity(0.20)], startPoint: .leading,
                            endPoint: .trailing)
                    )
                    // Folders only get the dot: with busy children they would glow all the time.
                    .opacity(active && node.message != nil ? 1 : 0)
            }
            .padding(.horizontal, 5)
        }
        .animation(.easeOut(duration: 0.55), value: active)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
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
                if let message = node.message, PayloadRenderer.number(message, topic: node.path, path: nil) != nil {
                    Button(model.isCharted(topic: node.path, jsonPath: nil) ? "Remove from Chart Deck" : "Add to Chart Deck") {
                        model.toggleChart(topic: node.path, jsonPath: nil)
                    }
                }
            }
            if node.hasChildren {
                Button(row.isExpanded ? "Collapse" : "Expand") { model.toggle(row) }
            }
        }
    }
}

// MARK: - Live feed

/// Every message as it arrives, newest on top.
struct FeedView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        let _ = model.revision
        let query = model.search.trimmingCharacters(in: .whitespaces).lowercased()
        let items = query.isEmpty
            ? model.feed
            : model.feed.filter { $0.topic.lowercased().contains(query) || ($0.message.text?.lowercased().contains(query) ?? false) }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(items) { item in
                    FeedRow(item: item, isSelected: model.selected?.path == item.topic, fontSize: 12.5 * model.fontScale)
                }
            }
            .padding(.vertical, 6)
        }
        .overlay {
            if items.isEmpty {
                EmptyNote(
                    symbol: query.isEmpty ? "waveform" : "magnifyingglass",
                    text: query.isEmpty ? "Waiting for messages…" : "No message matches the search")
            }
        }
    }
}

private struct FeedRow: View {
    @EnvironmentObject private var model: AppModel
    let item: FeedItem
    let isSelected: Bool
    let fontSize: CGFloat
    @State private var hovering = false

    var body: some View {
        let kind = ValueKind(item.message)
        let parts = item.topic.split(separator: "/", omittingEmptySubsequences: false)
        let parent = parts.dropLast().joined(separator: "/")
        HStack(spacing: 8) {
            Text(item.message.received.formatted(.dateTime.hour().minute().second()))
                .font(Theme.mono(fontSize * 0.88))
                .foregroundStyle(Theme.textFaint)
            Circle().fill(kind.color).frame(width: 6, height: 6)
            (Text(parent.isEmpty ? "" : parent + "/").foregroundStyle(Theme.textDim)
                + Text(String(parts.last ?? "")).foregroundStyle(Color.primary).fontWeight(.semibold))
                .font(Theme.mono(fontSize))
                .truncationMode(.head)
                .layoutPriority(1)
            if item.message.retain { Badge(text: "retained", color: Theme.activity) }
            Spacer(minLength: 8)
            Text(PayloadRenderer.preview(item.message, topic: item.topic, limit: 70))
                .font(Theme.mono(fontSize * 0.95))
                .foregroundStyle(kind.color)
                .frame(maxWidth: 380, alignment: .trailing)
        }
        .lineLimit(1)
        .padding(.horizontal, 12)
        .frame(height: fontSize + 13)
        .background {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(isSelected ? Theme.accentStrong.opacity(0.26) : (hovering ? Theme.surfaceRaised : Color.clear))
                .padding(.horizontal, 5)
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture { model.selected = model.node(at: item.topic) }
        .contextMenu {
            Button("Copy Topic") { copyToPasteboard(item.topic) }
            if let text = item.message.text {
                Button("Copy Value") { copyToPasteboard(text) }
            }
        }
    }
}
