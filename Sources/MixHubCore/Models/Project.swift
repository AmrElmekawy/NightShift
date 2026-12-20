import Foundation

public enum ProjectStatus: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case active
    case paused
    case archived

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .active: "Active"
        case .paused: "Paused"
        case .archived: "Archived"
        }
    }
}

/// A local or remote software project managed inside MixHub.
public struct Project: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var summary: String
    public var localPath: String?
    public var remoteURL: String?
    public var source: TaskSourceKind
    public var defaultTier: ModelTier
    /// Optional preferred provider override for this project.
    public var preferredProviderID: UUID?
    public var status: ProjectStatus
    public var lastTouchedAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        summary: String = "",
        localPath: String? = nil,
        remoteURL: String? = nil,
        source: TaskSourceKind = .local,
        defaultTier: ModelTier = .mid,
        preferredProviderID: UUID? = nil,
        status: ProjectStatus = .active,
        lastTouchedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.summary = summary
        self.localPath = localPath
        self.remoteURL = remoteURL
        self.source = source
        self.defaultTier = defaultTier
        self.preferredProviderID = preferredProviderID
        self.status = status
        self.lastTouchedAt = lastTouchedAt
    }
}
