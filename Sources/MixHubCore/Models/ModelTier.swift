import Foundation

/// Complexity & intelligence tier used to match projects/tasks with AI subscriptions.
public enum ModelTier: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case high
    case mid
    case low

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .high: "High"
        case .mid: "Mid"
        case .low: "Low"
        }
    }

    public var subtitle: String {
        switch self {
        case .high: "Architecture, hard bugs, deep reviews"
        case .mid: "Standard features & refactors"
        case .low: "Tests, lint, docs, boilerplate"
        }
    }

    /// Numeric rank for fallback comparisons (higher = stronger reasoning).
    public var rank: Int {
        switch self {
        case .high: 3
        case .mid: 2
        case .low: 1
        }
    }
}

/// Origin system for a project or work item.
public enum TaskSourceKind: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case local
    case github
    case jira
    case trello

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .local: "Local"
        case .github: "GitHub"
        case .jira: "Jira"
        case .trello: "Trello"
        }
    }

    public var symbolName: String {
        switch self {
        case .local: "laptopcomputer"
        case .github: "chevron.left.forwardslash.chevron.right"
        case .jira: "checklist"
        case .trello: "rectangle.split.3x1"
        }
    }
}
