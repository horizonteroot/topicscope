import AppKit
import Combine
import SwiftUI
import TopicScopeCore

struct ChartPin: Identifiable, Equatable {
    let id = UUID()
    let topic: String
    /// Dot path into a JSON payload, or `nil` when the payload itself is the number.
    let jsonPath: String?

    var title: String { jsonPath.map { "\(topic) → \($0)" } ?? topic }
}

struct PublishRecord: Identifiable, Equatable {
    let id = UUID()
    let topic: String
    let payload: String
    let qos: Int
    let retain: Bool
    let sent: Date
}

struct AutoExpandOption: Identifiable, Hashable {
    let limit: Int
    let name: String
    var id: Int { limit }

    static let all = [
        AutoExpandOption(limit: 0, name: "Collapsed"),
        AutoExpandOption(limit: 2, name: "Few"),
        AutoExpandOption(limit: 5, name: "Some"),
        AutoExpandOption(limit: 15, name: "Most"),
        AutoExpandOption(limit: 1_000_000, name: "All"),
    ]
}

@MainActor
final class AppModel: ObservableObject {
    // MARK: Connections

    @Published var profiles: [ConnectionProfile] { didSet { if profiles != oldValue { hasUnsavedProfiles = true } } }
    @Published var selectedProfileID: UUID?
    @Published var hasUnsavedProfiles = false
    @Published var showConnectionSheet = true
    @Published private(set) var state = SessionState()
    @Published private(set) var activeProfile: ConnectionProfile?

    // MARK: Tree

    @Published private(set) var rows: [TreeRow] = []
    /// Bumped whenever the tree content changes, so views showing node data refresh.
    @Published private(set) var revision = 0
    @Published var selected: TopicNode? { didSet { selectionChanged(from: oldValue) } }
    @Published var search = "" { didSet { if search != oldValue { rebuildRows() } } }
    @Published var paused = false { didSet { if !paused { applyPending() } } }
    @Published private(set) var pendingCount = 0

    // MARK: Sidebar

    @Published var compareWith: Message?
    @Published var showDiff = false
    @Published var charts: [ChartPin] = []
    @Published var publishTopic = ""
    @Published var publishPayload = ""
    @Published var publishQoS = 0
    @Published var publishRetain = false
    @Published private(set) var publishHistory: [PublishRecord] = []
    /// Whether the publish topic still follows the selection.
    private var publishTopicFollowsSelection = true

    // MARK: Settings

    @Published var showSettings = false
    @AppStorage("autoExpandLimit") var autoExpandLimit = 0 { didSet { rebuildRows() } }
    @AppStorage("topicOrder") var topicOrder = TopicOrder.none { didSet { rebuildRows() } }
    @AppStorage("highlightActivity") var highlightActivity = true { willSet { objectWillChange.send() } }
    @AppStorage("darkMode") var darkMode = true { willSet { objectWillChange.send() } }
    @AppStorage("fontScale") var fontScale = 1.0 { willSet { objectWillChange.send() } }

    private let store: ProfileStore
    private var session: MQTTSession?
    private(set) var tree: TopicTree?
    private var pending: [IncomingMessage] = []
    private var timer: Timer?
    private var lastMessageAt = Date.distantPast
    private var needsFinalRefresh = false
    private var rowsAreStale = false
    private var nextRefreshAllowed = Date.distantPast
    private static let pendingLimit = 200_000

    /// `TOPICSCOPE_PROFILES` points the app at another profile file (used for development).
    nonisolated private static func defaultStore() -> ProfileStore {
        if let path = ProcessInfo.processInfo.environment["TOPICSCOPE_PROFILES"], !path.isEmpty {
            return ProfileStore(fileURL: URL(fileURLWithPath: path))
        }
        return ProfileStore()
    }

    init(store: ProfileStore = AppModel.defaultStore()) {
        self.store = store
        let loaded = store.load()
        profiles = loaded
        selectedProfileID = loaded.first?.id
        hasUnsavedProfiles = false
    }

    // MARK: - Profiles

