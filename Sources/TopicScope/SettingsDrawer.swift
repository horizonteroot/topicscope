import SwiftUI
import TopicScopeCore

struct SettingsDrawer: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Settings").font(.title3.weight(.semibold))
                Spacer()
                IconButton(systemName: "chevron.left", help: "Close") {
                    withAnimation(.easeOut(duration: 0.2)) { model.showSettings = false }
                }
            }
            .padding(14)
            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Picker("Auto Expand", selection: $model.autoExpandLimit) {
                        ForEach(AutoExpandOption.all) { option in
                            Text(option.name).tag(option.limit)
                        }
                    }
                    Picker("Topic Order", selection: $model.topicOrder) {
                        ForEach(TopicOrder.allCases) { order in
                            Text(order.title).tag(order)
                        }
                    }
                    Toggle("Highlight Activity", isOn: $model.highlightActivity)
                    Toggle("Dark Mode", isOn: $model.darkMode)

                    Divider()
                    BrokerStatistics(revision: model.revision)
                }
                .padding(14)
            }

            Divider()
            Text("TopicScope \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev")")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(14)
        }
        .frame(width: 300)
        .frame(maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

/// Shows the broker's own `$SYS` figures when it publishes them.
struct BrokerStatistics: View {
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
        VStack(alignment: .leading, spacing: 6) {
            Text("Broker").font(.headline)
            if values.isEmpty {
                Text("No $SYS statistics received. The broker may not publish them, or the connection is not subscribed to $SYS/#.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                    ForEach(values, id: \.0) { title, value in
                        GridRow {
                            Text(title).foregroundStyle(.secondary)
                            Text(value).font(Theme.mono(12)).lineLimit(1)
                        }
                    }
                }
                .font(.callout)
            }
        }
    }
}
