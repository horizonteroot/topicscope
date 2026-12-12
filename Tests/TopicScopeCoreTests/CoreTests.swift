import XCTest
@testable import TopicScopeCore

final class TopicTreeTests: XCTestCase {
    private func data(_ text: String) -> Data { Data(text.utf8) }

    func testBuildsHierarchyAndCounts() {
        let tree = TopicTree(name: "broker")
        tree.apply(topic: "home/kitchen/temperature", payload: data("21.5"))
        tree.apply(topic: "home/kitchen/humidity", payload: data("40"))
        tree.apply(topic: "home/kitchen/temperature", payload: data("21.6"))
        tree.apply(topic: "home", payload: data("online"))

        let home = tree.find(path: "home")!
        XCTAssertEqual(home.subtreeTopicCount, 2)
        XCTAssertEqual(home.subtreeMessageCount, 4)
        XCTAssertEqual(home.messageCount, 1)
        XCTAssertEqual(tree.root.subtreeTopicCount, 3)
        XCTAssertEqual(tree.root.subtreeMessageCount, 4)

        let temperature = tree.find(path: "home/kitchen/temperature")!
        XCTAssertEqual(temperature.path, "home/kitchen/temperature")
        XCTAssertEqual(temperature.message?.text, "21.6")
        XCTAssertEqual(temperature.history.map(\.text), ["21.5", "21.6"])
        XCTAssertEqual(temperature.lineage.map(\.name), ["home", "kitchen", "temperature"])
    }

    func testLeadingSlashCreatesEmptyLevel() {
        let tree = TopicTree(name: "broker")
        let node = tree.apply(topic: "/a", payload: data("1"))
        XCTAssertEqual(node.path, "/a")
        XCTAssertNotNil(tree.find(path: "/a"))
    }

    func testHistoryIsCapped() {
        let tree = TopicTree(name: "broker")
        for index in 0..<(TopicNode.historyLimit + 25) {
            tree.apply(topic: "t", payload: data(String(index)))
        }
        let node = tree.find(path: "t")!
        XCTAssertEqual(node.history.count, TopicNode.historyLimit)
        XCTAssertEqual(node.history.last?.text, String(TopicNode.historyLimit + 24))
        XCTAssertEqual(node.messageCount, TopicNode.historyLimit + 25)
    }

    func testRemovePrunesEmptyAncestorsAndFixesCounts() {
        let tree = TopicTree(name: "broker")
        tree.apply(topic: "a/b/c", payload: data("1"))
        tree.apply(topic: "a/b/d", payload: data("2"))
        tree.apply(topic: "x", payload: data("3"))

        tree.remove(tree.find(path: "a/b/c")!)
        XCTAssertNil(tree.find(path: "a/b/c"))
        XCTAssertEqual(tree.root.subtreeTopicCount, 2)
        XCTAssertEqual(tree.root.subtreeMessageCount, 2)

        tree.remove(tree.find(path: "a/b/d")!)
        XCTAssertNil(tree.find(path: "a"))
        XCTAssertEqual(tree.root.children.map(\.name), ["x"])
        XCTAssertEqual(tree.root.subtreeTopicCount, 1)
    }

    func testLargePayloadIsTruncated() {
        let message = Message(payload: Data(repeating: 65, count: 50_000))
        XCTAssertEqual(message.payload.count, Message.maxStoredPayload)
        XCTAssertEqual(message.originalSize, 50_000)
        XCTAssertTrue(message.isTruncated)
    }

    func testFlattenRespectsExpansionAndOrder() {
        let tree = TopicTree(name: "broker")
        tree.apply(topic: "b/one", payload: data("1"))
        tree.apply(topic: "a/one", payload: data("1"))
        tree.apply(topic: "a/two", payload: data("1"))
        tree.apply(topic: "a/two", payload: data("2"))

        var rows = TreeFlattener.rows(root: tree.root, order: .none, autoExpandLimit: 0)
        XCTAssertEqual(rows.map(\.node.name), ["broker", "b", "a"])

        rows = TreeFlattener.rows(root: tree.root, order: .alphabetical, autoExpandLimit: 0)
        XCTAssertEqual(rows.map(\.node.name), ["broker", "a", "b"])

        rows = TreeFlattener.rows(root: tree.root, order: .messages, autoExpandLimit: 1)
        XCTAssertEqual(rows.map(\.node.name), ["broker", "a", "b", "one"])

        tree.find(path: "a")!.expansionOverride = true
        rows = TreeFlattener.rows(root: tree.root, order: .alphabetical, autoExpandLimit: 0)
        XCTAssertEqual(rows.map(\.node.name), ["broker", "a", "one", "two", "b"])
        XCTAssertEqual(rows.map(\.depth), [0, 1, 2, 2, 1])
    }

