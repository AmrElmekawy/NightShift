import Foundation

/// A concrete selectable model inside an AI subscription (e.g. Claude Opus, Gemini Neon, GPT-5).
public struct AIModel: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var displayName: String
    /// Optional CLI flag / identifier passed to local runners (e.g. "opus", "sonnet", "gpt-5").
    public var cliModelFlag: String?
    public var tier: ModelTier
    /// Whether this is the default model selected when routing a task of `tier` to this provider.
    public var isDefaultForTier: Bool
    public var isEnabled: Bool

    public init(
        id: String = UUID().uuidString,
        displayName: String,
        cliModelFlag: String? = nil,
        tier: ModelTier,
        isDefaultForTier: Bool = false,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.displayName = displayName
        self.cliModelFlag = cliModelFlag
        self.tier = tier
        self.isDefaultForTier = isDefaultForTier
        self.isEnabled = isEnabled
    }
}

/// Curated default model catalogs per provider kind (fully editable by the user at runtime).
public enum AIModelCatalog {
    public static func defaultModels(for kind: AIProviderKind) -> [AIModel] {
        switch kind {
        case .claude:
            return [
                AIModel(
                    id: "claude-opus",
                    displayName: "Claude Opus",
                    cliModelFlag: "opus",
                    tier: .high,
                    isDefaultForTier: true
                ),
                AIModel(
                    id: "claude-sonnet",
                    displayName: "Claude Sonnet",
                    cliModelFlag: "sonnet",
                    tier: .mid,
                    isDefaultForTier: true
                ),
                AIModel(
                    id: "claude-haiku",
                    displayName: "Claude Haiku",
                    cliModelFlag: "haiku",
                    tier: .low,
                    isDefaultForTier: true
                )
            ]

        case .codex:
            return [
                AIModel(
                    id: "openai-gpt-5",
                    displayName: "GPT-5 (High)",
                    cliModelFlag: "gpt-5",
                    tier: .high,
                    isDefaultForTier: true
                ),
                AIModel(
                    id: "openai-codex",
                    displayName: "Codex",
                    cliModelFlag: "codex",
                    tier: .mid,
                    isDefaultForTier: true
                ),
                AIModel(
                    id: "openai-gpt-5-mini",
                    displayName: "GPT-5 Mini",
                    cliModelFlag: "gpt-5-mini",
                    tier: .low,
                    isDefaultForTier: true
                )
            ]

        case .gemini:
            return [
                AIModel(
                    id: "google-gemini-neon",
                    displayName: "Gemini Neon",
                    cliModelFlag: "neon",
                    tier: .high,
                    isDefaultForTier: true
                ),
                AIModel(
                    id: "google-gemini-carbon",
                    displayName: "Gemini Carbon",
                    cliModelFlag: "carbon",
                    tier: .mid,
                    isDefaultForTier: true
                ),
                AIModel(
                    id: "google-gemini-hydrogen",
                    displayName: "Gemini Hydrogen",
                    cliModelFlag: "hydrogen",
                    tier: .low,
                    isDefaultForTier: true
                ),
                AIModel(
                    id: "google-gemini-pro",
                    displayName: "Gemini 2.5 Pro",
                    cliModelFlag: "gemini-2.5-pro",
                    tier: .high,
                    isDefaultForTier: false
                ),
                AIModel(
                    id: "google-gemini-flash",
                    displayName: "Gemini 2.5 Flash",
                    cliModelFlag: "gemini-2.5-flash",
                    tier: .mid,
                    isDefaultForTier: false
                )
            ]

        case .opencode:
            return [
                AIModel(
                    id: "opencode-qwen-coder",
                    displayName: "Qwen 2.5 Coder",
                    cliModelFlag: "qwen2.5-coder",
                    tier: .low,
                    isDefaultForTier: true
                ),
                AIModel(
                    id: "opencode-deepseek-r1",
                    displayName: "DeepSeek R1 Free",
                    cliModelFlag: "deepseek-r1",
                    tier: .mid,
                    isDefaultForTier: true
                ),
                AIModel(
                    id: "opencode-llama-3",
                    displayName: "Llama 3.3 Free",
                    cliModelFlag: "llama-3.3",
                    tier: .low,
                    isDefaultForTier: false
                )
            ]
        }
    }
}
