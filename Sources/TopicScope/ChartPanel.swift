import Charts
import SwiftUI
import TopicScopeCore

struct ChartPoint: Identifiable {
    let id: Int
    let date: Date
    let value: Double
}

func chartPoints(for node: TopicNode, jsonPath: String?) -> [ChartPoint] {
    node.history.compactMap { message in
        PayloadRenderer.number(message, topic: node.path, path: jsonPath).map {
            ChartPoint(id: message.number, date: message.received, value: $0)
        }
    }
}

struct LineChart: View {
    let points: [ChartPoint]

    var body: some View {
        Chart(points) { point in
            LineMark(x: .value("Time", point.date), y: .value("Value", point.value))
                .interpolationMethod(.stepEnd)
                .foregroundStyle(Theme.accent)
            if points.count < 40 {
                PointMark(x: .value("Time", point.date), y: .value("Value", point.value))
                    .symbolSize(18)
                    .foregroundStyle(Theme.accent)
            }
        }
        .chartYScale(domain: .automatic(includesZero: false))
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.hour().minute().second())
            }
        }
    }
}

struct ChartPanel: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: 10)], spacing: 10) {
                ForEach(model.charts) { pin in
                    ChartCard(pin: pin, revision: model.revision)
                }
            }
            .padding(10)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

struct ChartCard: View {
    @EnvironmentObject private var model: AppModel
    let pin: ChartPin
    let revision: Int

    var body: some View {
        let points = model.node(at: pin.topic).map { chartPoints(for: $0, jsonPath: pin.jsonPath) } ?? []
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(pin.title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(pin.title)
                Spacer()
                if let last = points.last {
                    Text(formatNumber(last.value))
                        .font(Theme.mono(11))
                        .foregroundStyle(Theme.accent)
                }
                IconButton(systemName: "xmark", help: "Remove chart") {
                    model.toggleChart(topic: pin.topic, jsonPath: pin.jsonPath)
                }
            }
            if points.isEmpty {
                Text("No numeric values yet")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 110)
            } else {
                LineChart(points: points).frame(height: 110)
            }
        }
        .padding(10)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
    }
}
