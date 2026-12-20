import Foundation

public enum WorkItemKind: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case task
    case feature
    case bug
    case roadmap
    case idea

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .task: "Task"
        case .feature: "Feature"
        case .bug: "Bug"
        case .roadmap: "Roadmap"
        case .idea: "Idea"
        }
    }

    public var symbolName: String {
        switch self {
        case .task: "checkmark.circle"
        case .feature: "wand.and.stars"
        case .bug: "ladybug"
        case .roadmap: "map"
        case .idea: "lightbulb"
        }
    }
}

public enum WorkItemStatus: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case backlog
    case queuedForNightShift
    case inProgress
    case readyForReview
    case done, waitingForInput, waitingForQuota

    public var blocked: Bool { self == .waitingForInput || self == .waitingForQuota }
    public var actionable: Bool { !blocked && self != .done }

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .backlog: "Backlog"
        case .queuedForNightShift: "Queued Tonight"
        case .inProgress: "Running"
        case .readyForReview: "Ready to Review"
        case .done: "Done"
        case .waitingForInput: "Needs input"
        case .waitingForQuota: "Usage stopped"
        }
    }
}

/// An actionable item, board card, roadmap milestone, or pending idea.
public struct WorkItem: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var projectID: UUID?
    public var title: String
    public var details: String
    public var kind: WorkItemKind
    public var source: TaskSourceKind
    public var externalRef: String?
    public var tier: ModelTier
    public var status: WorkItemStatus
    /// Lower number = higher priority in queue (1 is highest).
    public var priority: Int
    /// Assigned AI provider from manual override or `QuotaScheduler`.
    public var assignedProviderID: UUID?
    /// Concrete assigned model ID resolved by `QuotaScheduler` (e.g. "google-gemini-neon").
    public var assignedModelID: String?
    /// Human-readable assigned model name (e.g. "Gemini Neon", "Claude Opus").
    public var assignedModelName: String?
    /// Human-readable explanation of why this provider/model was selected (or why unassigned).
    public var routingReason: String?
    public var holds: [AIProviderKind: PlanningHold]?
    public var blockerID: UUID?
    mutating func clearRoute() {
        assignedProviderID = nil
        assignedModelID = nil
        assignedModelName = nil
        routingReason = nil
        holds = nil
    }
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        projectID: UUID? = nil,
        title: String,
        details: String = "",
        kind: WorkItemKind = .task,
        source: TaskSourceKind = .local,
        externalRef: String? = nil,
        tier: ModelTier = .mid,
        status: WorkItemStatus = .backlog,
        priority: Int = 2,
        assignedProviderID: UUID? = nil,
        assignedModelID: String? = nil,
        assignedModelName: String? = nil,
        routingReason: String? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.projectID = projectID
        self.title = title
        self.details = details
        self.kind = kind
        self.source = source
        self.externalRef = externalRef
        self.tier = tier
        self.status = status
        self.priority = priority
        self.assignedProviderID = assignedProviderID
        self.assignedModelID = assignedModelID
        self.assignedModelName = assignedModelName
        self.routingReason = routingReason
        self.createdAt = createdAt
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case projectID
        case title
        case details
        case kind
        case source
        case externalRef
        case tier
        case status
        case priority
        case assignedProviderID
        case assignedModelID
        case assignedModelName
        case routingReason, holds, blockerID
        case createdAt
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.holds = try container.decodeIfPresent([AIProviderKind: PlanningHold].self, forKey: .holds)
        self.blockerID = try container.decodeIfPresent(UUID.self, forKey: .blockerID)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.projectID = try container.decodeIfPresent(UUID.self, forKey: .projectID)
        self.title = try container.decode(String.self, forKey: .title)
        self.details = try container.decodeIfPresent(String.self, forKey: .details) ?? ""
        self.kind = try container.decodeIfPresent(WorkItemKind.self, forKey: .kind) ?? .task
        self.source = try container.decodeIfPresent(TaskSourceKind.self, forKey: .source) ?? .local
        self.externalRef = try container.decodeIfPresent(String.self, forKey: .externalRef)
        self.tier = try container.decodeIfPresent(ModelTier.self, forKey: .tier) ?? .mid
        self.status = try container.decodeIfPresent(WorkItemStatus.self, forKey: .status) ?? .backlog
        self.priority = try container.decodeIfPresent(Int.self, forKey: .priority) ?? 2
        self.assignedProviderID = try container.decodeIfPresent(UUID.self, forKey: .assignedProviderID)
        self.assignedModelID = try container.decodeIfPresent(String.self, forKey: .assignedModelID)
        self.assignedModelName = try container.decodeIfPresent(String.self, forKey: .assignedModelName)
        self.routingReason = try container.decodeIfPresent(String.self, forKey: .routingReason)
        self.createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
    }
}
