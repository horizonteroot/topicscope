import AppKit
import SwiftUI
import TopicScopeCore

/// The right side: everything about the selected topic, or about the
/// broker when nothing is selected.
struct InspectorView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if let node = model.selected {
                    TopicHeader(node: node)
                    if node.message != nil {
                        ValueHero(node: node, revision: model.revision)
                    }
                    TabStrip(tabs: tabs(for: node), selection: $model.inspectorTab)
                    switch model.inspectorTab {
                    case .value: ValueCard(node: node, revision: model.revision)
                    case .history: HistoryCard(node: node, revision: model.revision)
                    case .publish: PublishCard()
                    }
                    StatsRow(node: node, revision: model.revision)
                } else {
                    BrokerOverview(revision: model.revision)
                    PublishCard()
                }
            }
        }
        .scrollIndicators(.never)
    }

    private func tabs(for node: TopicNode) -> [(value: InspectorTab, title: String)] {
        [
            (.value, "Value"),
            (.history, node.history.count > 1 ? "History · \(node.history.count)" : "History"),
            (.publish, "Publish"),
        ]
    }
}

// MARK: - Topic header

struct TopicHeader: View {
    @EnvironmentObject private var model: AppModel
    let node: TopicNode
    @State private var confirmRecursive = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 2) {
                Text(node.isRoot ? "BROKER" : (node.hasChildren ? "BRANCH" : "TOPIC"))
                    .font(.system(size: 10, weight: .bold))
                    .kerning(0.8)
                    .foregroundStyle(Theme.textFaint)
                Spacer()
                IconButton(systemName: "doc.on.doc", help: "Copy topic") { copyToPasteboard(node.path) }
                if !node.isRoot {
                    if node.message != nil {
                        IconButton(systemName: "trash", help: "Delete retained topic") {
                            model.delete(node, recursive: false)
                        }
                    }
                    if node.hasChildren {
                        IconButton(systemName: "trash.slash", help: "Delete this topic and all subtopics") {
                            confirmRecursive = true
                        }
                    }
                }
                IconButton(systemName: "xmark", help: "Close") { model.selected = nil }
            }
            Breadcrumb(node: node)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .confirmationDialog(
            "Delete \(min(node.subtreeTopicCount + (node.message == nil ? 0 : 1), AppModel.recursiveDeleteLimit)) topics below \(node.path)?",
            isPresented: $confirmRecursive
        ) {
            Button("Delete", role: .destructive) { model.delete(node, recursive: true) }
        } message: {
            Text("An empty retained message is published to each topic. At most \(AppModel.recursiveDeleteLimit) topics are deleted at once.")
        }
    }
}

/// The topic path as a row of steps: click one to go to that level.
struct Breadcrumb: View {
    @EnvironmentObject private var model: AppModel
    let node: TopicNode

