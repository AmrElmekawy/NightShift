import Foundation
import Testing

@testable import MixHubCore

@Suite struct ReportPersistenceTests {
    let engine = HubWorkspaceEngine()
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    var repo: JSONStateRepository { JSONStateRepository(fileURL: dir.appendingPathComponent("state.json")) }

    @Test(arguments: [1, 2]) func migrate(_ version: Int) throws {
        defer { try? FileManager.default.removeItem(at: dir) }
        let state = HubState(
            schemaVersion: version, providers: [], projects: [], workItems: [WorkItem(title: "Old", status: .done)])
        try repo.save(state)
        var json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: repo.fileURL)) as? Arguments)
        json.removeValue(forKey: "history")
        try JSONSerialization.data(withJSONObject: json).write(to: repo.fileURL)
        let first = try #require(try repo.load())
        let second = try #require(try repo.load())
        #expect(first.history.generation == second.history.generation)
        #expect(second.schemaVersion == 3 && second.history.undated.count == 1 && second.history.events.isEmpty)
        let corrupt = Data("{".utf8)
        try corrupt.write(to: repo.fileURL)
        #expect(throws: (any Error).self) { try repo.load() }
        #expect(try Data(contentsOf: repo.fileURL) == corrupt)
    }

    @Test func completionLifecycle() throws {
        let item = WorkItem(
            title: "First", status: .queuedForNightShift, assignedProviderID: UUID(), assignedModelName: "Model")
        var s = HubState(providers: [], projects: [], workItems: [item])
        let commandID = UUID()
        let initial = s
        try ActivityRecorder.apply(.complete(item.id, ""), to: &s, id: commandID)
        try ActivityRecorder.record(from: initial, to: &s)
        let once = s
        try ActivityRecorder.apply(.complete(item.id, ""), to: &s, id: commandID)
        #expect(s == once)
        #expect(s.workItems[0].assignedModelName == nil)
        #expect(throws: AgentError.self) { try s.execute(.complete(item.id, "")) }
        engine.toggleNightShiftQueue(in: &s, itemID: item.id)
        #expect(s.workItems[0].status == .done)
        try s.execute(.reopen(item.id))
        s.workItems[0].title = "Renamed"
        try s.execute(.complete(item.id, ""))
        let before = s
        engine.deleteWorkItem(in: &s, itemID: item.id)
        try ActivityRecorder.record(from: before, to: &s)
        let r = try ReportService.query(ReportQuery(), history: s.history)
        #expect(r.completed == 1)
        #expect(r.rows.map(\.event.title) == ["Renamed", "First", "First"])
        #expect(r.rows.map(\.event.outcome) == [.completed, .reopened, .completed])
    }

    @Test func proposalApproval() throws {
        defer { try? FileManager.default.removeItem(at: dir) }
        let task = WorkItem(title: "A")
        let base = HubState(providers: [], projects: [], workItems: [task])
        var draft = AgentSession(state: base)
        func set(_ status: String) throws {
            try draft.call("item", ["action": "update", "itemID": task.id.uuidString, "status": status])
        }
        try set("done")
        try set("backlog")
        let pending = AgentProposal(base: base, session: draft)
        #expect(try repo.load() == nil)
        #expect(try pending.commit(current: base, repository: repo).history.events.isEmpty)
        try set("done")
        try draft.call("item", ["action": "create", "title": "B", "status": "done"])
        let done = AgentProposal(base: base, session: draft)
        #expect(throws: AgentError.self) { try done.commit(current: draft.state, repository: repo) }
        let next = try done.commit(current: base, repository: repo)
        #expect(next.history.events.map(\.actor) == [.agent, .agent])
        #expect(try repo.load()?.history.events.count == 2)
    }

    @Test func blockedAndPrivate() throws {
        defer { try? FileManager.default.removeItem(at: dir) }
        let item = WorkItem(title: "A")
        let id = item.id
        let base = HubState(providers: [], projects: [], workItems: [item])
        var draft = AgentSession(state: base)
        let request = ["itemID": id.uuidString, "question": "PRIVATE_QUESTION"]
        try draft.call("request_input", request)
        #expect(throws: AgentError.self) { try draft.call("request_input", request) }
        #expect(base.history.open.isEmpty)
        var s = try AgentProposal(base: base, session: draft).commit(current: base, repository: repo)
        let q = try #require(s.history.open.first)
        engine.toggleNightShiftQueue(in: &s, itemID: id)
        engine.updateWorkItemStatus(in: &s, itemID: id, status: .done)
        #expect(s.workItems[0].status == .waitingForInput)
        var bypass = AgentSession(state: s)
        #expect(throws: AgentError.self) {
            try bypass.call("item", ["action": "update", "itemID": id.uuidString, "status": "queuedForNightShift"])
        }
        #expect(throws: AgentError.self) { try s.execute(.respond(q.id, answer: " ", queue: false)) }
        #expect(throws: AgentError.self) { try s.execute(.stop(id, nil, nil, "", nil)) }
        var deleted = s
        deleted.workItems = []
        try ActivityRecorder.record(from: s, to: &deleted)
        #expect(deleted.history.open.isEmpty && deleted.history.events.last?.outcome == .inputWithdrawn)
        try s.execute(.respond(q.id, answer: " PRIVATE_ANSWER ", queue: true))
        #expect(s.history.questions[0].answer == "PRIVATE_ANSWER")
        #expect(s.workItems[0].status == .queuedForNightShift && s.workItems[0].holds != nil)
        #expect(throws: AgentError.self) { try s.execute(.respond(q.id, answer: "x", queue: false)) }
        try s.execute(.request(id, "Second", ""))
        #expect(throws: AgentError.self) { try s.execute(.respond(q.id, answer: "x", queue: false)) }
        let second = try #require(s.history.open.first)
        try s.execute(.respond(second.id, answer: nil, queue: false))
        #expect(s.history.open.isEmpty && s.workItems[0].status == .backlog)
        let serialized = String(decoding: try JSONEncoder().encode(AgentSession(state: s)), as: UTF8.self)
        #expect(!serialized.contains("PRIVATE_"))
    }

    @Test func usageAndHolds() throws {
        var s = SeedData.makeStarterState()
        let item = WorkItem(title: "X", status: .queuedForNightShift)
        s.workItems = [item]
        for i in s.providers.indices { s.providers[i].isEnabled = false }
        for _ in 0..<2 {
            let prior = s
            engine.distributeNightShift(in: &s)
            try ActivityRecorder.record(from: prior, to: &s)
        }
        #expect(s.history.events.map(\.outcome) == [.planningHeld])
        #expect(s.workItems[0].holds?[.codex] == .disabled)
        try s.execute(.stop(item.id, .codex, nil, "Last progress", nil))
        let attempt = try #require(s.workItems[0].blockerID)
        #expect(throws: AgentError.self) { try s.execute(.resolve(UUID(), queue: false, completed: true)) }
        try s.execute(.resolve(attempt, queue: false, completed: true))
        let report = try ReportService.query(ReportQuery(), history: s.history)
        #expect(report.stops == 1 && report.completed == 1)
        #expect(report.rows.allSatisfy { $0.resolution == "resolved" })
        try s.execute(.reopen(item.id))
        let stop = AgentFailure.exhausted.event(id: UUID(), provider: .claude, requestedModel: nil)
        try s.execute(.link(stop.id, task: item.id), standalone: [stop])
        try s.execute(.resolve(stop.id, queue: true, completed: false), standalone: [stop])
        #expect(s.workItems[0].status == .queuedForNightShift)
        let linked = try ReportService.query(ReportQuery(), history: s.history, standalone: [stop, stop])
        #expect(linked.stops == 2 && linked.rows.first(where: { $0.id == stop.id })?.event.task?.id == item.id)
    }
}

