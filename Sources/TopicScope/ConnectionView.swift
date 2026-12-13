import AppKit
import SwiftUI
import TopicScopeCore

/// The first screen: pick a broker, or set one up.
struct WelcomeView: View {
    @EnvironmentObject private var model: AppModel
    @State private var page = Page.connection

    enum Page: String, CaseIterable, Identifiable {
        case connection, subscriptions, certificates
        var id: String { rawValue }
        var title: String { rawValue.capitalized }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 28) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 14) {
                    LogoMark().frame(width: 58, height: 58)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("TopicScope").font(Theme.display(32))
                        Text("Every MQTT topic, live.")
                            .font(.system(size: 14))
                            .foregroundStyle(Theme.textDim)
                    }
                }

                HStack {
                    Text("CONNECTIONS")
                        .font(.system(size: 10.5, weight: .bold))
                        .kerning(0.9)
                        .foregroundStyle(Theme.textFaint)
                    Spacer()
                    IconButton(systemName: "plus", help: "Add connection", tint: Theme.accent) { model.addProfile() }
                }
                .padding(.top, 6)

                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(model.profiles) { profile in
                            ProfileCard(profile: profile, isSelected: profile.id == model.selectedProfileID)
                        }
                    }
                }
                .scrollIndicators(.never)

                Button {
                    model.startDemo()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles")
                        VStack(alignment: .leading, spacing: 0) {
                            Text("Explore the demo").font(.system(size: 13, weight: .semibold))
                            Text("A made-up home, no broker needed")
                                .font(.system(size: 11))
                                .foregroundStyle(Theme.textDim)
                        }
                        Spacer()
                        Image(systemName: "arrow.right").font(.system(size: 11, weight: .bold))
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity)
                    .background(
                        LinearGradient(colors: [Theme.activity.opacity(0.22), Theme.activity.opacity(0.05)], startPoint: .leading, endPoint: .trailing),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.activity.opacity(0.35)))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .frame(width: 300)

            Group {
                if let index = model.selectedProfileIndex {
                    editor(for: $model.profiles[index])
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "dot.radiowaves.left.and.right")
                            .font(.system(size: 34, weight: .light))
                            .foregroundStyle(Theme.accent)
                        Text("Add a connection to get started.")
                            .foregroundStyle(Theme.textDim)
                        Button("New Connection") { model.addProfile() }
                            .buttonStyle(.borderedProminent)
                            .tint(Theme.accentStrong)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: 620, maxHeight: .infinity, alignment: .topLeading)
            .card(radius: 18)
        }
        .padding(.horizontal, 36)
        .padding(.top, 56)
        .padding(.bottom, 36)
        .frame(maxWidth: 1040, maxHeight: 640)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: model.selectedProfileID) { page = .connection }
    }

    private func editor(for profile: Binding<ConnectionProfile>) -> some View {
        let value = profile.wrappedValue
        let isConnectingThis = model.activeProfile?.id == value.id && model.state.connecting
        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(value.name.isEmpty ? "New connection" : value.name)
                    .font(Theme.display(24))
                    .lineLimit(1)
                Text(value.address)
                    .font(Theme.mono(12))
                    .foregroundStyle(Theme.textDim)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            TabStrip(tabs: Page.allCases.map { ($0, $0.title) }, selection: $page)

            Group {
                switch page {
                case .connection: BasicSettings(profile: profile)
                case .subscriptions: SubscriptionSettings(profile: profile)
                case .certificates: CertificateSettings(profile: profile)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            if model.activeProfile?.id == value.id, let error = model.state.error {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(Theme.bad)
                    .font(.callout)
                    .lineLimit(3)
            }

            HStack(spacing: 10) {
                Button("Delete", role: .destructive) { model.deleteSelectedProfile() }
                Spacer()
                Button("Save") { model.saveProfiles() }
                    .disabled(!model.hasUnsavedProfiles)
                if isConnectingThis {
                    ProgressView().controlSize(.small)
                    Button("Abort") { model.disconnect() }
                } else {
                    Button {
                        model.connect(value)
                    } label: {
                        Label("Connect", systemImage: "bolt.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .padding(.horizontal, 10)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accentStrong)
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
                    .disabled(value.host.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .padding(22)
    }
}

/// The app's mark: a topic tree on a light tile.
struct LogoMark: View {
    var body: some View {
        Canvas { context, size in
            let unit = size.width / 512
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * unit, y: y * unit) }
            let tile = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 112 * unit, style: .continuous)
            context.fill(tile, with: .linearGradient(Gradient(colors: [.white, Color(red: 0.93, green: 0.95, blue: 0.97)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            let blue = Color(red: 0, green: 0.435, blue: 1)
            var lines = Path()
            lines.move(to: p(150, 150)); lines.addLine(to: p(150, 340))
            lines.addQuadCurve(to: p(174, 364), control: p(150, 364)); lines.addLine(to: p(330, 364))
            lines.move(to: p(150, 256)); lines.addLine(to: p(330, 256))
            lines.move(to: p(150, 148)); lines.addLine(to: p(330, 148))
            context.stroke(lines, with: .color(blue), style: StrokeStyle(lineWidth: 14 * unit, lineCap: .round, lineJoin: .round))
            func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: (x - r) * unit, y: (y - r) * unit, width: 2 * r * unit, height: 2 * r * unit))
            }
            context.fill(circle(150, 148, 44), with: .color(blue))
            for y in [148.0, 364.0] {
                context.fill(circle(356, y, 28), with: .color(.white))
                context.stroke(circle(356, y, 28), with: .color(blue), lineWidth: 14 * unit)
            }
            context.fill(circle(356, 256, 52), with: .color(Color(red: 1, green: 0.71, blue: 0.28).opacity(0.3)))
            context.fill(circle(356, 256, 30), with: .color(Color(red: 1, green: 0.71, blue: 0.28)))
        }
        .shadow(color: Theme.accentStrong.opacity(0.35), radius: 14, y: 5)
    }
}

private struct ProfileCard: View {
    @EnvironmentObject private var model: AppModel
    let profile: ConnectionProfile
    let isSelected: Bool
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: profile.encryption ? "lock.fill" : "server.rack")
                .font(.system(size: 13))
                .foregroundStyle(isSelected ? Color.white : Theme.accent)
                .frame(width: 32, height: 32)
                .background(isSelected ? AnyShapeStyle(Theme.accentStrong) : AnyShapeStyle(Theme.accent.opacity(0.14)), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(profile.name.isEmpty ? "(unnamed)" : profile.name)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                Text(profile.address)
                    .font(Theme.mono(10.5))
                    .foregroundStyle(Theme.textDim)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 0)
            if hovering || isSelected {
                Button {
                    model.selectedProfileID = profile.id
                    model.connect(profile)
                } label: {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 26, height: 26)
                        .background(Theme.accentStrong, in: Circle())
                }
                .buttonStyle(.plain)
                .help("Connect")
                .disabled(profile.host.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(9)
        .background(isSelected ? Theme.surfaceRaised : Theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(isSelected ? Theme.accent.opacity(0.7) : Theme.stroke))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture { model.selectedProfileID = profile.id }
        .onTapGesture(count: 2) {
            model.selectedProfileID = profile.id
            model.connect(profile)
        }
    }
}

private struct BasicSettings: View {
    @Binding var profile: ConnectionProfile

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 14) {
            GridRow {
                LabeledField("Name") { TextField("", text: $profile.name) }
                    .gridCellColumns(3)
            }
            GridRow {
                LabeledField("Protocol") {
                    Picker("", selection: $profile.transport) {
                        ForEach(TransportProtocol.allCases) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    .frame(width: 110)
                }
                LabeledField("Host") { TextField("", text: $profile.host) }
                LabeledField("Port") {
                    TextField("", value: $profile.port, format: .number.grouping(.never))
                        .frame(width: 80)
                }
            }
            if profile.transport == .ws {
                GridRow {
                    LabeledField("Basepath") { TextField("", text: $profile.basePath) }
                        .gridCellColumns(3)
                }
            }
            GridRow {
                LabeledField("Username") { TextField("", text: $profile.username) }
                    .gridCellColumns(2)
                LabeledField("Password") { SecureField("", text: $profile.password) }
            }
            GridRow {
                HStack(spacing: 18) {
                    Toggle("Encryption (TLS)", isOn: $profile.encryption)
                    Toggle("Validate certificate", isOn: $profile.validateCertificate)
                        .disabled(!profile.encryption)
                }
                .gridCellColumns(3)
            }
        }
        .textFieldStyle(.roundedBorder)
    }
}

private struct SubscriptionSettings: View {
    @Binding var profile: ConnectionProfile
    @State private var newTopic = ""
    @State private var newQoS = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .bottom) {
                LabeledField("Topic") {
                    TextField("example/topic/#", text: $newTopic).onSubmit(add)
                }
                LabeledField("QoS") {
                    Picker("", selection: $newQoS) {
                        ForEach(0..<3) { Text("\($0)").tag($0) }
                    }
                    .labelsHidden()
                    .frame(width: 70)
                }
                Button("Add", action: add)
                    .disabled(newTopic.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .textFieldStyle(.roundedBorder)

            ScrollView {
                VStack(spacing: 2) {
                    ForEach(profile.subscriptions) { subscription in
                        HStack {
                            Text(subscription.topic).font(Theme.mono(12))
                            Spacer()
                            Badge(text: "QoS \(subscription.qos)")
                            IconButton(systemName: "trash", help: "Remove subscription") {
                                profile.subscriptions.removeAll { $0 == subscription }
                            }
                        }
                        .padding(.leading, 10)
                        .padding(.trailing, 4)
                        .padding(.vertical, 3)
                    }
                }
                .padding(.vertical, 4)
            }
            .frame(maxHeight: 150)
            .well()

            LabeledField("MQTT Client ID") {
                TextField("", text: $profile.clientId).textFieldStyle(.roundedBorder).font(Theme.mono(12))
            }
        }
    }

    private func add() {
        let topic = newTopic.trimmingCharacters(in: .whitespaces)
        guard !topic.isEmpty, !profile.subscriptions.contains(where: { $0.topic == topic }) else { return }
        profile.subscriptions.append(Subscription(topic: topic, qos: newQoS))
        newTopic = ""
    }
}

private struct CertificateSettings: View {
    @Binding var profile: ConnectionProfile

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("PEM or DER files. They are only used when encryption is enabled.")
                .font(.callout)
                .foregroundStyle(Theme.textDim)
            CertificateRow(title: "Server certificate (CA)", file: $profile.certificateAuthority)
            CertificateRow(title: "Client certificate", file: $profile.clientCertificate)
            CertificateRow(title: "Client key", file: $profile.clientKey)
        }
    }
}

private struct CertificateRow: View {
    let title: String
    @Binding var file: CertificateFile?

    var body: some View {
        HStack {
            Button(title, action: choose).frame(width: 200, alignment: .leading)
            if let file {
                Image(systemName: "lock.fill").foregroundStyle(Theme.accent)
                Text(file.name).font(Theme.mono(12)).lineLimit(1).truncationMode(.middle)
                IconButton(systemName: "xmark.circle.fill", help: "Remove") { self.file = nil }
            } else {
                Text("No file selected").foregroundStyle(Theme.textDim)
            }
            Spacer()
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try Data(contentsOf: url)
            guard data.count <= 1_000_000 else { throw CocoaError(.fileReadTooLarge) }
            file = CertificateFile(name: url.lastPathComponent, data: data)
        } catch {
            NSAlert(error: error).runModal()
        }
    }
}

struct LabeledField<Content: View>: View {
    let label: String
    @ViewBuilder var content: () -> Content

    init(_ label: String, @ViewBuilder content: @escaping () -> Content) {
        self.label = label
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.textDim)
            content()
        }
    }
}
