import Foundation

@testable import MixHubCore

struct ReportFixture {
    let store = Project(name: "Store")
    let delivery = Project(name: "Delivery")
    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Africa/Cairo")!
        return calendar
    }
    func date(_ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }
    var now: Date { date(20, 18) }
    var state: HubState {
        var state = HubState(providers: [], projects: [store, delivery], workItems: [])
        state.history.coverageStartedAt = date(9)
        func task(_ title: String, _ project: Project, _ status: WorkItemStatus) -> TaskSnapshot {
            let item = WorkItem(projectID: project.id, title: title, status: status)
            state.workItems.append(item)
            return TaskSnapshot(item, in: state)
        }
        func question(_ title: String, _ project: Project, _ date: Date) {
            let t = task(title, project, .waitingForInput)
            let q = InformationRequest(
                id: UUID(), taskID: t.id, question: "PRIVATE_QUESTION", context: "LOCAL_CONTEXT", openedAt: date,
                openedBy: .manual)
            state.workItems[state.workItems.count - 1].blockerID = q.id
            state.history.questions.append(q)
            state.history.append(ActivityEvent(.inputRequested, actor: .manual, at: date, task: t, question: q.id))
        }
        question("Invoice template", store, date(10, 11))
        let checkout = task("Checkout rounding", store, .done)
        state.history.append(ActivityEvent(.completed, actor: .manual, at: date(19, 9, 15), task: checkout))
        question("Pickup radius", delivery, date(19, 12, 30))
        let search = task("Search tests", store, .queuedForNightShift)
        state.history.append(ActivityEvent(.planningHeld, actor: .planner, at: date(19, 21), task: search))
        let maps = task("Map tests", delivery, .done)
        var stop = AgentFailure.exhausted.event(
            id: UUID(), provider: .codex, requestedModel: nil, now: date(19, 23, 40))
        stop.task = maps
        state.history.append(stop)
        state.history.append(
            ActivityEvent(.completed, actor: .manual, at: date(20, 0, 15), task: maps, attempt: stop.attemptID))
        state.history.append(
            AgentFailure.exhausted.event(id: UUID(), provider: .claude, requestedModel: nil, now: date(20, 8, 5)))
        let catalog = task("Catalog refresh", store, .backlog)
        state.history.append(ActivityEvent(.failed, actor: .cli, at: date(20, 8, 40), task: catalog, attempt: UUID()))
        let release = task("Release checklist", store, .done)
        state.history.append(ActivityEvent(.completed, actor: .agent, at: date(20, 10, 10), task: release))
        return state
    }
    func run(_ period: ReportPeriod, _ filters: [ReportFilter: Set<String>] = [:]) throws -> ReportSnapshot {
        var q = ReportQuery()
        q.period = period
        q.filters = filters
        return try ReportService.query(q, history: state.history, now: now, calendar: calendar)
    }
}

extension HubState {
    mutating func execute(_ command: ReportCommand, standalone: [ActivityEvent] = []) throws {
        let before = self
        try ActivityRecorder.apply(command, to: &self, standalone: standalone)
        HubWorkspaceEngine().distributeNightShift(in: &self)
        try ActivityRecorder.record(from: before, to: &self)
    }
}
