import AppKit
import SwiftUI
import TopicScopeCore

struct SidebarView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let node = model.selected {
                    TopicPanel(node: node)
                    ValuePanel(node: node, revision: model.revision)
                    HistoryPanel(node: node, revision: model.revision)
                }
                PublishPanel()
                if let node = model.selected {
                    StatsPanel(node: node, revision: model.revision)
                } else {
                    Text("Select a topic to see its value, history and statistics.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .padding(12)
                }
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

// MARK: - Topic

struct TopicPanel: View {
    @EnvironmentObject private var model: AppModel
    let node: TopicNode
    @State private var confirmRecursive = false

    var body: some View {
        Panel("Topic") {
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
        } content: {
            Breadcrumb(node: node)
        }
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

struct Breadcrumb: View {
    @EnvironmentObject private var model: AppModel
    let node: TopicNode

    var body: some View {
        if node.isRoot {
            Text(node.name).font(Theme.mono(12)).foregroundStyle(.secondary)
        } else {
            FlowLayout(spacing: 2) {
                ForEach(Array(node.lineage.enumerated()), id: \.offset) { index, level in
                    HStack(spacing: 2) {
                        if index > 0 { Text("/").foregroundStyle(.secondary) }
                        Button(level.name.isEmpty ? "(empty)" : level.name) { model.selected = level }
                            .buttonStyle(.plain)
                            .foregroundStyle(level === node ? Color.primary : Theme.accent)
                    }
                }
            }
            .font(Theme.mono(12))
            .textSelection(.enabled)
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

// MARK: - Value

struct ValuePanel: View {
    @EnvironmentObject private var model: AppModel
    let node: TopicNode
    let revision: Int

    var body: some View {
        Panel("Value") {
            if let message = node.message {
                IconButton(systemName: "doc.on.doc", help: "Copy value") {
                    copyToPasteboard(PayloadRenderer.render(message, topic: node.path, format: node.format).text)
                }
                IconButton(systemName: "square.and.arrow.down", help: "Save value to file") { save(message) }
            }
        } content: {
            if let message = node.message {
                content(for: message)
            } else {
                Text("No message received on this topic.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private func content(for message: Message) -> some View {
        let rendered = PayloadRenderer.render(message, topic: node.path, format: node.format)
        let previous = model.compareWith ?? node.history.dropLast().last

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Badge(text: "QoS \(message.qos)")
                if message.retain { Badge(text: "retained", color: .orange) }
                if message.isTruncated { Badge(text: "truncated", color: .red) }
                Spacer()
                Text(message.received.formatted(date: .numeric, time: .standard))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack {
                Picker("", selection: Binding(get: { node.format }, set: { model.setFormat($0, for: node) })) {
                    ForEach(PayloadFormat.allCases) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .frame(width: 130)
                Spacer()
                Picker("", selection: $model.showDiff) {
                    Text("Raw").tag(false)
                    Text("Diff").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 110)
                .disabled(previous == nil)
            }

            if model.showDiff, let previous {
                let old = PayloadRenderer.render(previous, topic: node.path, format: node.format).text
                DiffView(lines: LineDiff.diff(old: old, new: rendered.text))
                Text("Compared with the message of \(previous.received.formatted(date: .omitted, time: .standard))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text(rendered.text.isEmpty ? " " : rendered.text)
                    .font(Theme.mono(12))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
            }

            Text("\(message.originalSize) bytes")
                .font(.caption)
                .foregroundStyle(.secondary)

            numericFields(message: message, rendered: rendered)
        }
    }

    @ViewBuilder
    private func numericFields(message: Message, rendered: (text: String, isJSON: Bool)) -> some View {
        if rendered.isJSON {
            let paths = JSONFormatter.numericPaths(in: rendered.text, limit: 40)
            if !paths.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Numeric fields").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    ForEach(paths, id: \.self) { path in
                        HStack(spacing: 6) {
                            chartToggle(jsonPath: path)
                            Text(path).font(Theme.mono(11)).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            if let value = JSONFormatter.number(in: rendered.text, at: path) {
                                Text(formatNumber(value))
                                    .font(Theme.mono(11))
                                    .foregroundStyle(Theme.accent)
                            }
                        }
                    }
                }
            }
        } else if PayloadRenderer.number(message, topic: node.path, path: nil) != nil {
            HStack(spacing: 6) {
                chartToggle(jsonPath: nil)
                Text(model.isCharted(topic: node.path, jsonPath: nil) ? "Remove from chart panel" : "Add to chart panel")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func chartToggle(jsonPath: String?) -> some View {
        let charted = model.isCharted(topic: node.path, jsonPath: jsonPath)
        return IconButton(
            systemName: charted ? "chart.xyaxis.line" : "chart.line.uptrend.xyaxis",
            help: charted ? "Remove from chart panel" : "Add to chart panel",
            tint: charted ? Theme.accent : nil
        ) {
            model.toggleChart(topic: node.path, jsonPath: jsonPath)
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

struct DiffView: View {
    let lines: [LineDiff.Line]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(lines) { line in
                HStack(alignment: .top, spacing: 6) {
                    Text(line.kind == .added ? "+" : (line.kind == .removed ? "−" : " "))
                        .foregroundStyle(.secondary)
                    Text(line.text.isEmpty ? " " : line.text)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 6)
                .background(background(for: line.kind))
            }
        }
        .font(Theme.mono(12))
        .textSelection(.enabled)
        .padding(.vertical, 6)
        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
    }

    private func background(for kind: LineDiff.Kind) -> Color {
        switch kind {
        case .added: return Theme.added.opacity(0.22)
        case .removed: return Theme.removed.opacity(0.22)
        case .same: return .clear
        }
    }
}

// MARK: - History

struct HistoryPanel: View {
    @EnvironmentObject private var model: AppModel
    let node: TopicNode
    let revision: Int

    var body: some View {
        if node.history.count > 1 {
            Panel("History (\(node.history.count))", expanded: false) {
                let points = chartPoints(for: node, jsonPath: nil)
                VStack(alignment: .leading, spacing: 8) {
                    if points.count > 1 {
                        LineChart(points: points).frame(height: 120)
                    }
                    VStack(spacing: 0) {
                        ForEach(node.history.reversed(), id: \.number) { message in
                            let isCompared = model.compareWith?.number == message.number
                            HStack(spacing: 8) {
                                Text(message.received.formatted(date: .omitted, time: .standard))
                                    .foregroundStyle(.secondary)
                                Text(PayloadRenderer.preview(message, topic: node.path, limit: 60))
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                                IconButton(systemName: "doc.on.doc", help: "Copy this value") {
                                    copyToPasteboard(PayloadRenderer.render(message, topic: node.path, format: node.format).text)
                                }
                            }
                            .font(Theme.mono(11))
                            .padding(.horizontal, 6)
                            .background(isCompared ? Theme.accent.opacity(0.25) : Color.clear)
                            .contentShape(Rectangle())
                            .onTapGesture { model.compareWith = isCompared ? nil : message }
                            .help("Click to compare the current value with this one")
                        }
                    }
                    .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                }
            }
        }
    }
}

// MARK: - Publish

struct PublishPanel: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Panel("Publish") {
            VStack(alignment: .leading, spacing: 8) {
                TextField("Topic", text: $model.publishTopic)
                    .textFieldStyle(.roundedBorder)
                    .font(Theme.mono(12))
                    .onChange(of: model.publishTopic) { model.userEditedPublishTopic() }

                TextEditor(text: $model.publishPayload)
                    .font(Theme.mono(12))
                    .frame(height: 110)
                    .scrollContentBackground(.hidden)
                    .padding(4)
                    .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.3)))

                HStack(spacing: 10) {
                    Picker("QoS", selection: $model.publishQoS) {
                        ForEach(0..<3) { Text("\($0)").tag($0) }
                    }
                    .frame(width: 90)
                    Toggle("retain", isOn: $model.publishRetain)
                    Spacer()
                    Button("Format JSON") {
                        if let pretty = JSONFormatter.prettyPrint(model.publishPayload) { model.publishPayload = pretty }
                    }
                    .disabled(!JSONFormatter.isValid(model.publishPayload))
                    Button("Publish") { model.publish() }
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.accent)
                        .keyboardShortcut(.return, modifiers: .command)
                        .disabled(!model.canPublish)
                }

                if !model.publishHistory.isEmpty {
                    Text("Recently published").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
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
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .contentShape(Rectangle())
                            .onTapGesture { model.restore(record) }
                            .help("Click to reuse this message")
                        }
                    }
                    .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                }
            }
        }
    }
}

// MARK: - Stats

struct StatsPanel: View {
    let node: TopicNode
    let revision: Int

    var body: some View {
        Panel("Stats") {
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 4) {
                GridRow {
                    Text("Messages").foregroundStyle(.secondary)
                    Text("\(node.messageCount)")
                }
                GridRow {
                    Text("Subtopics").foregroundStyle(.secondary)
                    Text("\(node.subtreeTopicCount)")
                }
                GridRow {
                    Text("Messages in subtopics").foregroundStyle(.secondary)
                    Text("\(node.subtreeMessageCount - node.messageCount)")
                }
            }
            .font(.callout.monospacedDigit())
        }
    }
}
