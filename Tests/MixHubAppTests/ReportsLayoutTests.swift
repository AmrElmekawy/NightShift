import AppKit
import MixHubCore
import SwiftUI
import Testing

@testable import MixHubApp

private struct IsolatedWorkspace: StateRepository {
    let sample: HubState
    var fail = false
    func load() throws -> HubState? { sample }
    func save(_ state: HubState) throws { if fail { throw CocoaError(.fileWriteNoPermission) } }
}

@MainActor @Suite(.serialized) struct ReportsLayoutTests {
    private let item = WorkItem(title: "Verify map tests")
    private var sample: HubState {
        HubState(providers: [], projects: [], workItems: [item])
    }

    @Test func navigationAndLayout() async throws {
        _ = NSApplication.shared
        let store = HubStore(repository: IsolatedWorkspace(sample: sample))
        #expect(store.perform(.request(item.id, "What radius should be used?", "")))
        store.addWorkItem(title: "Checkout rounding")
        #expect(store.perform(.complete(store.state.workItems[0].id, "")))
        store.reports.record(
            AgentFailure.exhausted.event(id: UUID(), provider: .codex, requestedModel: nil),
            generation: store.state.history.generation)
        store.showReports()
        #expect(store.selectedSection == .reports)
        let host = NSHostingController(rootView: ReportsView().environment(store).background(Color.white))
        let window = NSWindow(contentViewController: host)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        for size in [CGSize.zero, CGSize(width: 750, height: 560), CGSize(width: 915, height: 650)] {
            let measured = host.sizeThatFits(in: size)
            #expect(measured.width > 0 && measured.width <= max(size.width, 750))
            #expect(measured.height > 0 && measured.height <= max(size.height, 560))
        }
        window.setContentSize(NSSize(width: 750, height: 560))
        host.view.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(100))
        host.view.frame = CGRect(x: 0, y: 0, width: 750, height: 560)
        host.view.layoutSubtreeIfNeeded()
        host.view.displayIfNeeded()
        func button(in view: NSView) -> NSButton? {
            if let button = view as? NSButton, button.accessibilityLabel() == "Yesterday" { return button }
            for child in view.subviews { if let match = button(in: child) { return match } }
            return nil
        }
        let yesterday = try #require(button(in: host.view))
        #expect(!yesterday.isHiddenOrHasHiddenAncestor && !yesterday.visibleRect.isEmpty)
        #expect(yesterday.isAccessibilityEnabled())
        let shortcut = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [.command],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                characters: "y", charactersIgnoringModifiers: "y", isARepeat: false, keyCode: 16))
        #expect(yesterday.performKeyEquivalent(with: shortcut))
        try await Task.sleep(for: .milliseconds(100))
        #expect(store.reports.history.period == .yesterday)
        store.selectedSection = .tasksAndIdeas
        store.showReports(attention: true)
        #expect(store.reports.showingAttention)
        store.reports.showingAttention = false
        #expect(store.reports.history.period == .yesterday)
        let main = NSHostingController(rootView: MainContentView().environment(store))
        for size in [CGSize(width: 1020, height: 660), CGSize(width: 1160, height: 740)] {
            let measured = main.sizeThatFits(in: size)
            #expect(measured.width <= size.width && measured.height <= size.height)
        }
    }

    @Test func rollbackAndQuestions() throws {
        let original = sample
        let broken = HubStore(repository: IsolatedWorkspace(sample: original, fail: true))
        #expect(!broken.perform(.complete(item.id, "result")))
        #expect(broken.state == original && broken.saveError != nil)
        broken.updateWorkItemStatus(item.id, status: .done)
        #expect(broken.state.workItems.first?.status == .backlog && broken.state.history.events.isEmpty)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let repo = JSONStateRepository(fileURL: dir.appendingPathComponent("state.json"))
        try repo.save(sample)
        let store = HubStore(repository: repo)
        let revision = store.state.history.revision
        #expect(store.perform(.request(item.id, "What radius?", "")))
        let q = try #require(store.state.history.open.first)
        store.reports.history.period = .yesterday
        store.showReports(attention: true)
        #expect(!store.perform(.respond(q.id, answer: "2km", queue: true), revision: revision))
        #expect(store.state.history.open.count == 1)
        store.clearHistory()
        #expect(store.state.history.open.count == 1)
        #expect(store.perform(.respond(q.id, answer: "2km", queue: true)))
        let reopened = HubStore(repository: repo)
        #expect(reopened.state.history.questions.first?.answer == "2km")
        #expect(reopened.state.history.open.isEmpty && reopened.queuedItems.count == 1)
        #expect(!store.chat.busy)
        reopened.clearHistory()
        #expect(reopened.state.history.questions.isEmpty)
        let bad = Data("bad".utf8)
        try bad.write(to: repo.fileURL)
        let corrupt = HubStore(repository: repo)
        #expect(corrupt.loadError != nil)
        corrupt.resetToStarterData()
        #expect(try Data(contentsOf: repo.fileURL) == bad)
    }

    @Test func isolatedCallbacks() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let repo = JSONStateRepository(fileURL: dir.appendingPathComponent("state.json"))
        try repo.save(sample)
        let store = HubStore(repository: repo)
        let generation = store.state.history.generation
        let callback = AgentFailure.exhausted.event(id: UUID(), provider: .claude, requestedModel: nil)
        let old = try Data(contentsOf: repo.fileURL)
        for _ in 0...1 { store.reports.record(callback, generation: generation) }
        #expect(store.reports.standalone.count == 1)
        #expect(try Data(contentsOf: repo.fileURL) == old)
        store.clearHistory()
        #expect(store.state.history.events.first?.id == callback.id)
        store.resetToStarterData()
        store.reports.record(callback, generation: generation)
        #expect(store.state.history.events.isEmpty && store.reports.standalone.isEmpty)
        let side = dir.appendingPathComponent("agent-activity.json")
        let bad = Data("broken".utf8)
        try bad.write(to: side)
        let reopened = HubStore(repository: repo)
        reopened.reports.record(callback, generation: reopened.state.history.generation)
        #expect(reopened.reports.warning != nil && reopened.reports.standalone.count == 1)
        #expect(try Data(contentsOf: side) == bad)
        try FileManager.default.removeItem(at: side)
        reopened.reports.retry()
        #expect(reopened.reports.warning == nil && reopened.reports.standalone.count == 1)
    }
}

