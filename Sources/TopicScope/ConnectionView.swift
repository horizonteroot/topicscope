import AppKit
import SwiftUI
import TopicScopeCore

struct ConnectionView: View {
    @EnvironmentObject private var model: AppModel
    @State private var page = Page.basic

    enum Page { case basic, advanced, certificates }

    var body: some View {
        HStack(spacing: 0) {
            ProfileList()
                .frame(width: 230)
            Divider()
            Group {
                if let index = model.selectedProfileIndex {
                    let binding = $model.profiles[index]
                    switch page {
                    case .basic: BasicSettings(profile: binding, page: $page)
                    case .advanced: AdvancedSettings(profile: binding, page: $page)
                    case .certificates: CertificateSettings(profile: binding, page: $page)
                    }
                } else {
                    Text("Add a connection to get started.")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(width: 820, height: 440)
        .onChange(of: model.selectedProfileID) { page = .basic }
    }
}

private struct ProfileList: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Connections").font(.headline)
                Spacer()
                IconButton(systemName: "plus.circle.fill", help: "Add connection", tint: Theme.accent) { model.addProfile() }
            }
            .padding(12)
            Divider()
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(model.profiles) { profile in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(profile.name.isEmpty ? "(unnamed)" : profile.name).lineLimit(1)
                            Text(profile.address)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(profile.id == model.selectedProfileID ? Theme.accent.opacity(0.25) : Color.clear)
                        .contentShape(Rectangle())
                        .onTapGesture { model.selectedProfileID = profile.id }
                    }
                }
            }
        }
        .background(Color(nsColor: .controlBackgroundColor))
    }
}

private struct BasicSettings: View {
    @EnvironmentObject private var model: AppModel
    @Binding var profile: ConnectionProfile
    @Binding var page: ConnectionView.Page

    private var isConnectingThis: Bool { model.activeProfile?.id == profile.id && model.state.connecting }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("MQTT Connection").font(.title2.weight(.semibold))
            Text(profile.address).font(Theme.mono(12)).foregroundStyle(.secondary)

            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 14) {
                GridRow {
                    LabeledField("Name") { TextField("", text: $profile.name) }
                    Toggle("Validate certificate", isOn: $profile.validateCertificate)
                    Toggle("Encryption (tls)", isOn: $profile.encryption)
                }
                GridRow {
                    LabeledField("Protocol") {
                        Picker("", selection: $profile.transport) {
                            ForEach(TransportProtocol.allCases) { Text($0.title).tag($0) }
                        }
                        .labelsHidden()
                    }
                    LabeledField("Host") { TextField("", text: $profile.host) }
                    LabeledField("Port") {
                        TextField("", value: $profile.port, format: .number.grouping(.never))
                    }
                }
                if profile.transport == .ws {
                    GridRow {
                        LabeledField("Basepath") { TextField("", text: $profile.basePath) }
                    }
                }
                GridRow {
                    LabeledField("Username") { TextField("", text: $profile.username) }
                    LabeledField("Password") { SecureField("", text: $profile.password) }
                }
            }
            .textFieldStyle(.roundedBorder)

            if model.activeProfile?.id == profile.id, let error = model.state.error {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                    .font(.callout)
                    .lineLimit(3)
            }

            Spacer()

            HStack {
                Button("Delete", role: .destructive) { model.deleteSelectedProfile() }
                Button("Advanced") { page = .advanced }
                Spacer()
                Button("Save") { model.saveProfiles() }
                    .disabled(!model.hasUnsavedProfiles)
                if isConnectingThis {
                    ProgressView().controlSize(.small)
                    Button("Abort") { model.disconnect() }
                } else {
                    Button("Connect") { model.connect(profile) }
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.accent)
                        .keyboardShortcut(.defaultAction)
                        .disabled(profile.host.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

private struct AdvancedSettings: View {
    @Binding var profile: ConnectionProfile
    @Binding var page: ConnectionView.Page
    @State private var newTopic = ""
    @State private var newQoS = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Advanced").font(.title2.weight(.semibold))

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
                VStack(spacing: 0) {
                    ForEach(profile.subscriptions) { subscription in
                        HStack {
                            Text(subscription.topic).font(Theme.mono(12))
                            Spacer()
                            Text("QoS \(subscription.qos)").font(.caption).foregroundStyle(.secondary)
                            IconButton(systemName: "trash", help: "Remove subscription") {
                                profile.subscriptions.removeAll { $0 == subscription }
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        Divider()
                    }
                }
            }
            .frame(maxHeight: 150)
            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))

            LabeledField("MQTT Client ID") {
                TextField("", text: $profile.clientId).textFieldStyle(.roundedBorder).font(Theme.mono(12))
            }

            Spacer()
            HStack {
                Button("Certificates") { page = .certificates }
                Spacer()
                Button("Back") { page = .basic }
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
    @Binding var page: ConnectionView.Page

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Certificates").font(.title2.weight(.semibold))
            Text("PEM or DER files. They are only used when encryption is enabled.")
                .font(.callout)
                .foregroundStyle(.secondary)

            CertificateRow(title: "Server certificate (CA)", file: $profile.certificateAuthority)
            CertificateRow(title: "Client certificate", file: $profile.clientCertificate)
            CertificateRow(title: "Client key", file: $profile.clientKey)

            Spacer()
            HStack {
                Spacer()
                Button("Back") { page = .advanced }
            }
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
                Text("No file selected").foregroundStyle(.secondary)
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
            Text(label).font(.caption).foregroundStyle(.secondary)
            content()
        }
    }
}
