import CryptoKit
import Foundation

/// Immutable, redacted data captured before the first draft change.
struct AgentReport: Codable, Sendable {
    var snapshot = UUID()
    let asOf: Date
    let calendar: Calendar
    let history: ReportHistory
    let warnings: [String]
    init(history: ReportHistory, standalone: [ActivityEvent], warnings: [String]) {
        self.warnings = warnings
        asOf = Date()
        calendar = .current
        var copy = history
        copy.questions = []
        copy.commandIDs = nil
        copy.undated = []
        copy.events = (history.events + standalone).map(ReportExporter.publicEvent)
        self.history = copy
    }

    static var tool: AgentTool {
        var fields: [String: AgentTool.Field] = [
            "view": .choice(["history", "attention"]), "period": .choice(ReportPeriod.allCases.map(\.rawValue)),
            "from": .text, "through": .text, "text": .text, "runID": .id,
            "order": .choice(["newest", "oldest"]), "pageSize": .number(1, 100), "cursor": .text,
        ]
        for key in ReportFilter.allCases { fields[key.rawValue] = .strings }
        return AgentTool(
            "activity_report",
            "Read committed history (default last7) or attention (all open questions). Custom dates use YYYY-MM-DD. Filters are arrays. Provider IDs are codex, claude, gemini, opencode or unknown. Outcomes include completed, usageStopped, inputRequested, planningHeld, failed. Use project UUIDs or unlinked.",
            fields)
    }

    func read(_ args: Arguments) throws -> String {
        let invalid = AgentError("Invalid filters, dates or expired cursor. Start a new query.")
        var q = ReportQuery()
        q.attention = args.string("view") == "attention"
        if q.attention {
            guard Set(args.keys).isSubset(of: ["view", "projectIDs", "text", "pageSize", "cursor"]) else {
                throw invalid
            }
            q.period = .all
        } else if let raw = args.string("period"), let period = ReportPeriod(rawValue: raw) {
            q.period = period
        }
        q.oldest = q.attention || args.string("order") == "oldest"
        q.runID = args.uuid("runID")
        q.text = args.string("text") ?? ""
        if q.period == .custom {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = calendar.timeZone
            f.dateFormat = "yyyy-MM-dd"
            func day(_ key: String) throws -> Date {
                guard let s = args.string(key), let d = f.date(from: s), f.string(from: d) == s else { throw invalid }
                return d
            }
            q.from = try day("from")
            q.through = try day("through")
        } else if args["from"] != nil || args["through"] != nil {
            throw invalid
        }
        for key in ReportFilter.allCases {
            guard let values = args[key.rawValue] as? [String] else { continue }
            q.filters[key] = try Set(
                values.map { s in
                    let valid: Bool
                    switch key {
                    case .projectIDs:
                        if let id = UUID(uuidString: s) { return id.uuidString }
                        valid = s == "unlinked"
                    case .providerIDs: valid = AIProviderKind(rawValue: s) != nil || s == "unknown"
                    case .actors: valid = ActivityActor(rawValue: s) != nil
                    case .outcomes: valid = Outcome(rawValue: s) != nil
                    case .sources: valid = TaskSourceKind(rawValue: s) != nil || s == "unlinked"
                    case .tiers: valid = ModelTier(rawValue: s) != nil || s == "unlinked"
                    case .kinds: valid = WorkItemKind(rawValue: s) != nil || s == "unlinked"
                    case .resolutions: valid = ["open", "resolved", "none"].contains(s)
                    case .modelIDs: valid = true
                    }
                    guard valid else { throw invalid }
                    return s
                })
        }
        let result = try ReportService.query(q, history: history, warnings: warnings, now: asOf, calendar: calendar)
        let pageSize = args["pageSize"] as? Int ?? 50
        var normalized = args
        normalized.removeValue(forKey: "cursor")
        normalized["period"] = q.period.rawValue
        normalized["order"] = q.oldest ? "oldest" : "newest"
        for (key, values) in q.filters { normalized[key.rawValue] = values.sorted() }
        let data = try JSONSerialization.data(withJSONObject: normalized, options: [.sortedKeys])
        let prefix = snapshot.uuidString + Data(SHA256.hash(data: data)).base64EncodedString() + "."
        var offset = 0
        if let cursor = args.string("cursor") {
            guard cursor.hasPrefix(prefix), let i = Int(cursor.dropFirst(prefix.count)), i > 0,
                i < result.rows.count, i.isMultiple(of: pageSize)
            else { throw invalid }
            offset = i
        }
        let rows = result.rows.dropFirst(offset).prefix(pageSize)
        let iso = ISO8601DateFormatter()
        iso.timeZone = calendar.timeZone
        var response: Arguments = [
            "zone": calendar.timeZone.identifier, "asOf": iso.string(from: asOf),
            "coverage": iso.string(from: history.coverageStartedAt),
            "filters": normalized, "warnings": warnings, "total": result.rows.count, "completed": result.completed,
            "usageStops": result.stops, "questionsRaised": result.raised, "openQuestions": result.open,
            "rows": rows.map { row -> Arguments in
                let e = row.event
                var fields: Arguments = [
                    "id": e.id.uuidString, "at": iso.string(from: e.occurredAt), "title": e.title,
                    "project": e.task?.project ?? "Unlinked", "resolution": row.resolution, "reason": e.reason ?? "",
                ]
                fields["taskID"] = e.task?.id.uuidString
                fields["attemptID"] = e.attemptID?.uuidString
                fields["questionID"] = e.questionID?.uuidString
                if q.attention { fields["ageSeconds"] = max(0, Int(asOf.timeIntervalSince(e.occurredAt))) }
                fields["retryAt"] = e.retryAt.map(iso.string)
                for filter in ReportFilter.allCases { fields[filter.rawValue] = row.key(filter) }
                return fields
            },
        ]
        if offset + rows.count < result.rows.count { response["nextCursor"] = prefix + String(offset + rows.count) }
        return String(
            decoding: try JSONSerialization.data(withJSONObject: response, options: [.sortedKeys]), as: UTF8.self)
    }
}
