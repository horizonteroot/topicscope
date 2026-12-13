import AppKit
import SwiftUI
import TopicScopeCore

@main
struct TopicScopeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var model = AppModel()

    /// Development aid: `--light` and `--dark` pick the appearance for one run without saving it.
    private static let forcedScheme: ColorScheme? = {
        let arguments = CommandLine.arguments
        if arguments.contains("--light") { return .light }
        if arguments.contains("--dark") { return .dark }
        return nil
    }()

    var body: some Scene {
        Window("TopicScope", id: "main") {
            ContentView()
                .environmentObject(model)
                .preferredColorScheme(Self.forcedScheme ?? (model.darkMode ? .dark : .light))
                .frame(minWidth: 940, minHeight: 600)
                .onAppear { autoConnectIfRequested() }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1240, height: 780)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(after: .toolbar) {
                Button("Default Size") { model.zoom(nil) }.keyboardShortcut("0")
                Button("Increase Size") { model.zoom(0.1) }.keyboardShortcut("+")
                Button("Reduce Size") { model.zoom(-0.1) }.keyboardShortcut("-")
                Divider()
            }
            CommandMenu("Connection") {
                Button("Explore the Demo") { model.startDemo() }
                Divider()
                Button("Disconnect") { model.disconnect() }
                    .keyboardShortcut("d", modifiers: [.command, .shift])
                    .disabled(model.activeProfile == nil)
                Button(model.paused ? "Resume Updates" : "Pause Updates") { model.paused.toggle() }
                    .keyboardShortcut("p", modifiers: [.command, .shift])
                    .disabled(model.activeProfile == nil)
            }
        }
    }

    /// `--connect <profile name>` connects to a saved profile right after launch, and `--demo`
    /// opens the made-up broker instead.
    private func autoConnectIfRequested() {
        let arguments = CommandLine.arguments
        guard model.activeProfile == nil else { return }
        if arguments.contains("--demo") {
            model.startDemo()
        } else if let flag = arguments.firstIndex(of: "--connect"), arguments.indices.contains(flag + 1),
                  let profile = model.profiles.first(where: { $0.name == arguments[flag + 1] }) {
            model.selectedProfileID = profile.id
            model.connect(profile)
        } else {
            return
        }
        if let flag = arguments.firstIndex(of: "--select"), arguments.indices.contains(flag + 1) {
            model.selectWhenAvailable(arguments[flag + 1])
        }
        // Development aids used together with --snapshot.
        for (index, argument) in arguments.enumerated() where argument == "--chart" && arguments.indices.contains(index + 1) {
            let parts = arguments[index + 1].split(separator: ":", maxSplits: 1).map(String.init)
            model.toggleChart(topic: parts[0], jsonPath: parts.count > 1 ? parts[1] : nil)
        }
        model.showDiff = arguments.contains("--diff")
        model.showSettings = arguments.contains("--show-settings")
        if arguments.contains("--feed") { model.browserMode = .feed }
        if let flag = arguments.firstIndex(of: "--tab"), arguments.indices.contains(flag + 1),
           let tab = InspectorTab(rawValue: arguments[flag + 1]) {
            model.inspectorTab = tab
        }

        if let flag = arguments.firstIndex(of: "--search"), arguments.indices.contains(flag + 1) {
            model.search = arguments[flag + 1]
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
        scheduleSnapshotIfRequested()
    }

    /// Development aid: `--snapshot <directory> [--snapshot-delay <seconds>]` renders every window
    /// to a PNG file and quits. Used to review the interface without screen recording permission.
    private func scheduleSnapshotIfRequested() {
        let arguments = CommandLine.arguments
        guard let flag = arguments.firstIndex(of: "--snapshot"), arguments.indices.contains(flag + 1) else { return }
        let directory = URL(fileURLWithPath: arguments[flag + 1], isDirectory: true)
        var delay = 8.0
        if let delayFlag = arguments.firstIndex(of: "--snapshot-delay"), arguments.indices.contains(delayFlag + 1) {
            delay = Double(arguments[delayFlag + 1]) ?? delay
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            for (index, window) in NSApplication.shared.windows.enumerated() where window.isVisible {
                guard let view = window.contentView?.superview ?? window.contentView,
                      let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)
                else { continue }
                view.cacheDisplay(in: view.bounds, to: bitmap)
                let file = directory.appendingPathComponent("window-\(index).png")
                try? bitmap.representation(using: .png, properties: [:])?.write(to: file)
            }
            // A presented sheet would veto a regular termination.
            exit(0)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
