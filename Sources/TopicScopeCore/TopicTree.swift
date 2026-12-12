import Foundation

/// A node of the topic hierarchy. Every level of a topic (`a/b/c`) is a node.
public final class TopicNode {
    public static let historyLimit = 100

    public let name: String
    public let path: String
    public private(set) weak var parent: TopicNode?
    /// Children in the order in which they were first seen.
    public private(set) var children: [TopicNode] = []
    private var childIndex: [String: TopicNode] = [:]

    /// Last message published on exactly this topic.
    public fileprivate(set) var message: Message?
    /// Recent messages, oldest first.
    public fileprivate(set) var history: [Message] = []
    /// Messages received on exactly this topic.
    public fileprivate(set) var messageCount = 0
    /// Messages received on this topic and everything below it.
    public fileprivate(set) var subtreeMessageCount = 0
    /// Topics below this node that have received at least one message.
    public fileprivate(set) var subtreeTopicCount = 0
    /// Last time this node or anything below it received a message.
    public fileprivate(set) var lastActivity: Date = .distantPast

    /// Explicit expansion state chosen by the user; `nil` follows the auto-expand setting.
    public var expansionOverride: Bool?
    /// Presentation override for the payload of this topic.
    public var format: PayloadFormat = .auto

    init(name: String, parent: TopicNode?) {
        self.name = name
        self.parent = parent
        if let parent, parent.parent != nil {
            self.path = parent.path + "/" + name
        } else {
            self.path = parent == nil ? "" : name
        }
    }

    public var isRoot: Bool { parent == nil }
    public var hasChildren: Bool { !children.isEmpty }

    public func child(named name: String) -> TopicNode? { childIndex[name] }

    fileprivate func makeChild(named name: String) -> TopicNode {
        if let existing = childIndex[name] { return existing }
        let node = TopicNode(name: name, parent: self)
        childIndex[name] = node
        children.append(node)
        return node
    }

    fileprivate func removeChild(_ node: TopicNode) {
        childIndex[node.name] = nil
        children.removeAll { $0 === node }
    }

    /// Path components from the root down to this node (excluding the root).
    public var lineage: [TopicNode] {
        var nodes: [TopicNode] = []
        var cursor: TopicNode? = self
        while let node = cursor, !node.isRoot {
            nodes.append(node)
            cursor = node.parent
        }
        return nodes.reversed()
    }

    /// Every node in this subtree (including this one) that holds a message.
    public func topicsWithMessages(limit: Int = .max) -> [TopicNode] {
        var found: [TopicNode] = []
        var stack: [TopicNode] = [self]
        while let node = stack.popLast(), found.count < limit {
            if node.message != nil { found.append(node) }
            stack.append(contentsOf: node.children.reversed())
        }
        return found
    }
}

/// The topic hierarchy built from the messages of one connection.
public final class TopicTree {
    public let root: TopicNode
    public private(set) var messageCounter = 0

    public init(name: String) {
        root = TopicNode(name: name, parent: nil)
    }

    /// Stores a message and returns the node of its topic.
    @discardableResult
    public func apply(topic: String, payload: Data, qos: Int = 0, retain: Bool = false, received: Date = Date()) -> TopicNode {
        messageCounter += 1
        var node = root
        for component in topic.split(separator: "/", omittingEmptySubsequences: false) {
            node = node.makeChild(named: String(component))
        }

        let isNewTopic = node.message == nil
        let message = Message(payload: payload, qos: qos, retain: retain, received: received, number: messageCounter)
        node.message = message
        node.messageCount += 1
        node.history.append(message)
        if node.history.count > TopicNode.historyLimit {
            node.history.removeFirst(node.history.count - TopicNode.historyLimit)
        }

        node.subtreeMessageCount += 1
        node.lastActivity = received
        var ancestor = node.parent
        while let current = ancestor {
            current.subtreeMessageCount += 1
            if isNewTopic { current.subtreeTopicCount += 1 }
            current.lastActivity = received
            ancestor = current.parent
        }
        return node
    }

    public func find(path: String) -> TopicNode? {
        var node = root
        for component in path.split(separator: "/", omittingEmptySubsequences: false) {
            guard let next = node.child(named: String(component)) else { return nil }
            node = next
        }
        return node
    }

