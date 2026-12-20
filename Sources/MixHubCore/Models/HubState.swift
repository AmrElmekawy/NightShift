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
    public var history = ReportHistory()
    public var schemaVersion: Int
    public var providers: [AIProvider]
    public var projects: [Project]
    public var workItems: [WorkItem]
    public var nightShift: NightShiftPlan
    /// Latest scan report keyed by `Project.id`.
    public var scanReports: [UUID: ProjectScanReport]
    /// Latest Night Shift execution record keyed by `WorkItem.id`.
    public var runRecords: [UUID: NightShiftRunRecord]

    public init(
        schemaVersion: Int = 3,
        providers: [AIProvider],
        projects: [Project],
        workItems: [WorkItem],
        nightShift: NightShiftPlan = NightShiftPlan(),
        scanReports: [UUID: ProjectScanReport] = [:],
        runRecords: [UUID: NightShiftRunRecord] = [:]
    ) {
        self.schemaVersion = schemaVersion
        self.providers = providers
        self.projects = projects
        self.workItems = workItems
        self.nightShift = nightShift
        self.scanReports = scanReports
        self.runRecords = runRecords
    }

    private enum CodingKeys: String, CodingKey {
        case history
        case schemaVersion
        case providers
        case projects
        case workItems
        case nightShift
        case scanReports
        case runRecords
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.schemaVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        self.providers = try container.decode([AIProvider].self, forKey: .providers)
        self.projects = try container.decode([Project].self, forKey: .projects)
        self.workItems = try container.decode([WorkItem].self, forKey: .workItems)
        self.nightShift = try container.decodeIfPresent(NightShiftPlan.self, forKey: .nightShift) ?? NightShiftPlan()
        self.scanReports = try container.decodeIfPresent([UUID: ProjectScanReport].self, forKey: .scanReports) ?? [:]
        self.runRecords = try container.decodeIfPresent([UUID: NightShiftRunRecord].self, forKey: .runRecords) ?? [:]
        guard (1...3).contains(schemaVersion), Set(workItems.map(\.id)).count == workItems.count,
              Set(projects.map(\.id)).count == projects.count else { throw AgentError("Unsupported or invalid workspace.") }
        if schemaVersion < 3 {
            history.undated = workItems.filter { $0.status == .done }.map { TaskSnapshot($0, in: self) }
        } else {
            history = try container.decode(ReportHistory.self, forKey: .history)
        }
    }
}
