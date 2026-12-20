import Foundation

public enum ReportPeriod: String, CaseIterable, Codable, Sendable {
    case today, yesterday, last7, last30, thisWeek, all, custom
    public var label: String {
        switch self {
        case .today: "Today"
        case .yesterday: "Yesterday"
        case .last7: "Last 7 days"
        case .last30: "Last 30 days"
        case .thisWeek: "This week"
        case .all: "All recorded dates"
        case .custom: "Custom"
        }
    }
}

public enum ReportFilter: String, CaseIterable, Codable, Sendable {
    case projectIDs, outcomes, providerIDs, modelIDs, actors, kinds, sources, tiers, resolutions
    public var label: String {
        switch self {
        case .projectIDs: "Project"
        case .outcomes: "Outcome"
        case .providerIDs: "Provider"
        case .modelIDs: "Model"
        case .actors: "Actor"
        case .kinds: "Kind"
        case .sources: "Source"
        case .tiers: "Tier"
        case .resolutions: "Resolution"
        }
    }
}

public struct ReportQuery: Hashable, Sendable {
    public var period: ReportPeriod = .last7
    public var from = Date()
    public var through = Date()
    public var filters: [ReportFilter: Set<String>] = [:]
    public var text = ""
    public var oldest = false
    public var runID: UUID?
    public var attention = false
    public init() {}

    public func bounds(now: Date, calendar: Calendar) throws -> Range<Date>? {
        let today = calendar.startOfDay(for: now)
        var last = today
        let start: Date
        func day(_ n: Int, _ date: Date) -> Date { calendar.date(byAdding: .day, value: n, to: date)! }
        switch period {
        case .all: return nil
        case .today: start = today
        case .yesterday:
            start = day(-1, today)
            last = start
        case .last7: start = day(-6, today)
        case .last30: start = day(-29, today)
        case .thisWeek: start = calendar.dateInterval(of: .weekOfYear, for: today)!.start
        case .custom:
            start = calendar.startOfDay(for: from)
            last = calendar.startOfDay(for: through)
            guard start <= last else { throw AgentError("The end date must be on or after the start date.") }
        }
        return start..<day(1, last)
    }
}

public struct ReportRow: Identifiable, Sendable, Hashable {
    public var event: ActivityEvent
    public var resolution: String
    public init(event: ActivityEvent, resolution: String) {
        self.event = event
        self.resolution = resolution
    }
    public var id: UUID { event.id }
    public func key(_ filter: ReportFilter) -> String {
        switch filter {
        case .projectIDs: event.task?.projectID?.uuidString ?? "unlinked"
        case .outcomes: event.outcome.rawValue
        case .providerIDs: event.provider?.rawValue ?? "unknown"
        case .modelIDs: event.model ?? "unknown"
        case .actors: event.actor.rawValue
        case .kinds: event.task?.kind.rawValue ?? "unlinked"
        case .sources: event.task?.source.rawValue ?? "unlinked"
        case .tiers: event.task?.tier.rawValue ?? "unlinked"
        case .resolutions: resolution
        }
    }
    public func label(_ filter: ReportFilter) -> String {
        switch filter {
        case .projectIDs: event.task?.project ?? "Unlinked"
        case .outcomes: event.outcome.label
        case .providerIDs: event.provider?.defaultName ?? "Unknown"
        case .actors: event.actor.label
        case .modelIDs: event.model ?? "Unknown"
        default: key(filter).capitalized
        }
    }
}

public struct ReportSnapshot: Sendable {
    public let query: ReportQuery
    public let asOf: Date
    public let calendar: Calendar
    public let coverage: Date
    public let warnings: [String]
    public let rows: [ReportRow]
    public let completed: Int
    public let stops: Int
    public let raised: Int
    public let open: Int
    public let undated: [TaskSnapshot]
}
