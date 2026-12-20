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
        self.quota = quota
        self.safetyReservePercent = min(max(safetyReservePercent, 0), 100)
        self.isEnabled = isEnabled
        self.detectedCLIPath = detectedCLIPath
    }

    public var isCLIInstalled: Bool {
        detectedCLIPath != nil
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
        return quota.spendablePercent(safetyReservePercent: safetyReservePercent) > 0
    }
}
