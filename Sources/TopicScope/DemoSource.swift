import Foundation
import TopicScopeCore

/// A made-up broker: publishes the traffic of an imaginary home so the app
/// can be tried, and pictured, without a network or a real installation.
final class DemoSource {
    private struct Feed {
        let topic: String
        let period: TimeInterval
        var next: Date
        let make: (_ time: TimeInterval) -> String
    }

    private var feeds: [Feed] = []
    private var queued: [IncomingMessage] = []
    private let started = Date()

    init() {
        func wave(_ time: TimeInterval, base: Double, swing: Double, period: Double, noise: Double = 0) -> Double {
            base + swing * sin(time / period * 2 * .pi) + Double.random(in: -noise...noise)
        }
        func fixed(_ value: Double, _ digits: Int) -> String {
            String(format: "%.\(digits)f", locale: Locale(identifier: "en_US_POSIX"), value)
        }
        func add(_ topic: String, every period: TimeInterval, _ make: @escaping (TimeInterval) -> String) {
            feeds.append(Feed(topic: topic, period: period, next: started, make: make))
        }

        add("home/status", every: 60) { _ in "online" }
        add("home/kitchen/temperature", every: 2) { fixed(wave($0, base: 21.4, swing: 1.1, period: 90, noise: 0.08), 2) }
        add("home/kitchen/humidity", every: 5) { fixed(wave($0, base: 48, swing: 4, period: 140, noise: 0.4), 1) }
        add("home/living/temperature", every: 3) { fixed(wave($0, base: 22.8, swing: 0.7, period: 120, noise: 0.05), 2) }
        add("home/living/motion", every: 7) { _ in Bool.random() ? "true" : "false" }
        add("home/living/light/state", every: 11) { _ in Bool.random() ? "ON" : "OFF" }
        add("home/living/light/brightness", every: 11) { fixed(wave($0, base: 60, swing: 35, period: 75), 0) }
        add("home/meter", every: 1) { time in
            let power = wave(time, base: 860, swing: 320, period: 45, noise: 18)
            let first = wave(time, base: 1.9, swing: 0.7, period: 45, noise: 0.05)
            let second = wave(time, base: 3.4, swing: 0.9, period: 60, noise: 0.05)
            return "{\"power\": \(fixed(power, 1)), \"voltage\": \(fixed(wave(time, base: 230, swing: 1.6, period: 30), 1)), "
                + "\"phases\": [\(fixed(first, 2)), \(fixed(second, 2))], \"state\": \"ok\"}"
        }
        add("solar/inverter/power", every: 1) { fixed(max(0, wave($0, base: 1900, swing: 1300, period: 70, noise: 40)), 0) }
        add("solar/inverter/energy_today", every: 10) { fixed(8.4 + $0 / 600, 2) }
        add("solar/battery/soc", every: 6) { fixed(wave($0, base: 72, swing: 9, period: 200), 0) }
        add("solar/grid/export", every: 2) { fixed(wave($0, base: 420, swing: 600, period: 55, noise: 25), 0) }
        for index in 1...6 {
            let offset = Double(index) * 7
            add("devices/plug-\(index)/state", every: 3 + Double(index % 4)) { time in
                let on = Int((time + offset) / 23) % 3 != 0
                let power = on ? wave(time + offset, base: 40 * Double(index), swing: 12, period: 30, noise: 2) : 0
                return "{\"relay\": \(on), \"power\": \(fixed(power, 1)), \"rssi\": \(-48 - index * 4)}"
            }
        }
        for index in 1...4 {
            add("devices/sensor-\(index)/battery", every: 15 + Double(index)) { fixed(max(5, 96 - Double(index) * 11 - $0 / 400), 0) }
            add("devices/sensor-\(index)/linkquality", every: 9 + Double(index)) { fixed(wave($0, base: 140 - Double(index) * 12, swing: 20, period: 50), 0) }
        }
        add("$SYS/broker/version", every: 300) { _ in "demo broker 1.0" }
        add("$SYS/broker/uptime", every: 5) { "\(Int($0) + 86_400) seconds" }
        add("$SYS/broker/clients/connected", every: 20) { _ in "\(Int.random(in: 11...13))" }
        add("$SYS/broker/messages/received", every: 5) { "\(184_000 + Int($0 * 9))" }
        add("$SYS/broker/load/messages/received/1min", every: 5) { fixed(wave($0, base: 520, swing: 40, period: 60), 1) }

        // A minute of history, so charts have something to show from the start.
        let past: TimeInterval = 60
        for index in feeds.indices {
            var time = -past
            while time < 0 {
                queued.append(
                    IncomingMessage(
                        topic: feeds[index].topic, payload: Data(feeds[index].make(time + 1000).utf8), retain: true,
                        received: started.addingTimeInterval(time)))
                time += feeds[index].period
            }
            feeds[index].next = started.addingTimeInterval(Double.random(in: 0...feeds[index].period))
        }
        queued.sort { $0.received < $1.received }
    }

    /// Everything "received" since the last call.
    func drain() -> [IncomingMessage] {
        let now = Date()
        let time = now.timeIntervalSince(started) + 1000
        for index in feeds.indices where feeds[index].next <= now {
            queued.append(IncomingMessage(topic: feeds[index].topic, payload: Data(feeds[index].make(time).utf8), received: now))
            feeds[index].next = now.addingTimeInterval(feeds[index].period)
        }
        defer { queued.removeAll() }
        return queued
    }

    /// The demo broker echoes what is published to it.
    func publish(topic: String, payload: Data, retain: Bool) {
        queued.append(IncomingMessage(topic: topic, payload: payload, retain: retain))
    }
}