    var selectedProfileIndex: Int? {
        profiles.firstIndex { $0.id == selectedProfileID }
    }

    func addProfile() {
        let profile = ConnectionProfile()
        profiles.append(profile)
        selectedProfileID = profile.id
    }

    func deleteSelectedProfile() {
        guard let index = selectedProfileIndex else { return }
        profiles.remove(at: index)
        selectedProfileID = profiles.indices.contains(index) ? profiles[index].id : profiles.last?.id
        saveProfiles()
    }

    func saveProfiles() {
        do {
            try store.save(profiles)
            hasUnsavedProfiles = false
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    // MARK: - Connection

    func connect(_ profile: ConnectionProfile) {
        disconnect(showSheet: false)
        if hasUnsavedProfiles { saveProfiles() }

        let session = MQTTSession(profile: profile)
        session.onStateChange = { [weak self, weak session] newState in
            Task { @MainActor in
                guard let self, let session, self.session === session else { return }
                self.state = newState
                if newState.connected { self.showConnectionSheet = false }
            }
        }
        self.session = session
        activeProfile = profile
        tree = TopicTree(name: profile.host)
        state = SessionState(connecting: true)
        rebuildRows()
        session.start()

        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func disconnect(showSheet: Bool = true) {
        timer?.invalidate()
        timer = nil
        session?.onStateChange = nil
        session?.stop()
        session = nil
        tree = nil
        activeProfile = nil
        pending.removeAll()
        pendingCount = 0
        selected = nil
        rows = []
        charts = []
        search = ""
        paused = false
        state = SessionState()
        revision += 1
        if showSheet { showConnectionSheet = true }
    }

    // MARK: - Message intake

    private func tick() {
        guard let session, let tree else { return }
        let incoming = session.drain()
        if paused {
            if !incoming.isEmpty {
                pending.append(contentsOf: incoming)
                if pending.count > Self.pendingLimit { pending.removeFirst(pending.count - Self.pendingLimit) }
                pendingCount = pending.count
            }
            return
        }
        if !incoming.isEmpty {
            apply(incoming, to: tree)
        } else if rowsAreStale, Date() >= nextRefreshAllowed {
            rebuildRows()
        } else if needsFinalRefresh, Date().timeIntervalSince(lastMessageAt) > 0.7 {
            // One last redraw so activity highlights fade out.
            needsFinalRefresh = false
            revision += 1
        }
    }

    private func apply(_ messages: [IncomingMessage], to tree: TopicTree) {
        for message in messages {
            tree.apply(topic: message.topic, payload: message.payload, qos: message.qos, retain: message.retain, received: message.received)
        }
        if let path = pendingSelection, let node = tree.find(path: path) {
            pendingSelection = nil
            var ancestor = node.parent
            while let current = ancestor, !current.isRoot {
                current.expansionOverride = true
                ancestor = current.parent
            }
            selected = node
        }
        lastMessageAt = Date()
        needsFinalRefresh = true
        // With a very large tree a refresh takes a while: refresh less often instead of falling behind.
        if Date() >= nextRefreshAllowed {
            rebuildRows()
        } else {
            rowsAreStale = true
        }
    }

    private func applyPending() {
        guard let tree, !pending.isEmpty else { return }
        let messages = pending
        pending.removeAll()
        pendingCount = 0
        apply(messages, to: tree)
    }

    func rebuildRows() {
        guard let tree else {
            rows = []
            return
        }
        let started = Date()
        rows = TreeFlattener.rows(root: tree.root, order: topicOrder, autoExpandLimit: autoExpandLimit, filter: search)
        revision += 1
        rowsAreStale = false
        nextRefreshAllowed = Date().addingTimeInterval(min(2, 4 * Date().timeIntervalSince(started)))
    }

    // MARK: - Tree interaction

    func toggle(_ row: TreeRow) {
        guard row.node.hasChildren else { return }
        row.node.expansionOverride = !row.isExpanded
        rebuildRows()
    }

    func setExpanded(_ node: TopicNode, _ expanded: Bool) {
        node.expansionOverride = expanded
        rebuildRows()
    }

    func moveSelection(by offset: Int) {
        guard !rows.isEmpty else { return }
        let current = rows.firstIndex { $0.node === selected } ?? (offset > 0 ? -1 : rows.count)
        let next = min(max(current + offset, 0), rows.count - 1)
        selected = rows[next].node
    }

    func collapseOrSelectParent() {
        guard let selected, let row = rows.first(where: { $0.node === selected }) else { return }
        if row.isExpanded, selected.hasChildren {
            setExpanded(selected, false)
        } else if let parent = selected.parent {
            self.selected = parent
        }
    }

    func expandSelection() {
        guard let selected, selected.hasChildren else { return }
        setExpanded(selected, true)
    }

    private func selectionChanged(from old: TopicNode?) {
        guard selected !== old else { return }
        compareWith = nil
        if let selected, !selected.isRoot, publishTopicFollowsSelection || publishTopic.isEmpty {
            publishTopic = selected.path
            publishTopicFollowsSelection = true
        }
    }

    func userEditedPublishTopic() {
        publishTopicFollowsSelection = publishTopic == selected?.path
    }

    func setFormat(_ format: PayloadFormat, for node: TopicNode) {
        node.format = format
        revision += 1
    }

    // MARK: - Publishing

    var canPublish: Bool { state.connected && !publishTopic.isEmpty }

    func publish() {
        guard canPublish, let session else { return }
        session.publish(topic: publishTopic, payload: Data(publishPayload.utf8), qos: publishQoS, retain: publishRetain)
        let record = PublishRecord(topic: publishTopic, payload: publishPayload, qos: publishQoS, retain: publishRetain, sent: Date())
        publishHistory.removeAll { $0.topic == record.topic && $0.payload == record.payload }
        publishHistory.insert(record, at: 0)
        if publishHistory.count > 30 { publishHistory.removeLast(publishHistory.count - 30) }
    }

    func restore(_ record: PublishRecord) {
        publishTopic = record.topic
        publishPayload = record.payload
        publishQoS = record.qos
        publishRetain = record.retain
        publishTopicFollowsSelection = false
    }

    /// Clears the retained message of a topic on the broker and removes it from the tree.
    func delete(_ node: TopicNode, recursive: Bool) {
        guard let session, let tree, !node.isRoot else { return }
        let targets = recursive ? node.topicsWithMessages(limit: Self.recursiveDeleteLimit) : [node]
        for target in targets where target.message != nil {
            session.publish(topic: target.path, payload: Data(), qos: 0, retain: true)
        }
        if selected.map({ current in targets.contains { $0 === current } || recursive && current.path.hasPrefix(node.path + "/") }) == true || selected === node {
            selected = nil
        }
        if recursive, targets.count < Self.recursiveDeleteLimit {
            tree.remove(node)
        } else {
            for target in targets where !target.hasChildren { tree.remove(target) }
        }
        rebuildRows()
    }

    static let recursiveDeleteLimit = 500

    /// Selects a topic (and reveals it) as soon as it shows up in the tree.
    func selectWhenAvailable(_ path: String) {
        pendingSelection = path
    }

    private var pendingSelection: String?

    // MARK: - Charts

    func isCharted(topic: String, jsonPath: String?) -> Bool {
        charts.contains { $0.topic == topic && $0.jsonPath == jsonPath }
    }

    func toggleChart(topic: String, jsonPath: String?) {
        if let index = charts.firstIndex(where: { $0.topic == topic && $0.jsonPath == jsonPath }) {
            charts.remove(at: index)
        } else {
            charts.append(ChartPin(topic: topic, jsonPath: jsonPath))
        }
    }

    func node(at path: String) -> TopicNode? { tree?.find(path: path) }

    // MARK: - Zoom

    func zoom(_ delta: Double?) {
        if let delta {
            fontScale = min(2.0, max(0.5, fontScale + delta))
        } else {
            fontScale = 1.0
        }
    }
}
