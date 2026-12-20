import Foundation

/// Duration presets for a force-started Night Shift execution session.
public enum NightShiftDuration: Int, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case fifteenMinutes = 15
    case thirtyMinutes = 30
    case sixtyMinutes = 60
    case unlimited = 0

    public var id: Int { rawValue }

    public var label: String {
        switch self {
        case .fifteenMinutes: "15 min"
        case .thirtyMinutes: "30 min"
        case .sixtyMinutes: "1 hour"
        case .unlimited: "Until Done"
        }
    }

    public var seconds: TimeInterval? {
        rawValue > 0 ? TimeInterval(rawValue * 60) : nil
    }
}

/// Terminal state of a single Night Shift task execution.
public enum NightShiftRunOutcome: String, Codable, Hashable, Sendable {
    case running
    case readyForReview
    case usageStopped
    case failed
    case cancelled
    case merged
    case discarded

    public var label: String {
        switch self {
        case .running: "In Progress"
        case .readyForReview: "Ready to Review"
        case .usageStopped: "Usage Stopped"
        case .failed: "Failed"
        case .cancelled: "Cancelled"
        case .merged: "Merged"
        case .discarded: "Discarded"
        }
    }
}

/// Persisted execution metadata for a task run inside an isolated git worktree.
public struct NightShiftRunRecord: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var runID: UUID
    public var workItemID: UUID
    public var projectID: UUID?
    public var repoPath: String
    public var worktreePath: String
    public var branchName: String
    public var baseCommit: String
    public var providerKind: AIProviderKind
    public var modelName: String
    public var modelFlag: String?
    public var startedAt: Date
    public var finishedAt: Date?
    public var outcome: NightShiftRunOutcome
    public var commitCount: Int
    public var diffStat: String
    public var summary: String
    public var errorMessage: String?

    public init(
        id: UUID = UUID(),
        runID: UUID,
        workItemID: UUID,
        projectID: UUID?,
        repoPath: String,
        worktreePath: String,
        branchName: String,
        baseCommit: String,
        providerKind: AIProviderKind,
        modelName: String,
        modelFlag: String? = nil,
        startedAt: Date = Date(),
        finishedAt: Date? = nil,
        outcome: NightShiftRunOutcome = .running,
        commitCount: Int = 0,
        diffStat: String = "",
        summary: String = "",
        errorMessage: String? = nil
    ) {
        self.id = id
        self.runID = runID
        self.workItemID = workItemID
        self.projectID = projectID
        self.repoPath = repoPath
        self.worktreePath = worktreePath
        self.branchName = branchName
        self.baseCommit = baseCommit
        self.providerKind = providerKind
        self.modelName = modelName
        self.modelFlag = modelFlag
        self.startedAt = startedAt
        self.finishedAt = finishedAt
        self.outcome = outcome
        self.commitCount = commitCount
        self.diffStat = diffStat
        self.summary = summary
        self.errorMessage = errorMessage
    }

    public var durationSeconds: Int? {
        guard let finishedAt else { return nil }
        return max(0, Int(finishedAt.timeIntervalSince(startedAt)))
    }
}
