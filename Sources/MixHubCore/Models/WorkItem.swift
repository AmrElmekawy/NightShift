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
    case done

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .backlog: "Backlog"
        case .queuedForNightShift: "Queued Tonight"
        case .inProgress: "Running"
        case .readyForReview: "Ready to Review"
        case .done: "Done"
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
    /// Human-readable explanation of why this provider was selected (or why unassigned).
    public var routingReason: String?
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
        self.routingReason = routingReason
        self.createdAt = createdAt
    }
}
