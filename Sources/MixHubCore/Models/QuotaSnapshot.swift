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

/// A rolling or fixed quota window (e.g. 5-hour session window or 7-day weekly window).
public struct QuotaWindow: Codable, Hashable, Sendable {
    /// Percentage remaining in this window (0...100).
    public var remainingPercent: Int
    /// Window length in minutes (e.g. 300 = 5 hours, 10080 = 7 days).
    public var windowDurationMinutes: Int
    /// Next reset timestamp for this window.
    public var resetAt: Date?

    public init(
        remainingPercent: Int,
        windowDurationMinutes: Int = 300,
        resetAt: Date?
    ) {
        self.remainingPercent = min(max(remainingPercent, 0), 100)
        self.windowDurationMinutes = max(1, windowDurationMinutes)
        self.resetAt = resetAt
    }

    public var usedPercent: Int {
        100 - remainingPercent
    }

    public var label: String {
        if windowDurationMinutes % (24 * 60) == 0 {
            let days = windowDurationMinutes / (24 * 60)
            return days == 7 ? "Weekly" : "\(days)d"
        }
        if windowDurationMinutes % 60 == 0 {
            return "\(windowDurationMinutes / 60)h"
        }
        return "\(windowDurationMinutes)m"
    }

    /// True if this window is at 0% remaining and has not yet passed its reset time.
    public func isExhausted(at now: Date = Date()) -> Bool {
        guard remainingPercent <= 0 else { return false }
        if let resetAt {
            return resetAt > now
        }
        return true
    }

    /// Effective remaining percent, returning 100% once a past `resetAt` has elapsed.
    public func effectiveRemainingPercent(at now: Date = Date()) -> Int {
        if let resetAt, resetAt <= now {
            return 100
        }
        return remainingPercent
    }
}

/// How urgently a provider's remaining quota should be spent before resetting.
public enum WasteUrgency: String, Codable, Hashable, Sendable, Comparable {
    case critical
    case high
    case medium
    case low
    case reserved
    case sessionLimited
    case unlimited

    public var label: String {
        switch self {
        case .critical: "Expiring Soon"
        case .high: "Use Tonight"
        case .medium: "Balanced"
        case .low: "Save for Later"
        case .reserved: "At Reserve"
        case .sessionLimited: "5h Limit Reached"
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
        case .reserved, .sessionLimited: 0
        }
    }

    public static func < (lhs: WasteUrgency, rhs: WasteUrgency) -> Bool {
        lhs.priorityScore < rhs.priorityScore
    }
}

/// Point-in-time quota telemetry for an AI provider subscription (Weekly + optional 5-hour session window).
public struct QuotaSnapshot: Codable, Hashable, Sendable {
    /// Percentage of the weekly quota window remaining (0...100). Ignored if `isUnlimited` is true.
    public var remainingPercent: Int
    /// Next weekly quota reset timestamp (nil for unlimited free tiers).
    public var resetAt: Date?
    /// Optional short-term rolling session window (e.g. 5-hour Codex / Claude limit).
    public var sessionWindow: QuotaWindow?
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
        sessionWindow: QuotaWindow? = nil,
        isUnlimited: Bool = false,
        source: QuotaSource = .estimated,
        cooldownUntil: Date? = nil,
        updatedAt: Date = Date()
    ) {
        self.remainingPercent = min(max(remainingPercent, 0), 100)
        self.resetAt = resetAt
        self.sessionWindow = sessionWindow
        self.isUnlimited = isUnlimited
        self.source = source
        self.cooldownUntil = cooldownUntil
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case remainingPercent
        case resetAt
        case sessionWindow
        case isUnlimited
        case source
        case cooldownUntil
        case updatedAt
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.remainingPercent = min(max(try container.decode(Int.self, forKey: .remainingPercent), 0), 100)
        self.resetAt = try container.decodeIfPresent(Date.self, forKey: .resetAt)
        self.sessionWindow = try container.decodeIfPresent(QuotaWindow.self, forKey: .sessionWindow)
        self.isUnlimited = try container.decodeIfPresent(Bool.self, forKey: .isUnlimited) ?? false
        self.source = try container.decodeIfPresent(QuotaSource.self, forKey: .source) ?? .estimated
        self.cooldownUntil = try container.decodeIfPresent(Date.self, forKey: .cooldownUntil)
        self.updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }

    public var usedPercent: Int {
        isUnlimited ? 0 : (100 - remainingPercent)
    }

    public func isCoolingDown(at now: Date = Date()) -> Bool {
        guard let cooldownUntil else { return false }
        return cooldownUntil > now
    }

    public func isSessionExhausted(at now: Date = Date()) -> Bool {
        guard !isUnlimited, let sessionWindow else { return false }
        return sessionWindow.isExhausted(at: now)
    }

    /// Remaining weekly quota above the user's protected safety reserve floor.
    public func spendablePercent(safetyReservePercent: Int) -> Int {
        if isUnlimited { return 100 }
        return max(0, remainingPercent - min(max(safetyReservePercent, 0), 100))
    }

    /// Hours until weekly reset (nil if unlimited or unknown).
    public func hoursUntilReset(from now: Date = Date()) -> Double? {
        guard !isUnlimited, let resetAt else { return nil }
        return max(0, resetAt.timeIntervalSince(now) / 3600.0)
    }

    /// Computes waste urgency so expiring subscriptions get prioritized first,
    /// while flagging exhausted 5-hour session windows immediately.
    public func wasteUrgency(safetyReservePercent: Int, now: Date = Date()) -> WasteUrgency {
        if isUnlimited {
            return .unlimited
        }
        if isSessionExhausted(at: now) {
            return .sessionLimited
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
