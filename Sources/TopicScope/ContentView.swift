import SwiftUI
import TopicScopeCore

struct ContentView: View {
    @EnvironmentObject private var model: AppModel
    @State private var chartHeight: CGFloat = 230

    var body: some View {
        VStack(spacing: 0) {
            HeaderBar()
            HSplitView {
                VStack(spacing: 0) {
                    TreeView()
                        .frame(minWidth: 360, minHeight: 160)
                    if !model.charts.isEmpty {
                        ResizeHandle(height: $chartHeight)
                        ChartPanel()
                            .frame(height: chartHeight)
                    }
                }
                SidebarView()
                    .frame(minWidth: 340, idealWidth: 420, maxWidth: 700)
            }
        }
        .overlay(alignment: .leading) {
            if model.showSettings {
                ZStack(alignment: .leading) {
                    Color.black.opacity(0.35)
                        .onTapGesture { withAnimation(.easeOut(duration: 0.2)) { model.showSettings = false } }
                    SettingsDrawer()
                        .transition(.move(edge: .leading))
                }
            }
        }
        .sheet(isPresented: $model.showConnectionSheet) {
            ConnectionView()
                .interactiveDismissDisabled()
        }
    }
}

struct HeaderBar: View {
    @EnvironmentObject private var model: AppModel
    @FocusState private var searchFocused: Bool

    var body: some View {
        HStack(spacing: 12) {
            Button {
                withAnimation(.easeOut(duration: 0.2)) { model.showSettings.toggle() }
            } label: {
                Image(systemName: "line.3.horizontal").font(.title3)
            }
            .buttonStyle(.plain)
            .help("Settings")

            Text("TopicScope").font(.title3.weight(.semibold))

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                TextField("Search…", text: $model.search)
                    .textFieldStyle(.plain)
                    .focused($searchFocused)
                if !model.search.isEmpty {
                    Button { model.search = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 6))
            .frame(maxWidth: 380)

            Spacer()

            if model.activeProfile != nil {
                Button {
                    model.paused.toggle()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: model.paused ? "play.fill" : "pause.fill")
                        if model.paused, model.pendingCount > 0 {
                            Text("\(model.pendingCount)").font(.caption.monospacedDigit())
                        }
                    }
                }
                .buttonStyle(.plain)
                .help(model.paused ? "Resume updates" : "Pause updates")

                Button {
                    model.disconnect()
                } label: {
                    Label("DISCONNECT", systemImage: "bolt.slash.fill").font(.callout.weight(.semibold))
                }
                .buttonStyle(.plain)

                ConnectionIndicator()
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .frame(height: 46)
        .background(Theme.header)
        .background {
            Button("") { searchFocused = true }
                .keyboardShortcut("f")
                .hidden()
        }
    }
}

struct ConnectionIndicator: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        let state = model.state
        HStack(spacing: 6) {
            Circle()
                .fill(state.connected ? Color.green : (state.connecting ? Color.orange : Color.red))
                .frame(width: 10, height: 10)
            if !state.connected {
                Text(state.connecting ? "Connecting…" : "Offline").font(.caption)
            }
        }
        .help(state.error ?? (state.connected ? "Connected to \(model.activeProfile?.address ?? "")" : "Not connected"))
    }
}

/// A thin horizontal bar that resizes the panel below it when dragged.
struct ResizeHandle: View {
    @Binding var height: CGFloat
    @State private var startHeight: CGFloat?

    var body: some View {
        Rectangle()
            .fill(Color(nsColor: .separatorColor))
            .frame(height: 1)
            .padding(.vertical, 3)
            .background(Color(nsColor: .windowBackgroundColor))
            .contentShape(Rectangle())
            .onHover { inside in
                if inside { NSCursor.resizeUpDown.push() } else { NSCursor.pop() }
            }
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { value in
                        let start = startHeight ?? height
                        startHeight = start
                        height = min(600, max(120, start - value.translation.height))
                    }
                    .onEnded { _ in startHeight = nil }
            )
    }
}