extension ReportPersistenceTests {
    @Test func plannerExclusionsAndProjectRemoval() throws {
        let fixture = ReportFixture()
        var p = try #require(SeedData.makeStarterState().providers.first { $0.kind == .codex })
        p.quota = QuotaSnapshot(remainingPercent: 15, resetAt: nil)
        p.safetyReservePercent = 15
        p.isEnabled = true
        let task = WorkItem(projectID: fixture.store.id, title: "Map", tier: .mid, status: .queuedForNightShift)
        var state = HubState(providers: [p], projects: [fixture.store], workItems: [task])
        func distribute() throws -> PlanningHold? {
            let base = state
            engine.distributeNightShift(in: &state, now: fixture.now)
            try ActivityRecorder.record(from: base, to: &state, now: fixture.now)
            return state.workItems[0].holds?[.codex]
        }
        #expect(try distribute() == .reserve)
        #expect(try distribute() == .reserve)
        #expect(state.history.events.count == 1)
        state.providers[0].quota.remainingPercent = 16
        #expect(try distribute() == .capacity)
        state.providers[0].quota.remainingPercent = 100
        state.providers[0].quota.cooldownUntil = fixture.now.addingTimeInterval(100)
        #expect(try distribute() == .cooldown)
        state.providers[0].quota.cooldownUntil = nil
        state.nightShift.maxSessionBudgetPercent = 5
        #expect(try distribute() == .budget)
        state.nightShift.maxSessionBudgetPercent = 100
        #expect(try distribute() == nil)
        #expect(!state.history.events.contains { $0.outcome == .usageStopped })
        try state.execute(.request(task.id, "Question", ""))
        let request = try #require(state.history.open.first)
        engine.deleteProject(in: &state, projectID: fixture.store.id)
        try state.execute(.respond(request.id, answer: "OK", queue: false))
        #expect(state.history.events.first { $0.questionID == request.id }?.task?.project == "Store")
        #expect(state.history.open.isEmpty)
    }
}