    /// Removes a node and its subtree, pruning ancestors that become empty.
    public func remove(_ node: TopicNode) {
        guard let parent = node.parent else { return }
        let topics = node.subtreeTopicCount + (node.message == nil ? 0 : 1)
        let messages = node.subtreeMessageCount
        parent.removeChild(node)

        var ancestor: TopicNode? = parent
        while let current = ancestor {
            current.subtreeTopicCount -= topics
            current.subtreeMessageCount -= messages
            ancestor = current.parent
        }

        if !parent.isRoot, parent.children.isEmpty, parent.message == nil {
            remove(parent)
        }
    }
}

public enum TopicOrder: String, CaseIterable, Identifiable, Codable {
    case none, alphabetical, messages, topics

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .none: return "Default"
        case .alphabetical: return "A–Z"
        case .messages: return "Messages"
        case .topics: return "Topics"
        }
    }
}

/// One visible line of the tree.
public struct TreeRow: Identifiable {
    public let node: TopicNode
    public let depth: Int
    public let isExpanded: Bool

    public var id: ObjectIdentifier { ObjectIdentifier(node) }
}

/// Turns the hierarchy into the flat list of rows that is on screen.
public enum TreeFlattener {
    public static func isExpanded(_ node: TopicNode, autoExpandLimit: Int) -> Bool {
        if node.isRoot { return node.expansionOverride ?? true }
        if let override = node.expansionOverride { return override }
        return node.hasChildren && node.subtreeTopicCount <= autoExpandLimit
    }

    public static func sorted(_ children: [TopicNode], by order: TopicOrder) -> [TopicNode] {
        switch order {
        case .none:
            return children
        case .alphabetical:
            return children.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case .messages:
            return children.sorted { $0.subtreeMessageCount > $1.subtreeMessageCount }
        case .topics:
            return children.sorted { $0.subtreeTopicCount > $1.subtreeTopicCount }
        }
    }

    public static func rows(root: TopicNode, order: TopicOrder, autoExpandLimit: Int, filter: String = "") -> [TreeRow] {
        var rows: [TreeRow] = []
        let query = filter.trimmingCharacters(in: .whitespaces).lowercased()
        if query.isEmpty {
            appendRows(of: root, depth: 0, order: order, limit: autoExpandLimit, into: &rows)
        } else {
            rows.append(TreeRow(node: root, depth: 0, isExpanded: true))
            for child in sorted(root.children, by: order) {
                appendFiltered(child, depth: 1, order: order, query: query, into: &rows)
            }
        }
        return rows
    }

    private static func appendRows(of node: TopicNode, depth: Int, order: TopicOrder, limit: Int, into rows: inout [TreeRow]) {
        let expanded = isExpanded(node, autoExpandLimit: limit)
        rows.append(TreeRow(node: node, depth: depth, isExpanded: expanded))
        guard expanded else { return }
        for child in sorted(node.children, by: order) {
            appendRows(of: child, depth: depth + 1, order: order, limit: limit, into: &rows)
        }
    }

    /// Appends the node if it or any descendant matches. Returns whether anything was appended.
    @discardableResult
    private static func appendFiltered(_ node: TopicNode, depth: Int, order: TopicOrder, query: String, into rows: inout [TreeRow]) -> Bool {
        let ownMatch = matches(node, query: query)
        let position = rows.count
        rows.append(TreeRow(node: node, depth: depth, isExpanded: true))
        var childMatched = false
        for child in sorted(node.children, by: order) {
            if appendFiltered(child, depth: depth + 1, order: order, query: query, into: &rows) {
                childMatched = true
            }
        }
        if !ownMatch && !childMatched {
            rows.removeSubrange(position...)
            return false
        }
        if !childMatched {
            rows[position] = TreeRow(node: node, depth: depth, isExpanded: false)
        }
        return true
    }

    public static func matches(_ node: TopicNode, query: String) -> Bool {
        if node.path.lowercased().contains(query) { return true }
        if let text = node.message?.text, text.lowercased().contains(query) { return true }
        return false
    }
}
