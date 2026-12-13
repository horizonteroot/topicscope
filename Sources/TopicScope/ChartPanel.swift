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

/// A line over a soft gradient, with time along the bottom.
struct LineChart: View {
    let points: [ChartPoint]
    var color: Color = Theme.accent
    var showsAxes = true
    /// How many time labels fit under the chart.
    var timeMarks = 4

    var body: some View {
        let low = points.map(\.value).min() ?? 0
        let high = points.map(\.value).max() ?? 1
        let margin = max((high - low) * 0.12, abs(high) * 0.002, 1e-6)
        Chart(points) { point in
            AreaMark(
                x: .value("Time", point.date), yStart: .value("Base", low - margin), yEnd: .value("Value", point.value)
            )
            .interpolationMethod(.monotone)
            .foregroundStyle(LinearGradient(colors: [color.opacity(0.38), color.opacity(0.02)], startPoint: .top, endPoint: .bottom))
            LineMark(x: .value("Time", point.date), y: .value("Value", point.value))
                .interpolationMethod(.monotone)
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                .foregroundStyle(color)
            if point.id == points.last?.id {
                PointMark(x: .value("Time", point.date), y: .value("Value", point.value))
                    .symbolSize(46)
                    .foregroundStyle(Theme.activity)
            }
        }
        .chartYScale(domain: (low - margin)...(high + margin))
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: timeMarks)) { _ in
                if showsAxes {
                    AxisGridLine().foregroundStyle(Theme.guide)
                    AxisValueLabel(format: .dateTime.hour().minute().second())
                        .foregroundStyle(Theme.textFaint)
                }
            }
        }
        .chartYAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                if showsAxes {
                    AxisGridLine().foregroundStyle(Theme.guide)
                    AxisValueLabel().foregroundStyle(Theme.textFaint)
                }
            }
        }
    }
}

/// The pinned charts, side by side under the topics.
struct ChartDeck: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        GeometryReader { geometry in
            let count = CGFloat(model.charts.count)
            // Cards share the width; past four or so they keep a readable size and scroll.
            let width = max(200, (geometry.size.width - 10 * (count - 1)) / max(count, 1))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(model.charts) { pin in
                        ChartCard(pin: pin, revision: model.revision)
                            .frame(width: width)
                    }
                }
            }
        }
        .frame(height: 196)
    }
}

struct ChartCard: View {
    @EnvironmentObject private var model: AppModel
    let pin: ChartPin
    let revision: Int

    var body: some View {
        let points = model.node(at: pin.topic).map { chartPoints(for: $0, jsonPath: pin.jsonPath) } ?? []
        let last = points.last?.value
        let previous = points.dropLast().last?.value
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 6) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(pin.jsonPath ?? String(pin.topic.split(separator: "/").last ?? ""))
                        .font(.system(size: 12.5, weight: .semibold))
                        .lineLimit(1)
                    Text(pin.topic)
                        .font(Theme.mono(10))
                        .foregroundStyle(Theme.textDim)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
                .help(pin.title)
                Spacer(minLength: 4)
                IconButton(systemName: "scope", help: "Show this topic") {
                    model.selected = model.node(at: pin.topic)
                }
                IconButton(systemName: "xmark", help: "Remove chart") {
                    model.toggleChart(topic: pin.topic, jsonPath: pin.jsonPath)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(last.map(formatNumber) ?? "–")
                    .font(Theme.display(26))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                if let last, let previous, last != previous {
                    Trend(delta: last - previous)
                }
            }
            if points.count > 1 {
                LineChart(points: points, timeMarks: 2)
            } else {
                Text("Waiting for numeric values")
                    .font(.caption)
                    .foregroundStyle(Theme.textDim)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(12)
        .card()
    }
}

/// The change since the previous value: an arrow and the difference.
struct Trend: View {
    let delta: Double

    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: delta > 0 ? "arrow.up.right" : "arrow.down.right")
                .font(.system(size: 9, weight: .bold))
            Text(formatNumber(abs(delta)))
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .monospacedDigit()
        }
        .foregroundStyle(delta > 0 ? Theme.good : Theme.bad)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background((delta > 0 ? Theme.good : Theme.bad).opacity(0.14), in: Capsule())
    }
}
