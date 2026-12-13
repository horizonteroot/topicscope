import SwiftUI
import TopicScopeCore

/// View options, shown in a popover from the command bar.
struct SettingsPanel: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("View").font(.headline)
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 10) {
                GridRow {
                    Text("Auto expand").foregroundStyle(.secondary)
                    Picker("", selection: $model.autoExpandLimit) {
                        ForEach(AutoExpandOption.all) { Text($0.name).tag($0.limit) }
                    }
                    .labelsHidden()
                }
                GridRow {
                    Text("Topic order").foregroundStyle(.secondary)
                    Picker("", selection: $model.topicOrder) {
                        ForEach(TopicOrder.allCases) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                }
                GridRow {
                    Text("Text size").foregroundStyle(.secondary)
                    HStack(spacing: 6) {
                        Button { model.zoom(-0.1) } label: { Image(systemName: "textformat.size.smaller") }
                        Text("\(Int((model.fontScale * 100).rounded())) %")
                            .monospacedDigit()
                            .frame(width: 48)
                        Button { model.zoom(0.1) } label: { Image(systemName: "textformat.size.larger") }
                        Button("Reset") { model.zoom(nil) }
                    }
                }
            }
            Toggle("Highlight activity", isOn: $model.highlightActivity)
            Toggle("Dark appearance", isOn: $model.darkMode)
            Divider()
            Text("TopicScope \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev")")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(width: 320)
    }
}