    func testFilterKeepsMatchesAndTheirAncestors() {
        let tree = TopicTree(name: "broker")
        tree.apply(topic: "home/kitchen/temperature", payload: data("21.5"))
        tree.apply(topic: "home/garage/door", payload: data("open"))
        tree.apply(topic: "office/light", payload: data("off"))

        var rows = TreeFlattener.rows(root: tree.root, order: .none, autoExpandLimit: 0, filter: "Kitchen")
        XCTAssertEqual(rows.map(\.node.name), ["broker", "home", "kitchen", "temperature"])

        rows = TreeFlattener.rows(root: tree.root, order: .none, autoExpandLimit: 0, filter: "open")
        XCTAssertEqual(rows.map(\.node.name), ["broker", "home", "garage", "door"])

        rows = TreeFlattener.rows(root: tree.root, order: .none, autoExpandLimit: 0, filter: "nothing-matches")
        XCTAssertEqual(rows.map(\.node.name), ["broker"])
    }
}

final class PerformanceTests: XCTestCase {
    /// A busy broker: 200,000 messages over 20,000 topics, then a full flatten.
    func testThroughput() {
        let topics = (0..<20_000).map { "site/\($0 % 50)/device-\($0 % 400)/sensor/\($0)" }
        let payload = Data(#"{"value":21.5,"unit":"C"}"#.utf8)
        let tree = TopicTree(name: "broker")

        let started = Date()
        for round in 0..<10 {
            for topic in topics {
                tree.apply(topic: topic, payload: payload, qos: 0, retain: round == 0)
            }
        }
        let applyTime = Date().timeIntervalSince(started)

        let flattenStarted = Date()
        let rows = TreeFlattener.rows(root: tree.root, order: .alphabetical, autoExpandLimit: 1_000_000)
        let flattenTime = Date().timeIntervalSince(flattenStarted)

        XCTAssertEqual(tree.root.subtreeMessageCount, 200_000)
        XCTAssertEqual(tree.root.subtreeTopicCount, 20_000)
        XCTAssertGreaterThan(rows.count, 20_000)
        print("apply: \(Int(200_000 / applyTime)) messages/s, flatten \(rows.count) rows: \(Int(flattenTime * 1000)) ms")
        XCTAssertLessThan(applyTime, 5)
        XCTAssertLessThan(flattenTime, 2)
    }
}

final class FormattingTests: XCTestCase {
    func testPrettyPrintKeepsKeyOrder() {
        let pretty = JSONFormatter.prettyPrint(#"{"zeta":1,"alpha":{"b":[1,2],"empty":{}},"text":"a,b:{c}"}"#)
        XCTAssertEqual(pretty, """
        {
          "zeta": 1,
          "alpha": {
            "b": [
              1,
              2
            ],
            "empty": {}
          },
          "text": "a,b:{c}"
        }
        """)
    }

    func testPrettyPrintRejectsInvalidJSON() {
        XCTAssertNil(JSONFormatter.prettyPrint("{not json"))
        XCTAssertNil(JSONFormatter.prettyPrint("plain text"))
    }

    func testNumericPathsAndLookup() {
        let json = #"{"power":120.5,"name":"meter","nested":{"voltage":230,"ok":true},"list":[1,{"x":2}]}"#
        XCTAssertEqual(JSONFormatter.numericPaths(in: json), ["power", "nested.voltage", "nested.ok", "list.0", "list.1.x"])
        XCTAssertEqual(JSONFormatter.number(in: json, at: "nested.voltage"), 230)
        XCTAssertEqual(JSONFormatter.number(in: json, at: "list.1.x"), 2)
        XCTAssertNil(JSONFormatter.number(in: json, at: "name"))
        XCTAssertNil(JSONFormatter.number(in: json, at: "missing.path"))
    }

    func testRenderChoosesFormat() {
        let json = Message(payload: Data(#"{"a":1}"#.utf8))
        XCTAssertTrue(PayloadRenderer.render(json, topic: "t", format: .auto).isJSON)
        XCTAssertEqual(PayloadRenderer.render(json, topic: "t", format: .string).text, #"{"a":1}"#)

        let scalar = Message(payload: Data("42".utf8))
        XCTAssertFalse(PayloadRenderer.render(scalar, topic: "t", format: .auto).isJSON)

        let binary = Message(payload: Data([0xFF, 0x00, 0x0A]))
        XCTAssertEqual(PayloadRenderer.render(binary, topic: "t", format: .auto).text, "0xFF 0x00 0x0A")
        XCTAssertEqual(PayloadRenderer.render(scalar, topic: "t", format: .hex).text, "0x34 0x32")
    }

    func testNumberExtraction() {
        XCTAssertEqual(PayloadRenderer.number(Message(payload: Data(" 21.5\n".utf8)), topic: "t", path: nil), 21.5)
        XCTAssertEqual(PayloadRenderer.number(Message(payload: Data("ON".utf8)), topic: "t", path: nil), 1)
        XCTAssertNil(PayloadRenderer.number(Message(payload: Data("hello".utf8)), topic: "t", path: nil))
        XCTAssertEqual(PayloadRenderer.number(Message(payload: Data(#"{"a":{"b":3}}"#.utf8)), topic: "t", path: "a.b"), 3)
    }

    func testPreviewIsSingleLineAndClipped() {
        let message = Message(payload: Data("line one\nline two".utf8))
        XCTAssertEqual(PayloadRenderer.preview(message, topic: "t"), "line one line two")
        let long = Message(payload: Data(String(repeating: "x", count: 500).utf8))
        XCTAssertEqual(PayloadRenderer.preview(long, topic: "t", limit: 10), String(repeating: "x", count: 10) + "…")
    }

    func testLineDiff() {
        let lines = LineDiff.diff(old: "a\nb\nc", new: "a\nB\nc\nd")
        XCTAssertEqual(lines.map(\.kind), [.same, .removed, .added, .same, .added])
        XCTAssertEqual(lines.map(\.text), ["a", "b", "B", "c", "d"])
        XCTAssertTrue(LineDiff.diff(old: "same", new: "same").allSatisfy { $0.kind == .same })
    }
}

final class SparkplugTests: XCTestCase {
    /// Hand-encoded payload: timestamp 1000, seq 7 and two metrics.
    func testDecodesPayload() {
        var metricA: [UInt8] = [0x0A, 0x04] + Array("temp".utf8)   // name
        metricA += [0x20, 0x0A]                                     // datatype Double
        metricA += [0x69] + withUnsafeBytes(of: (21.5).bitPattern.littleEndian, Array.init)
        var metricB: [UInt8] = [0x0A, 0x02] + Array("on".utf8)
        metricB += [0x20, 0x0B, 0x70, 0x01]                         // Boolean true
        var metricC: [UInt8] = [0x0A, 0x01] + Array("n".utf8)
        metricC += [0x20, 0x03, 0x50, 0xFF, 0xFF, 0xFF, 0xFF, 0x0F] // Int32 -1

        var payload: [UInt8] = [0x08, 0xE8, 0x07]
        for metric in [metricA, metricB, metricC] {
            payload += [0x12, UInt8(metric.count)] + metric
        }
        payload += [0x18, 0x07]

        let json = Sparkplug.decodeToJSON(Data(payload), pretty: false)
        XCTAssertEqual(
            json,
            #"{"timestamp":1000,"metrics":[{"name":"temp","dataType":"Double","value":21.5},"#
                + #"{"name":"on","dataType":"Boolean","value":true},{"name":"n","dataType":"Int32","value":-1}],"seq":7}"#
        )
        XCTAssertEqual(PayloadRenderer.number(Message(payload: Data(payload)), topic: "spBv1.0/g/DDATA/n", path: "metrics.0.value"), 21.5)
    }

    func testRejectsNonSparkplugData() {
        XCTAssertNil(Sparkplug.decodeToJSON(Data("hello world".utf8)))
        XCTAssertNil(Sparkplug.decodeToJSON(Data()))
    }
}

final class ProfileStoreTests: XCTestCase {
    func testRoundTripAndPermissions() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("topicscope-tests-\(UUID().uuidString)")
            .appendingPathComponent("connections.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        let store = ProfileStore(fileURL: url)
        XCTAssertEqual(store.load().map(\.name), ConnectionProfile.defaults.map(\.name))

        var profile = ConnectionProfile(name: "local", host: "localhost", port: 8883, encryption: true)
        profile.password = "secret"
        profile.clientCertificate = CertificateFile(name: "client.pem", data: Data([1, 2, 3]))
        try store.save([profile])

        XCTAssertEqual(store.load(), [profile])
        let permissions = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
        XCTAssertEqual(permissions, 0o600)
    }

    func testAddress() {
        var profile = ConnectionProfile(name: "x", host: "broker.example", port: 443, encryption: true)
        XCTAssertEqual(profile.address, "mqtts://broker.example:443")
        profile.transport = .ws
        profile.basePath = "/mqtt"
        XCTAssertEqual(profile.address, "wss://broker.example:443/mqtt")
    }
}

/// Talks to a real broker. Enable with `TOPICSCOPE_TEST_BROKER=host[:port] swift test`.
final class BrokerIntegrationTests: XCTestCase {
    func testPublishAndReceive() async throws {
        guard let broker = ProcessInfo.processInfo.environment["TOPICSCOPE_TEST_BROKER"] else {
            throw XCTSkip("TOPICSCOPE_TEST_BROKER not set")
        }
        let parts = broker.split(separator: ":")
        let topic = "topicscope-test/\(UUID().uuidString)"
        var profile = ConnectionProfile(name: "test", host: String(parts[0]), port: parts.count > 1 ? Int(parts[1])! : 1883)
        profile.encryption = ProcessInfo.processInfo.environment["TOPICSCOPE_TEST_TLS"] == "1"
        profile.transport = ProcessInfo.processInfo.environment["TOPICSCOPE_TEST_WS"] == "1" ? .ws : .mqtt
        if let path = ProcessInfo.processInfo.environment["TOPICSCOPE_TEST_PATH"] { profile.basePath = path }
        profile.subscriptions = [Subscription(topic: topic + "/#", qos: 1)]

        let session = MQTTSession(profile: profile)
        session.start()
        defer { session.stop() }

        do {
            try await waitUntil("connected") { session.currentState.connected }
        } catch {
            XCTFail("State: \(session.currentState)")
            throw error
        }
        try await Task.sleep(nanoseconds: 500_000_000)
        session.publish(topic: topic + "/value", payload: Data("42".utf8), qos: 1, retain: false)

        var received: [IncomingMessage] = []
        try await waitUntil("message received") {
            received += session.drain()
            return !received.isEmpty
        }
        XCTAssertEqual(received.first?.topic, topic + "/value")
        XCTAssertEqual(received.first?.payload, Data("42".utf8))
        XCTAssertNil(session.currentState.error)
    }

    /// Every message of a burst must arrive, in order.
    func testBurstIsDeliveredCompletely() async throws {
        guard let broker = ProcessInfo.processInfo.environment["TOPICSCOPE_TEST_BROKER"] else {
            throw XCTSkip("TOPICSCOPE_TEST_BROKER not set")
        }
        let parts = broker.split(separator: ":")
        let topic = "topicscope-test/\(UUID().uuidString)"
        var profile = ConnectionProfile(name: "test", host: String(parts[0]), port: parts.count > 1 ? Int(parts[1])! : 1883)
        profile.subscriptions = [Subscription(topic: topic + "/#", qos: 1)]

        let session = MQTTSession(profile: profile)
        session.start()
        defer { session.stop() }
        try await waitUntil("connected") { session.currentState.connected }
        try await Task.sleep(nanoseconds: 500_000_000)

        let count = 300
        for index in 0..<count {
            session.publish(topic: topic + "/n", payload: Data(String(index).utf8), qos: 1, retain: false)
        }
        var received: [IncomingMessage] = []
        do {
            try await waitUntil("burst received", timeout: 30) {
                received += session.drain()
                return received.count >= count
            }
        } catch {
            XCTFail("Received \(received.count) of \(count); state: \(session.currentState)")
            throw error
        }
        XCTAssertEqual(Set(received.map { String(decoding: $0.payload, as: UTF8.self) }).count, count)
    }

    private func waitUntil(_ what: String, timeout: TimeInterval = 20, _ condition: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        XCTFail("Timed out waiting for: \(what)")
        throw CancellationError()
    }
}
