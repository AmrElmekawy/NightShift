import Foundation
import MixHubCore
import Observation

@Observable @MainActor final class ReportStore {
    var history = ReportQuery()
    var attention = ReportQuery()
    var showingAttention = false
    var focusedEvent: UUID?
    private(set) var standalone: [ActivityEvent] = []
    private(set) var warning: String?
    private(set) var revision = UUID()
    private var generation = UUID()
    private let repository: (any AgentActivityRepository)?
    private var unreadable = false

    init(repository: (any AgentActivityRepository)?) {
        self.repository = repository
        attention.attention = true
        attention.period = .all
        attention.oldest = true
    }

    func load(_ id: UUID) {
        generation = id
        do {
            standalone = try repository?.load(generation: id) ?? []
            warning = nil
            unreadable = false
        } catch {
            unreadable = true
            warning = "Agent history is unreadable. Restore agent-activity.json and retry. Results may be incomplete."
        }
        revision = UUID()
    }

    func record(_ event: ActivityEvent, generation id: UUID) {
        guard id == generation, !standalone.contains(where: { $0.attemptID == event.attemptID }) else { return }
        standalone.append(event)
        revision = UUID()
        retry()
    }

    func retry() {
        if unreadable {
            let pending = standalone
            load(generation)
            var ids = Set(standalone.map(\.id))
            standalone += pending.filter { ids.insert($0.id).inserted }
            if unreadable { return }
        }
        do {
            try repository?.save(standalone, generation: generation)
            warning = nil
        } catch { warning = "Agent history could not be saved. Check disk space and retry." }
        revision = UUID()
    }

    func replaced(by id: UUID) {
        generation = id
        standalone = []
        focusedEvent = nil
        history = ReportQuery()
        attention = ReportQuery()
        attention.attention = true
        attention.period = .all
        showingAttention = false
        unreadable = false
        retry()
    }
}