    var body: some View {
        if node.isRoot {
            Text(node.name).font(Theme.mono(13, weight: .semibold))
        } else {
            FlowLayout(spacing: 4) {
                ForEach(Array(node.lineage.enumerated()), id: \.offset) { index, level in
                    HStack(spacing: 4) {
                        if index > 0 {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(Theme.textFaint)
                        }
                        Button {
                            model.selected = level
                        } label: {
                            Text(level.name.isEmpty ? "(empty)" : level.name)
                                .font(Theme.mono(12.5, weight: level === node ? .bold : .medium))
                                .foregroundStyle(level === node ? Color.white : Theme.accent)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(
                                    level === node ? AnyShapeStyle(Theme.accentStrong) : AnyShapeStyle(Theme.accent.opacity(0.13)),
                                    in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

/// Lays out children left to right and wraps them onto new lines.
struct FlowLayout: Layout {
    var spacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(width: proposal.width ?? .infinity, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(width: bounds.width, subviews: subviews)
        for (index, origin) in result.origins.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y), proposal: .unspecified)
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (size: CGSize, origins: [CGPoint]) {
        var origins: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var lineHeight: CGFloat = 0
        var maxWidth: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += lineHeight + spacing
                lineHeight = 0
            }
            origins.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
            maxWidth = max(maxWidth, x - spacing)
        }
        return (CGSize(width: maxWidth, height: y + lineHeight), origins)
    }
}

// MARK: - Hero

/// The current value, large. Numbers get their trend, range and a chart.
struct ValueHero: View {
    @EnvironmentObject private var model: AppModel
    let node: TopicNode
    let revision: Int

    var body: some View {
        if let message = node.message {
            let kind = ValueKind(message)
            let points = kind == .number ? chartPoints(for: node, jsonPath: nil) : []
            let active = Date().timeIntervalSince(node.lastActivity) < 0.6
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Badge(text: kind.title, color: kind.color)
                    Badge(text: "QoS \(message.qos)")
                    if message.retain { Badge(text: "retained", color: Theme.activity) }
                    if message.isTruncated { Badge(text: "truncated", color: Theme.bad) }
                    Spacer()
                    Circle()
                        .fill(Theme.activity)
                        .frame(width: 7, height: 7)
                        .shadow(color: Theme.activity, radius: active ? 6 : 0)
                        .opacity(active ? 1 : 0.25)
                        .animation(.easeOut(duration: 0.5), value: active)
                    Text(message.received.formatted(date: .omitted, time: .standard))
                        .font(.system(size: 11.5))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textDim)
                }

                if kind == .number, let last = points.last {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(formatNumber(last.value))
                            .font(Theme.display(46))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .lineLimit(1)
                            .minimumScaleFactor(0.4)
                        if let previous = points.dropLast().last, previous.value != last.value {
                            Trend(delta: last.value - previous.value)
                        }
                        Spacer(minLength: 0)
                        pinButton
                    }
                    if points.count > 1 {
                        LineChart(points: points).frame(height: 120)
                        let values = points.map(\.value)
                        HStack(spacing: 8) {
                            StatTile(title: "Lowest", value: formatNumber(values.min() ?? 0))
                            StatTile(title: "Average", value: formatNumber((values.reduce(0, +) / Double(values.count) * 100).rounded() / 100))
                            StatTile(title: "Highest", value: formatNumber(values.max() ?? 0))
                        }
                    }
                } else if kind == .truthy || kind == .falsy || kind == .text, let text = message.text, text.count <= 40 {
                    Text(text.trimmingCharacters(in: .whitespacesAndNewlines))
                        .font(Theme.display(38))
                        .foregroundStyle(kind.color)
                        .lineLimit(1)
                        .minimumScaleFactor(0.4)
                        .textSelection(.enabled)
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(ByteCountFormatter.string(fromByteCount: Int64(message.originalSize), countStyle: .file))
                            .font(Theme.display(30))
                            .monospacedDigit()
                        Text(kind == .json ? "of JSON" : "payload")
                            .foregroundStyle(Theme.textDim)
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(LinearGradient(colors: [kind.color.opacity(0.16), kind.color.opacity(0.02)], startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            .card()
        }
    }

    private var pinButton: some View {
        let charted = model.isCharted(topic: node.path, jsonPath: nil)
        return Button {
            model.toggleChart(topic: node.path, jsonPath: nil)
        } label: {
            Label(charted ? "On deck" : "Add to deck", systemImage: charted ? "pin.fill" : "pin")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(charted ? Color.white : Theme.accent)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(charted ? AnyShapeStyle(Theme.accentStrong) : AnyShapeStyle(Theme.accent.opacity(0.14)), in: Capsule())
        }
        .buttonStyle(.plain)
        .help(charted ? "Remove from the chart deck" : "Keep this chart on screen in the chart deck")
    }
}

// MARK: - Value

struct ValueCard: View {
    @EnvironmentObject private var model: AppModel
    let node: TopicNode
    let revision: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let message = node.message {
                content(for: message)
            } else {
                Text(node.hasChildren ? "This level has no message of its own. Pick a topic below it." : "No message received on this topic.")
                    .font(.callout)
                    .foregroundStyle(Theme.textDim)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    @ViewBuilder
    private func content(for message: Message) -> some View {
        let rendered = PayloadRenderer.render(message, topic: node.path, format: node.format)
        let previous = model.compareWith ?? node.history.dropLast().last

        HStack(spacing: 6) {
            Picker("", selection: Binding(get: { node.format }, set: { model.setFormat($0, for: node) })) {
                ForEach(PayloadFormat.allCases) { Text($0.title).tag($0) }
            }
            .labelsHidden()
            .frame(width: 120)
            Spacer()
            if previous != nil {
                TabStrip(tabs: [(false, "Raw"), (true, "Diff")], selection: $model.showDiff)
            }
            IconButton(systemName: "doc.on.doc", help: "Copy value") { copyToPasteboard(rendered.text) }
            IconButton(systemName: "square.and.arrow.down", help: "Save value to file") { save(message) }
        }

        if model.showDiff, let previous {
            let old = PayloadRenderer.render(previous, topic: node.path, format: node.format).text
            DiffView(lines: LineDiff.diff(old: old, new: rendered.text))
            Text("Compared with the message of \(previous.received.formatted(date: .omitted, time: .standard))")
                .font(.caption)
                .foregroundStyle(Theme.textDim)
        } else {
            Group {
                if rendered.isJSON {
                    Text(highlightedJSON(rendered.text))
                } else {
                    Text(rendered.text.isEmpty ? " " : rendered.text)
                }
            }
            .font(Theme.mono(12))
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .well()
        }

        numericFields(message: message, rendered: rendered)
    }

    @ViewBuilder
    private func numericFields(message: Message, rendered: (text: String, isJSON: Bool)) -> some View {
        if rendered.isJSON {
            let paths = JSONFormatter.numericPaths(in: rendered.text, limit: 40)
            if !paths.isEmpty {
                Text("NUMERIC FIELDS")
                    .font(.system(size: 10, weight: .bold))
                    .kerning(0.8)
                    .foregroundStyle(Theme.textFaint)
                    .padding(.top, 2)
                VStack(spacing: 4) {
                    ForEach(paths, id: \.self) { path in
                        FieldRow(node: node, path: path, value: JSONFormatter.number(in: rendered.text, at: path))
                    }
                }
            }
        }
    }

    private func save(_ message: Message) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = (node.name.isEmpty ? "value" : node.name) + ".txt"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try message.payload.write(to: url)
        } catch {
            NSAlert(error: error).runModal()
        }
    }
}

/// One numeric field of a JSON payload: its trend, its value and a pin.
private struct FieldRow: View {
    @EnvironmentObject private var model: AppModel
    let node: TopicNode
    let path: String
    let value: Double?

    var body: some View {
        let charted = model.isCharted(topic: node.path, jsonPath: path)
        let values = node.history.suffix(40).compactMap { PayloadRenderer.number($0, topic: node.path, path: path) }
        HStack(spacing: 8) {
            Text(path)
                .font(Theme.mono(11.5, weight: .medium))
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 6)
            if values.count > 2 {
                Sparkline(values: values).frame(width: 84, height: 18)
            }
            if let value {
                Text(formatNumber(value))
                    .font(Theme.mono(12, weight: .semibold))
                    .foregroundStyle(Theme.number)
                    .frame(minWidth: 58, alignment: .trailing)
            }
            IconButton(
                systemName: charted ? "pin.fill" : "pin",
                help: charted ? "Remove from the chart deck" : "Add to the chart deck",
                tint: charted ? Theme.accent : nil
            ) {
                model.toggleChart(topic: node.path, jsonPath: path)
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, 4)
        .padding(.vertical, 3)
        .well(radius: 8)
    }
}

struct DiffView: View {
    let lines: [LineDiff.Line]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(lines) { line in
                HStack(alignment: .top, spacing: 6) {
                    Text(line.kind == .added ? "+" : (line.kind == .removed ? "−" : " "))
                        .foregroundStyle(color(for: line.kind) ?? Theme.textFaint)
                    Text(line.text.isEmpty ? " " : line.text)
                        .foregroundStyle(color(for: line.kind) ?? Color.primary)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 0.5)
                .background((color(for: line.kind) ?? .clear).opacity(0.14))
            }
        }
        .font(Theme.mono(12))
        .textSelection(.enabled)
        .padding(.vertical, 8)
        .well()
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    private func color(for kind: LineDiff.Kind) -> Color? {
        switch kind {
        case .added: return Theme.added
        case .removed: return Theme.removed
        case .same: return nil
        }
    }
}

// MARK: - History

struct HistoryCard: View {
    @EnvironmentObject private var model: AppModel
    let node: TopicNode
    let revision: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if node.history.isEmpty {
                Text("No message received on this topic.")
                    .font(.callout)
                    .foregroundStyle(Theme.textDim)
            } else {
                Text("Click a message to compare the current value with it.")
                    .font(.caption)
                    .foregroundStyle(Theme.textDim)
                VStack(spacing: 2) {
                    ForEach(node.history.reversed(), id: \.number) { message in
                        let isCompared = model.compareWith?.number == message.number
                        HStack(spacing: 8) {
                            Text(message.received.formatted(date: .omitted, time: .standard))
                                .foregroundStyle(Theme.textFaint)
                            Text(PayloadRenderer.preview(message, topic: node.path, limit: 60))
                                .foregroundStyle(isCompared ? Color.white : ValueKind(message).color)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                            IconButton(systemName: "doc.on.doc", help: "Copy this value") {
                                copyToPasteboard(PayloadRenderer.render(message, topic: node.path, format: node.format).text)
                            }
                        }
                        .font(Theme.mono(11.5))
                        .padding(.leading, 8)
                        .background(isCompared ? Theme.accentStrong.opacity(0.55) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                        .onTapGesture {
                            model.compareWith = isCompared ? nil : message
                            if !isCompared {
                                model.showDiff = true
                                model.inspectorTab = .value
                            }
                        }
                    }
                }
                .padding(4)
                .well()
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

// MARK: - Publish

struct PublishCard: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "paperplane.fill").foregroundStyle(Theme.accent)
                Text("Publish").font(.system(size: 13, weight: .semibold))
            }
            TextField("Topic", text: $model.publishTopic)
                .textFieldStyle(.plain)
                .font(Theme.mono(12))
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .well()
                .onChange(of: model.publishTopic) { model.userEditedPublishTopic() }

            TextEditor(text: $model.publishPayload)
                .font(Theme.mono(12))
                .frame(height: 110)
                .scrollContentBackground(.hidden)
                .padding(6)
                .well()

            HStack(spacing: 10) {
                Picker("QoS", selection: $model.publishQoS) {
                    ForEach(0..<3) { Text("\($0)").tag($0) }
                }
                .frame(width: 90)
                Toggle("Retain", isOn: $model.publishRetain)
                Spacer()
                Button("Format JSON") {
                    if let pretty = JSONFormatter.prettyPrint(model.publishPayload) { model.publishPayload = pretty }
                }
                .disabled(!JSONFormatter.isValid(model.publishPayload))
                Button {
                    model.publish()
                } label: {
                    Label("Publish", systemImage: "paperplane.fill")
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.accentStrong)
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(!model.canPublish)
            }

            if !model.publishHistory.isEmpty {
                Text("RECENTLY PUBLISHED")
                    .font(.system(size: 10, weight: .bold))
                    .kerning(0.8)
                    .foregroundStyle(Theme.textFaint)
                VStack(spacing: 0) {
                    ForEach(model.publishHistory) { record in
                        HStack(spacing: 8) {
                            Text(record.topic).lineLimit(1).truncationMode(.middle)
                            Text(record.payload.split(whereSeparator: \.isNewline).joined(separator: " "))
                                .foregroundStyle(Theme.accent)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .font(Theme.mono(11))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .contentShape(Rectangle())
                        .onTapGesture { model.restore(record) }
                        .help("Click to reuse this message")
                    }
                }
                .padding(.vertical, 4)
                .well()
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

// MARK: - Stats

struct StatsRow: View {
    let node: TopicNode
    let revision: Int

    var body: some View {
        HStack(spacing: 8) {
            StatTile(title: "Messages", value: formatCompact(node.messageCount))
            StatTile(title: "Subtopics", value: formatCompact(node.subtreeTopicCount))
            StatTile(title: "In subtopics", value: formatCompact(node.subtreeMessageCount - node.messageCount))
            if let message = node.message {
                StatTile(title: "Size", value: ByteCountFormatter.string(fromByteCount: Int64(message.originalSize), countStyle: .file))
            }
        }
    }
}

// MARK: - Broker

/// Shown while no topic is selected: the connection at a glance.
struct BrokerOverview: View {
    @EnvironmentObject private var model: AppModel
    let revision: Int

    private static let entries: [(title: String, topic: String)] = [
        ("Version", "$SYS/broker/version"),
        ("Uptime", "$SYS/broker/uptime"),
        ("Clients connected", "$SYS/broker/clients/connected"),
        ("Clients total", "$SYS/broker/clients/total"),
        ("Subscriptions", "$SYS/broker/subscriptions/count"),
        ("Retained messages", "$SYS/broker/retained messages/count"),
        ("Messages received", "$SYS/broker/messages/received"),
        ("Messages sent", "$SYS/broker/messages/sent"),
        ("Received / min", "$SYS/broker/load/messages/received/1min"),
        ("Sent / min", "$SYS/broker/load/messages/sent/1min"),
    ]

    var body: some View {
        let values = Self.entries.compactMap { entry in
            model.node(at: entry.topic)?.message?.text.map { (entry.title, $0) }
        }
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(Theme.accentStrong.gradient, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(model.activeProfile?.name ?? "Broker")
                        .font(Theme.display(19))
                    Text(model.activeProfile?.address ?? "")
                        .font(Theme.mono(11))
                        .foregroundStyle(Theme.textDim)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            Sparkline(values: model.rateHistory, color: Theme.accent)
                .frame(height: 54)
            HStack(spacing: 8) {
                StatTile(title: "Topics", value: formatCompact(model.topicCount))
                StatTile(title: "Messages", value: formatCompact(model.messageCount))
                StatTile(title: "Per second", value: String(format: "%.1f", model.rate), tint: Theme.accent)
            }
            if values.isEmpty {
                Text("Select a topic to see its value, history and statistics. The broker publishes no $SYS statistics, or this connection is not subscribed to $SYS/#.")
                    .font(.caption)
                    .foregroundStyle(Theme.textDim)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 5) {
                    ForEach(values, id: \.0) { title, value in
                        GridRow {
                            Text(title).foregroundStyle(Theme.textDim)
                            Text(value).font(Theme.mono(12)).lineLimit(1)
                        }
                    }
                }
                .font(.callout)
                Text("Select a topic to see its value, history and statistics.")
                    .font(.caption)
                    .foregroundStyle(Theme.textFaint)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}