#if !DEBUG
    extension ReportsLayoutTests {
        @Test func releaseFilterToDisplay() async throws {
            _ = NSApplication.shared
            var workspace = sample
            let task = TaskSnapshot(item, in: workspace)
            let now = Date()
            for i in 0..<10000 {
                workspace.history.events.append(
                    ActivityEvent(
                        .completed, actor: .manual,
                        at: now.addingTimeInterval(-Double(i)), task: task))
            }
            let store = HubStore(repository: IsolatedWorkspace(sample: workspace))
            let host = NSHostingController(rootView: ReportsView().environment(store))
            let window = NSWindow(contentViewController: host)
            window.isReleasedWhenClosed = false
            defer { window.close() }
            window.setContentSize(NSSize(width: 750, height: 560))
            host.view.layoutSubtreeIfNeeded()

            func exportButton(_ view: NSView) -> NSButton? {
                if let button = view as? NSButton, button.title == "Export" { return button }
                for child in view.subviews { if let b = exportButton(child) { return b } }
                return nil
            }
            // Export stays disabled until this filter's projection has been published to SwiftUI.
            func waitUntilEnabled(_ enabled: Bool) async throws {
                for _ in 0..<500 {
                    try await Task.sleep(for: .milliseconds(2))
                    host.view.layoutSubtreeIfNeeded()
                    if exportButton(host.view)?.isEnabled == enabled { return }
                }
                throw AgentError("No matching Export control state.")
            }
            try await waitUntilEnabled(true)
            var elapsed: [Double] = []
            for i in 0..<30 {
                let start = ContinuousClock.now
                store.reports.history.text = i.isMultiple(of: 2) ? "map" : "verify"
                try await waitUntilEnabled(false)
                try await waitUntilEnabled(true)
                host.view.displayIfNeeded()
                let time = start.duration(to: .now).components
                elapsed.append(Double(time.seconds) * 1000 + Double(time.attoseconds) / 1e15)
            }
            print("Reports filter to display P95 \(elapsed.sorted()[28]) ms")
            #expect(elapsed.sorted()[28] <= 200)
        }
    }
#endif
