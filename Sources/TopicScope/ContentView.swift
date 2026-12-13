import SwiftUI
import TopicScopeCore

struct ContentView: View {
    @EnvironmentObject private var model: AppModel
    @AppStorage("inspectorWidth") private var inspectorWidth = 430.0

    var body: some View {
        ZStack {
            Backdrop()
            if model.showConnectionSheet || model.activeProfile == nil {
                WelcomeView()
                    .transition(.opacity)
            } else {
                VStack(spacing: 0) {
                    CommandBar()
                    HStack(spacing: 0) {
                        VStack(spacing: 10) {
                            BrowserCard()
                            if !model.charts.isEmpty {
                                ChartDeck()
                                    .transition(.move(edge: .bottom).combined(with: .opacity))
                            }
                        }
                        .frame(minWidth: 380)
                        WidthHandle(width: $inspectorWidth)
                        InspectorView()
                            .frame(width: inspectorWidth)
                    }
                    .padding([.horizontal, .bottom], 12)
                    .animation(.spring(duration: 0.35), value: model.charts.isEmpty)
                }
                .transition(.opacity)
            }
        }
        .ignoresSafeArea(.container, edges: .top)
        .animation(.easeInOut(duration: 0.25), value: model.showConnectionSheet)
    }
}

// MARK: - Command bar

/// The strip across the top: where you are connected, the search, and how
/// much is going through the broker right now.
struct CommandBar: View {
    @EnvironmentObject private var model: AppModel
    @FocusState private var searchFocused: Bool

    var body: some View {
        HStack(spacing: 10) {
            ConnectionPill()

            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(Theme.textDim)
                TextField("Search topics and values", text: $model.search)
                    .textFieldStyle(.plain)
                    .focused($searchFocused)
                if model.search.isEmpty {
                    Text("⌘F")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Theme.textFaint)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.stroke))
                } else {
                    Button { model.search = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain)
                        .foregroundStyle(Theme.textDim)
                }
            }
            .padding(.horizontal, 11)
            .frame(height: 32)
            .background(Theme.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(searchFocused ? Theme.accent.opacity(0.7) : Theme.stroke))
            .frame(maxWidth: 440)

            Spacer(minLength: 8)

            PulseMeter()

            HStack(spacing: 14) {
                figure(formatCompact(model.topicCount), "topics")
                figure(formatCompact(model.messageCount), "messages")
            }
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(Theme.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.stroke))

            Button {
                model.paused.toggle()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: model.paused ? "play.fill" : "pause.fill")
                    if model.paused {
                        Text(model.pendingCount > 0 ? "\(formatCompact(model.pendingCount)) waiting" : "Paused")
                            .font(.system(size: 11.5, weight: .semibold))
                            .monospacedDigit()
                    }
                }
                .foregroundStyle(model.paused ? Color.black.opacity(0.8) : Color.primary)
                .padding(.horizontal, model.paused ? 11 : 0)
                .frame(minWidth: 32, minHeight: 32)
                .background(model.paused ? AnyShapeStyle(Theme.warning) : AnyShapeStyle(Theme.surface), in: Capsule())
                .overlay(Capsule().strokeBorder(Theme.stroke))
            }
            .buttonStyle(.plain)
            .help(model.paused ? "Resume updates" : "Pause updates")

            Button {
                model.showSettings.toggle()
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .frame(width: 32, height: 32)
                    .background(Theme.surface, in: Circle())
                    .overlay(Circle().strokeBorder(Theme.stroke))
            }
            .buttonStyle(.plain)
            .help("View settings")
            .popover(isPresented: $model.showSettings, arrowEdge: .bottom) {
                SettingsPanel()
                    .environmentObject(model)
            }
        }
        .padding(.leading, 84)
        .padding(.trailing, 12)
        .frame(height: 52)
        .background {
            Button("") { searchFocused = true }
                .keyboardShortcut("f")
                .hidden()
        }
    }

    private func figure(_ value: String, _ label: String) -> some View {
        HStack(spacing: 4) {
            Text(value)
                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                .monospacedDigit()
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.textDim)
        }
    }
}

