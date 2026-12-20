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
    /// Optional specific model ID override (e.g. "google-gemini-neon", "claude-opus").
    public var preferredModelID: String?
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
        preferredModelID: String? = nil,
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
        self.preferredModelID = preferredModelID
        self.status = status
        self.lastTouchedAt = lastTouchedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case summary
        case localPath
        case remoteURL
        case source
        case defaultTier
        case preferredProviderID
        case preferredModelID
        case status
        case lastTouchedAt
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.name = try container.decode(String.self, forKey: .name)
        self.summary = try container.decodeIfPresent(String.self, forKey: .summary) ?? ""
        self.localPath = try container.decodeIfPresent(String.self, forKey: .localPath)
        self.remoteURL = try container.decodeIfPresent(String.self, forKey: .remoteURL)
        self.source = try container.decodeIfPresent(TaskSourceKind.self, forKey: .source) ?? .local
        self.defaultTier = try container.decodeIfPresent(ModelTier.self, forKey: .defaultTier) ?? .mid
        self.preferredProviderID = try container.decodeIfPresent(UUID.self, forKey: .preferredProviderID)
        self.preferredModelID = try container.decodeIfPresent(String.self, forKey: .preferredModelID)
        self.status = try container.decodeIfPresent(ProjectStatus.self, forKey: .status) ?? .active
        self.lastTouchedAt = try container.decodeIfPresent(Date.self, forKey: .lastTouchedAt) ?? Date()
    }
}
