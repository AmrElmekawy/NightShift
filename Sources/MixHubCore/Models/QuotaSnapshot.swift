import Foundation

/// How the quota telemetry was obtained.
public enum QuotaSource: String, Codable, Hashable, Sendable {
    case liveProbe
    case localLogs
    case estimated

    public var label: String {
        switch self {
        case .liveProbe: "Live Probe"
        case .localLogs: "Local Logs"
        case .estimated: "Manual / Est."
        }
    }
}

/// How urgently a provider's remaining quota should be spent before resetting.
public enum WasteUrgency: String, Codable, Hashable, Sendable, Comparable {
    case critical
    case high
    case medium
    case low
    case reserved
    case unlimited

    public var label: String {
        switch self {
        case .critical: "Expiring Soon"
        case .high: "Use Tonight"
        case .medium: "Balanced"
        case .low: "Save for Later"
        case .reserved: "At Reserve"
        case .unlimited: "Unlimited"
        }
    }

    /// Higher score means higher scheduling priority for expiry-first routing.
    public var priorityScore: Int {
        switch self {
        case .critical: 5
        case .high: 4
        case .medium: 3
        case .low: 2
        case .unlimited: 1
        case .reserved: 0
        }
    }

    public static func < (lhs: WasteUrgency, rhs: WasteUrgency) -> Bool {
        lhs.priorityScore < rhs.priorityScore
    }
}

/// Point-in-time quota telemetry for an AI provider subscription.
public struct QuotaSnapshot: Codable, Hashable, Sendable {
    /// Percentage of the current quota window remaining (0...100). Ignored if `isUnlimited` is true.
    public var remainingPercent: Int
    /// Next quota reset timestamp (nil for unlimited free tiers).
    public var resetAt: Date?
    /// Whether this provider has no fixed expiring quota window (e.g. OpenCode free models).
    public var isUnlimited: Bool
    /// Telemetry origin.
    public var source: QuotaSource
    /// Optional temporary rate-limit cooldown timestamp.
    public var cooldownUntil: Date?
    /// Timestamp when this snapshot was last updated.
    public var updatedAt: Date

    public init(
        remainingPercent: Int,
        resetAt: Date?,
        isUnlimited: Bool = false,
        source: QuotaSource = .estimated,
        cooldownUntil: Date? = nil,
        updatedAt: Date = Date()
    ) {
        self.remainingPercent = min(max(remainingPercent, 0), 100)
        self.resetAt = resetAt
        self.isUnlimited = isUnlimited
        self.source = source
        self.cooldownUntil = cooldownUntil
        self.updatedAt = updatedAt
    }

    public var usedPercent: Int {
        isUnlimited ? 0 : (100 - remainingPercent)
    }

    public func isCoolingDown(at now: Date = Date()) -> Bool {
        guard let cooldownUntil else { return false }
        return cooldownUntil > now
    }

    /// Remaining quota above the user's protected safety reserve floor.
    public func spendablePercent(safetyReservePercent: Int) -> Int {
        if isUnlimited { return 100 }
        return max(0, remainingPercent - min(max(safetyReservePercent, 0), 100))
    }

    /// Hours until reset (nil if unlimited or unknown).
    public func hoursUntilReset(from now: Date = Date()) -> Double? {
        guard !isUnlimited, let resetAt else { return nil }
        return max(0, resetAt.timeIntervalSince(now) / 3600.0)
    }

    /// Computes waste urgency so expiring subscriptions get prioritized first.
    public func wasteUrgency(safetyReservePercent: Int, now: Date = Date()) -> WasteUrgency {
        if isUnlimited {
            return .unlimited
        }
        let spendable = spendablePercent(safetyReservePercent: safetyReservePercent)
        if spendable <= 0 {
            return .reserved
        }
        guard let hours = hoursUntilReset(from: now) else {
            return .medium
        }
        if hours <= 12 && spendable >= 20 {
            return .critical
        }
        if hours <= 24 && spendable >= 15 {
            return .high
        }
        if hours <= 72 && spendable >= 25 {
            return .medium
        }
        return .low
    }
}
