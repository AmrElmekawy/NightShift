import Foundation

public enum ReportCommand: Sendable {
    case complete(UUID, String)
    case reopen(UUID)
    case request(UUID, String, String)
    case respond(UUID, answer: String?, queue: Bool)
    case stop(UUID, AIProviderKind?, String?, String, Date?)
    case link(UUID, task: UUID)
    case resolve(UUID, queue: Bool, completed: Bool)
}

public enum ActivityRecorder {
    public static func validated(_ value: String, limit: Int, required: Bool = true) throws -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !required || !trimmed.isEmpty, trimmed.count <= limit else {
            throw AgentError("Enter \(required ? "1" : "0")–\(limit) characters.")
        }
        return trimmed
    }

    /// Mutate a private candidate. Only the caller that successfully saves it may publish it.
    public static func apply(
        _ command: ReportCommand, to state: inout HubState, standalone: [ActivityEvent] = [],
        now: Date = Date(), id: UUID = UUID()
    ) throws {
        if state.history.commandIDs?.contains(id) == true { return }
        let stale = AgentError("This item changed. Refresh Reports and try again.")
        func index(_ task: UUID) throws -> Int {
            guard let i = state.workItems.firstIndex(where: { $0.id == task }), state.workItems[i].status.actionable
            else { throw stale }
            return i
        }
        switch command {
        case .complete(let task, _):
            let i = try index(task)
            state.workItems[i].status = .done
            state.workItems[i].clearRoute()
        case .reopen(let task):
            guard let i = state.workItems.firstIndex(where: { $0.id == task && $0.status == .done }) else {
                throw stale
            }
            state.workItems[i].status = .backlog
        case .request(let task, let question, let context):
            let i = try index(task)
            let request = try InformationRequest(
                id: id, taskID: task, question: validated(question, limit: 500),
                context: validated(context, limit: 1000, required: false), openedAt: now, openedBy: .manual)
            state.history.questions.append(request)
            state.workItems[i].status = .waitingForInput
            state.workItems[i].blockerID = id
            state.workItems[i].clearRoute()
        case .respond(let request, let answer, let queue):
            guard let q = state.history.questions.firstIndex(where: { $0.id == request && $0.resolvedAt == nil }),
                let i = state.workItems.firstIndex(where: {
                    $0.id == state.history.questions[q].taskID && $0.blockerID == request
                        && $0.status == .waitingForInput
                })
            else { throw stale }
            state.history.questions[q].answer = try answer.map { try validated($0, limit: 2000) }
            state.workItems[i].status = queue ? .queuedForNightShift : .backlog
            state.workItems[i].blockerID = nil
        case .stop(let task, let provider, let model, let progress, let retry):
            let i = try index(task)
            let prior = state.workItems[i]
            let note = try validated(progress, limit: 1000, required: false)
            state.workItems[i].status = .waitingForQuota
            state.workItems[i].blockerID = id
            state.workItems[i].clearRoute()
            var event = ActivityEvent(
                .usageStopped, actor: .manual, at: now,
                task: TaskSnapshot(state.workItems[i], in: state, before: prior), id: id, attempt: id)
            event.provider = provider
            event.model = model
            event.note = note
            event.retryAt = retry
            event.reason = "User confirmed exhaustion"
            state.history.append(event)
        case .link(let attempt, let task):
            guard let stop = openStop(attempt, state: state, standalone: standalone), stop.task == nil else {
                throw stale
            }
            let i = try index(task)
            let prior = state.workItems[i]
            state.workItems[i].status = .waitingForQuota
            state.workItems[i].blockerID = attempt
            state.workItems[i].clearRoute()
            state.history.append(
                ActivityEvent(
                    .usageLinked, actor: .manual, at: now,
                    task: TaskSnapshot(state.workItems[i], in: state, before: prior), id: id, attempt: attempt))
        case .resolve(let attempt, let queue, let completed):
            guard let stop = openStop(attempt, state: state, standalone: standalone) else { throw stale }
            if let task = stop.task {
                guard
                    let i = state.workItems.firstIndex(where: {
                        $0.id == task.id && $0.blockerID == attempt && $0.status == .waitingForQuota
                    })
                else { throw stale }
                state.workItems[i].status = completed ? .done : (queue ? .queuedForNightShift : .backlog)
                state.workItems[i].blockerID = nil
            } else {
                guard !queue && !completed else { throw stale }
                state.history.append(ActivityEvent(.usageResolved, actor: .manual, at: now, id: id, attempt: attempt))
            }
        }
        if state.history.commandIDs == nil { state.history.commandIDs = [] }
        state.history.commandIDs?.insert(id)
    }

    private static func openStop(_ id: UUID, state: HubState, standalone: [ActivityEvent]) -> ActivityEvent? {
        let events = (standalone + state.history.events).filter { $0.attemptID == id }
        guard events.contains(where: { $0.outcome == .usageStopped }),
            !events.contains(where: { $0.outcome == .usageResolved || $0.outcome == .completed })
        else { return nil }
        return events.last
    }

    /// Derive facts from the two committed endpoints, never the intermediate mutations of an Agent draft.
    public static func record(
        from old: HubState, to state: inout HubState, actor: ActivityActor = .manual,
        now: Date = Date(), result: String? = nil, provider: AIProviderKind? = nil
    ) throws {
        guard old.history.generation == state.history.generation else { throw AgentError("Workspace was replaced.") }
        let prior = Dictionary(uniqueKeysWithValues: old.workItems.map { ($0.id, $0) })
        let current = Set(state.workItems.map(\.id))
        let removed = old.workItems.filter { !current.contains($0.id) }
        guard current.count == state.workItems.count else { throw AgentError("Duplicate task identity.") }
        for item in state.workItems + removed {
            guard item.status.blocked == (item.blockerID != nil) else { throw AgentError("Invalid blocker state.") }
            let before = prior[item.id]
            let deleted = !current.contains(item.id)
            guard deleted || before != item else { continue }
            if !deleted, let before, before.status.blocked, before.status == item.status,
                before.blockerID != item.blockerID
            {
                throw AgentError("Cannot replace an unresolved blocker.")
            }
            let task = TaskSnapshot(item, in: deleted ? old : state, before: before)
            func event(_ kind: Outcome, question: UUID? = nil, attempt: UUID? = nil) -> ActivityEvent {
                var e = ActivityEvent(kind, actor: actor, at: now, task: task, attempt: attempt, question: question)
                e.provider = provider
                if deleted { e.reason = "Task removed" }
                return e
            }
            if before?.holds != item.holds || deleted {
                if before?.holds != nil {
                    state.history.append(ActivityEvent(.planningReleased, actor: .planner, at: now, task: task))
                }
                if !deleted, item.holds != nil {
                    var held = ActivityEvent(.planningHeld, actor: .planner, at: now, task: task)
                    held.reason = item.routingReason
                    state.history.append(held)
                }
            }
            guard deleted || before?.status != item.status else { continue }
            if before?.status == .waitingForInput {
                guard
                    let q = state.history.questions.firstIndex(where: {
                        $0.id == before?.blockerID && $0.resolvedAt == nil
                    }),
                    deleted || (actor == .manual && [.backlog, .queuedForNightShift].contains(item.status))
                else { throw AgentError("Resolve the open question first.") }
                state.history.questions[q].resolvedAt = now
                state.history.questions[q].resolvedBy = actor
                state.history.questions[q].destination = deleted ? nil : item.status
                let request = state.history.questions[q]
                state.history.append(
                    event(request.answer == nil ? .inputWithdrawn : .inputAnswered, question: request.id))
            }
            if before?.status == .waitingForQuota {
                guard deleted || actor == .manual else { throw AgentError("Resolve the usage stop first.") }
                if deleted || item.status != .done {
                    state.history.append(event(.usageResolved, attempt: before?.blockerID))
                }
            }
            if deleted { continue }
            switch item.status {
            case .done:
                var done = event(.completed, attempt: before?.blockerID)
                done.note = try result.map { try validated($0, limit: 1000, required: false) }
                state.history.append(done)
            case .waitingForInput:
                guard
                    let q = state.history.questions.first(where: {
                        $0.id == item.blockerID && $0.taskID == item.id && $0.resolvedAt == nil
                    })
                else { throw AgentError("Missing question.") }
                state.history.append(event(.inputRequested, question: q.id))
            case .waitingForQuota:
                guard state.history.events.contains(where: { $0.attemptID == item.blockerID && $0.task?.id == item.id })
                else { throw AgentError("Missing usage stop.") }
            default:
                if before?.status == .done { state.history.append(event(.reopened)) }
            }
        }
        state.history.revision = UUID()
    }
}
