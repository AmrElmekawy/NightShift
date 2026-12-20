import Foundation

public enum ReportService {
    public static func rows(_ events: [ActivityEvent]) -> [ReportRow] {
        var closed = Set<UUID>()
        var links: [UUID: TaskSnapshot] = [:]
        var activeHolds: [UUID: UUID] = [:]
        for event in events {
            switch event.outcome {
            case .inputAnswered, .inputWithdrawn:
                if let id = event.questionID { closed.insert(id) }
            case .usageResolved, .completed:
                if let id = event.attemptID { closed.insert(id) }
            case .usageLinked:
                if let id = event.attemptID { links[id] = event.task }
            case .planningHeld, .planningReleased:
                if let id = event.task?.id { activeHolds[id] = event.outcome == .planningHeld ? event.id : nil }
            default: break
            }
        }
        var seen = Set<UUID>()
        return events.compactMap { event in
            guard seen.insert(event.id).inserted else { return nil }
            var e = event
            var resolution = "none"
            if let attempt = e.attemptID, e.task == nil { e.task = links[attempt] }
            if let key = e.questionID ?? e.attemptID,
                [
                    .inputRequested, .inputAnswered, .inputWithdrawn, .usageStopped, .usageLinked, .usageResolved,
                    .completed,
                ].contains(e.outcome)
            {
                resolution = closed.contains(key) ? "resolved" : "open"
            } else if e.outcome == .planningHeld, let task = e.task {
                resolution = activeHolds[task.id] == e.id ? "open" : "resolved"
            } else if e.outcome == .planningReleased {
                resolution = "resolved"
            }
            return ReportRow(event: e, resolution: resolution)
        }
    }

    public static func query(
        _ query: ReportQuery, history: ReportHistory, standalone: [ActivityEvent] = [],
        warnings: [String] = [], now: Date = Date(), calendar: Calendar = .current
    ) throws -> ReportSnapshot {
        let bounds = try query.bounds(now: now, calendar: calendar)
        let all = rows(history.events + standalone)
        func normalize(_ s: String) -> String {
            s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        }
        let search = normalize(query.text.trimmingCharacters(in: .whitespacesAndNewlines))
        let filters = query.filters.filter { !$0.value.isEmpty }
        var tasks = Set<UUID>()
        var attempts = Set<UUID>()
        var questions = Set<UUID>()
        var open = 0
        var matches: [ReportRow] = []
        for row in all {
            try Task.checkCancellation()
            let event = row.event
            let pending = event.outcome == .inputRequested && row.resolution == "open"
            if pending { open += 1 }
            if query.attention ? !pending : bounds?.contains(event.occurredAt) == false { continue }
            if let run = query.runID, run != event.runID { continue }
            guard filters.allSatisfy({ $0.value.contains(row.key($0.key)) }) else { continue }
            if !search.isEmpty
                && !normalize(event.title + " " + (event.task?.project ?? "Unlinked") + " " + event.outcome.label)
                    .contains(search)
            {
                continue
            }
            matches.append(row)
            if event.outcome == .completed, let id = event.task?.id { tasks.insert(id) }
            if event.outcome == .usageStopped, let id = event.attemptID { attempts.insert(id) }
            if event.outcome == .inputRequested, let id = event.questionID { questions.insert(id) }
        }
        matches.sort {
            let a = $0.event
            let b = $1.event
            return (a.occurredAt, a.sequence, a.id) < (b.occurredAt, b.sequence, b.id)
        }
        if !query.oldest && !query.attention { matches.reverse() }
        return ReportSnapshot(
            query: query, asOf: now, calendar: calendar, coverage: history.coverageStartedAt,
            warnings: warnings, rows: matches, completed: tasks.count, stops: attempts.count, raised: questions.count,
            open: open, undated: history.undated)
    }
}
