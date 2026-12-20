import AppKit
import MixHubCore
import SwiftUI
import Testing
@testable import MixHubApp

private struct SampleWorkspace: StateRepository {
    func load() throws -> HubState? { SeedData.makeStarterState() }
    func save(_ state: HubState) throws {}
}

@Test("Opening Agent fits the split view even during minimum-size measurement")
@MainActor
func agentFitsDashboard() {
    _ = NSApplication.shared
    let store = HubStore(repository: SampleWorkspace())
    store.selectedSection = .agent
    let host = NSHostingController(rootView: AgentView().environment(store))
    // A 1020 × 660 window must accommodate the widest sidebar, toolbar and status bar.
    let available = CGSize(width: 750, height: 560)
    for proposal in [CGSize.zero, available] {
        let size = host.sizeThatFits(in: proposal)
        #expect(size.height > 0 && size.height <= available.height)
        #expect(size.width > 0 && size.width <= available.width)
    }
}
