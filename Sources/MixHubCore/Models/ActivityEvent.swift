import Foundation

public enum Outcome: String, Codable, CaseIterable, Sendable {
    case completed, reopened, usageStopped, usageLinked, usageResolved, inputRequested, inputAnswered, inputWithdrawn
    case planningHeld, planningReleased, failed, cancelled, throttled
    public var label: String {
        switch self {
        case .completed: "Completed"
        case .reopened: "Reopened"
        case .usageStopped: "Usage stopped"
        case .usageLinked: "Stop linked"
        case .usageResolved: "Usage resolved"
        case .inputRequested: "Needs input"
        case .inputAnswered: "Answered"
        case .inputWithdrawn: "Withdrawn"
        case .planningHeld: "Planning hold"
        case .planningReleased: "Hold released"
        case .failed: "Failed"
        case .cancelled: "Cancelled"
        case .throttled: "Throttled"
        }
    }
}

public enum ActivityActor: String, Codable, CaseIterable, Sendable {
    case manual, agent, cli, planner, runner
    public var label: String {
        switch self {
        case .manual: "Manual"
        case .agent: "Approved Agent edit"
        case .cli: "CLI"
        case .planner: "Planner"
        case .runner: "Verified runner"
        }
    }
}

public enum PlanningHold: String, Codable, Sendable {
    case reserve, cooldown, disabled, budget, capacity, tier, model, failover
}

public struct TaskSnapshot: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public var title: String
    public let projectID: UUID?
    public var project: String
    public let kind: WorkItemKind
    public let source: TaskSourceKind
    public let tier: ModelTier
    public let previous: WorkItemStatus?
    public let status: WorkItemStatus
    public let plannedProvider: AIProviderKind?
    public var plannedModel: String?

    public init(_ item: WorkItem, in state: HubState, before: WorkItem? = nil) {
        id = item.id
        title = item.title
        projectID = item.projectID
        project = state.projects.first { $0.id == item.projectID }?.name ?? "Unlinked"
        kind = item.kind
        source = item.source
        tier = item.tier
        previous = before?.status
        status = item.status
        plannedProvider = state.providers.first { $0.id == before?.assignedProviderID }?.kind
        plannedModel = before?.assignedModelName
    }
}

public struct ActivityEvent: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let occurredAt: Date
    public var sequence: Int = 0
    public let outcome: Outcome
    public let actor: ActivityActor
    public var task: TaskSnapshot?
    public var attemptID: UUID?
    public var questionID: UUID?
    public var runID: UUID?
    public var provider: AIProviderKind?
    public var model: String?
    public var requestedModel: String?
    public var reason: String?
    public var retryAt: Date?
    public var note: String?
    public var title: String { task?.title ?? "Unlinked Agent request" }
    public init(
        _ outcome: Outcome, actor: ActivityActor, at date: Date = Date(), task: TaskSnapshot? = nil,
        id: UUID = UUID(), attempt: UUID? = nil, question: UUID? = nil
    ) {
        self.id = id
        self.outcome = outcome
        self.actor = actor
        occurredAt = date
        self.task = task
        attemptID = attempt
        questionID = question
    }
}

public struct InformationRequest: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let taskID: UUID
    public let question: String
    public let context: String
    public let openedAt: Date
    public let openedBy: ActivityActor
    public var resolvedAt: Date?
    public var resolvedBy: ActivityActor?
    public var answer: String?
    public var destination: WorkItemStatus?
}

public struct ReportHistory: Codable, Hashable, Sendable {
    public var generation = UUID()
    public var revision = UUID()
    public var coverageStartedAt = Date()
    public var events: [ActivityEvent] = []
    var commandIDs: Set<UUID>?
    public var questions: [InformationRequest] = []
    public var undated: [TaskSnapshot] = []
    public init() {}
    public var open: [InformationRequest] {
        questions.filter { $0.resolvedAt == nil }.sorted { $0.openedAt < $1.openedAt }
    }
    mutating func append(_ event: ActivityEvent) {
        var stored = event
        stored.sequence = (events.last?.sequence ?? 0) + 1
        events.append(stored)
    }
}
