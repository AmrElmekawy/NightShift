import Foundation

/// Supported AI subscription / local runner kinds.
public enum AIProviderKind: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case claude
    case codex
    case gemini
    case opencode

    public var id: String { rawValue }

    public var defaultName: String {
        switch self {
        case .claude: "Claude"
        case .codex: "ChatGPT / Codex"
        case .gemini: "Google / Gemini"
        case .opencode: "OpenCode Free"
        }
    }

    public var defaultExecutableName: String {
        switch self {
        case .claude: "claude"
        case .codex: "codex"
        case .gemini: "gemini"
        case .opencode: "opencode"
        }
    }

    public var symbolName: String {
        switch self {
        case .claude: "sparkles"
        case .codex: "bolt.horizontal.circle"
        case .gemini: "diamond.fill"
        case .opencode: "terminal"
        }
    }
}

/// Configured AI subscription or local free-model runner inside MixHub.
public struct AIProvider: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var kind: AIProviderKind
    public var displayName: String
    public var planLabel: String
    public var supportedTiers: [ModelTier]
    public var availableModels: [AIModel]
    public var quota: QuotaSnapshot
    /// Minimum remaining percentage to protect for manual daytime work (0...100).
    public var safetyReservePercent: Int
    public var isEnabled: Bool
    /// Detected path to local CLI binary if installed on this Mac.
    public var detectedCLIPath: String?

    public init(
        id: UUID = UUID(),
        kind: AIProviderKind,
        displayName: String? = nil,
        planLabel: String,
        supportedTiers: [ModelTier],
        availableModels: [AIModel]? = nil,
        quota: QuotaSnapshot,
        safetyReservePercent: Int = 20,
        isEnabled: Bool = true,
        detectedCLIPath: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.displayName = displayName ?? kind.defaultName
        self.planLabel = planLabel
        self.supportedTiers = supportedTiers
        self.availableModels = availableModels ?? AIModelCatalog.defaultModels(for: kind)
        self.quota = quota
        self.safetyReservePercent = min(max(safetyReservePercent, 0), 100)
        self.isEnabled = isEnabled
        self.detectedCLIPath = detectedCLIPath
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case kind
        case displayName
        case planLabel
        case supportedTiers
        case availableModels
        case quota
        case safetyReservePercent
        case isEnabled
        case detectedCLIPath
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try container.decode(AIProviderKind.self, forKey: .kind)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.kind = kind
        self.displayName = try container.decode(String.self, forKey: .displayName)
        self.planLabel = try container.decode(String.self, forKey: .planLabel)
        self.supportedTiers = try container.decode([ModelTier].self, forKey: .supportedTiers)
        let decodedModels = try container.decodeIfPresent([AIModel].self, forKey: .availableModels)
        self.availableModels = (decodedModels?.isEmpty == false)
            ? decodedModels!
            : AIModelCatalog.defaultModels(for: kind)
        self.quota = try container.decode(QuotaSnapshot.self, forKey: .quota)
        self.safetyReservePercent = try container.decode(Int.self, forKey: .safetyReservePercent)
        self.isEnabled = try container.decode(Bool.self, forKey: .isEnabled)
        self.detectedCLIPath = try container.decodeIfPresent(String.self, forKey: .detectedCLIPath)
    }

    public var isCLIInstalled: Bool {
        detectedCLIPath != nil
    }

    public var enabledModels: [AIModel] {
        availableModels.filter(\.isEnabled)
    }

    public func model(for id: String?) -> AIModel? {
        guard let id else { return nil }
        return availableModels.first { $0.id == id }
    }

    /// Resolves the best enabled model on this provider for a target complexity tier.
    public func defaultModel(for tier: ModelTier) -> AIModel? {
        let enabled = enabledModels
        if let exactDefault = enabled.first(where: { $0.tier == tier && $0.isDefaultForTier }) {
            return exactDefault
        }
        if let exactAny = enabled.first(where: { $0.tier == tier }) {
            return exactAny
        }
        // Graceful fallback to closest rank model on this provider.
        return enabled.min { abs($0.tier.rank - tier.rank) < abs($1.tier.rank - tier.rank) }
            ?? availableModels.first
    }

    public func supports(_ tier: ModelTier) -> Bool {
        supportedTiers.contains(tier)
    }

    public func wasteUrgency(at now: Date = Date()) -> WasteUrgency {
        quota.wasteUrgency(safetyReservePercent: safetyReservePercent, now: now)
    }

    public func isAvailableForScheduling(at now: Date = Date()) -> Bool {
        guard isEnabled else { return false }
        guard !quota.isCoolingDown(at: now) else { return false }
        guard !quota.isSessionExhausted(at: now) else { return false }
        return quota.spendablePercent(safetyReservePercent: safetyReservePercent) > 0
    }
}