/// Which broker this is and whether the connection is up. Click for actions.
struct ConnectionPill: View {
    @EnvironmentObject private var model: AppModel
    @State private var pulsing = false

    var body: some View {
        let state = model.state
        let color = state.connected ? Theme.good : (state.connecting ? Theme.warning : Theme.bad)
        Menu {
            if let error = state.error {
                Text(error)
                Divider()
            }
            if let profile = model.activeProfile {
                Button("Copy Address") { copyToPasteboard(profile.address) }
            }
            Button(model.paused ? "Resume Updates" : "Pause Updates") { model.paused.toggle() }
            Divider()
            Button("Disconnect") { model.disconnect() }
        } label: {
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(color.opacity(0.35))
                        .frame(width: 16, height: 16)
                        .scaleEffect(pulsing ? 1.0 : 0.45)
                        .opacity(pulsing ? 0 : 1)
                    Circle().fill(color).frame(width: 8, height: 8)
                }
                .frame(width: 16, height: 16)
                VStack(alignment: .leading, spacing: 0) {
                    Text(model.activeProfile?.name ?? "")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Color.primary)
                        .lineLimit(1)
                    Text(state.connected ? (model.activeProfile?.host ?? "") : (state.connecting ? "Connecting…" : "Offline"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(Theme.textDim)
                        .lineLimit(1)
                }
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Theme.textFaint)
            }
            .padding(.leading, 8)
            .padding(.trailing, 11)
            .frame(height: 36)
            .background(Theme.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.stroke))
            .contentShape(Capsule())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .fixedSize()
        .help(state.error ?? (state.connected ? "Connected to \(model.activeProfile?.address ?? "")" : "Not connected"))
        .onAppear {
            withAnimation(.easeOut(duration: 1.6).repeatForever(autoreverses: false)) { pulsing = true }
        }
    }
}

/// Messages per second over the last minute, as a row of bars.
struct PulseMeter: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        let samples = Array(model.rateHistory.suffix(32))
        let peak = max(samples.max() ?? 0, 1)
        HStack(spacing: 9) {
            Canvas { context, size in
                let step = size.width / CGFloat(samples.count)
                for (index, sample) in samples.enumerated() {
                    let height = max(2, (size.height - 2) * CGFloat(sample / peak))
                    let rect = CGRect(x: CGFloat(index) * step, y: size.height - height, width: max(1.5, step - 1.5), height: height)
                    let recent = Double(index) / Double(max(1, samples.count - 1))
                    context.fill(
                        Path(roundedRect: rect, cornerRadius: 1),
                        with: .color(Theme.accent.opacity(0.25 + 0.75 * recent)))
                }
            }
            .frame(width: 84, height: 18)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(model.rate < 10 ? String(format: "%.1f", model.rate) : formatCompact(Int(model.rate.rounded())))
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text("msg/s")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Theme.textDim)
            }
            .frame(minWidth: 62, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .frame(height: 32)
        .background(Theme.surface, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.stroke))
        .help("Messages received per second over the last half minute")
    }
}

/// The gap between the browser and the inspector: drag it to resize them.
struct WidthHandle: View {
    @Binding var width: Double
    @State private var start: Double?
    @State private var hovering = false

    var body: some View {
        Capsule()
            .fill(hovering || start != nil ? Theme.accent.opacity(0.7) : Color.clear)
            .frame(width: 3, height: 44)
            .frame(width: 12)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .onHover { inside in
                hovering = inside
                if inside { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
            }
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { value in
                        let origin = start ?? width
                        start = origin
                        width = min(720, max(340, origin - value.translation.width))
                    }
                    .onEnded { _ in start = nil }
            )
    }
}
