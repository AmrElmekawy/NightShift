import Foundation

/// Overnight scheduling configuration and automation preferences.
public struct NightShiftPlan: Codable, Hashable, Sendable {
    public var isAutoScheduleEnabled: Bool
    /// 24-hour local start hour (e.g. 23 = 11:00 PM).
    public var startHour: Int
    public var startMinute: Int
    /// Maximum percentage of spendable quota allowed to be consumed in a single Night Shift.
    public var maxSessionBudgetPercent: Int
    /// Automatically reroute tasks to the next eligible subscription on reserve/cooldown.
    public var autoFailoverEnabled: Bool
    /// Enable cross-model review pass (different provider reviews changes).
    public var crossModelReviewEnabled: Bool
    public var lastDistributedAt: Date?

    public init(
        isAutoScheduleEnabled: Bool = false,
        startHour: Int = 23,
        startMinute: Int = 30,
        maxSessionBudgetPercent: Int = 40,
        autoFailoverEnabled: Bool = true,
        crossModelReviewEnabled: Bool = true,
        lastDistributedAt: Date? = nil
    ) {
        self.isAutoScheduleEnabled = isAutoScheduleEnabled
        self.startHour = min(max(startHour, 0), 23)
        self.startMinute = min(max(startMinute, 0), 59)
        self.maxSessionBudgetPercent = min(max(maxSessionBudgetPercent, 5), 100)
        self.autoFailoverEnabled = autoFailoverEnabled
        self.crossModelReviewEnabled = crossModelReviewEnabled
        self.lastDistributedAt = lastDistributedAt
    }

    public var formattedStartTime: String {
        String(format: "%02d:%02d", startHour, startMinute)
    }
}

/// Root persisted state of the personal MixHub workbench.
public struct HubState: Codable, Hashable, Sendable {
    public var schemaVersion: Int
    public var providers: [AIProvider]
    public var projects: [Project]
    public var workItems: [WorkItem]
    public var nightShift: NightShiftPlan

    public init(
        schemaVersion: Int = 1,
        providers: [AIProvider],
        projects: [Project],
        workItems: [WorkItem],
        nightShift: NightShiftPlan = NightShiftPlan()
    ) {
        self.schemaVersion = schemaVersion
        self.providers = providers
        self.projects = projects
        self.workItems = workItems
        self.nightShift = nightShift
    }
}
