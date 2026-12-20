import Foundation

public enum ReportExporter {
    public enum Format: String, Sendable { case csv, md }

    static func safe(_ text: String) -> String {
        // A single unsafe component redacts the entire free-text field.
        if text.range(
            of: #"(?i)(?:[/\\]|https?:|bearer\s|sk-|ghp_|github_pat_|(?:api[_-]?key|password|token|secret)\s*[:=])"#,
            options: .regularExpression) != nil
        {
            return "[redacted]"
        }
        return text
    }

    static func publicEvent(_ original: ActivityEvent) -> ActivityEvent {
        var e = original
        e.note = nil
        if let reason = e.reason, e.actor != .planner { e.reason = safe(reason) }
        e.requestedModel = nil
        e.model = e.model.map(safe)
        if var task = e.task {
            task.title = safe(task.title)
            task.project = safe(task.project)
            task.plannedModel = nil
            e.task = task
        }
        return e
    }

    public static func render(_ snapshot: ReportSnapshot, format: Format) -> String {
        let iso = ISO8601DateFormatter()
        iso.timeZone = snapshot.calendar.timeZone
        let headers = [
            "Event ID", "Local timestamp", "Project", "Task ID", "Task", "Outcome", "Reason", "Actor", "Provider",
            "Model", "Attempt ID", "Question ID", "Resolution", "Retry at", "Reference",
        ]
        func csv(_ s: String) -> String {
            let first = s.trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters)).first
            let prefix = first.map { "=+-@".contains($0) } == true ? "'" : ""
            return "\"" + prefix + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        func md(_ s: String) -> String {
            s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "|", with: "\\|")
                .replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: "[", with: "\\[")
                .components(separatedBy: .newlines).joined(separator: " ")
        }
        func line(_ values: [String]) -> String {
            format == .csv
                ? values.map(csv).joined(separator: ",") : "| " + values.map(md).joined(separator: " | ") + " |"
        }
        var lines = [line(headers)]
        if format == .md {
            let range =
                (try? snapshot.query.bounds(now: snapshot.asOf, calendar: snapshot.calendar)).map {
                    " · \(iso.string(from: $0.lowerBound)) through \(iso.string(from: $0.upperBound.addingTimeInterval(-1)))"
                } ?? ""
            lines.insert(
                """
                # MixHub activity

                \(snapshot.query.period.label)\(range) · \(snapshot.calendar.timeZone.identifier) · Coverage from \(iso.string(from: snapshot.coverage))

                \(snapshot.rows.count) events · \(snapshot.completed) tasks completed · \(snapshot.stops) usage stops · \(snapshot.raised) questions raised
                \(snapshot.warnings.joined(separator: " "))

                """, at: 0)
            lines.append(line(Array(repeating: "---", count: headers.count)))
        }
        for row in snapshot.rows {
            let e = publicEvent(row.event)
            let values = [
                e.id.uuidString, iso.string(from: e.occurredAt), e.task?.project ?? "Unlinked",
                e.task?.id.uuidString ?? "", e.title,
                e.outcome.label, e.reason ?? "", e.actor.label, e.provider?.defaultName ?? "Unknown",
                e.model ?? "Unknown",
                e.attemptID?.uuidString ?? "", e.questionID?.uuidString ?? "", row.resolution,
                e.retryAt.map(iso.string) ?? "", "",
            ]
            lines.append(line(values))
        }
        return lines.joined(separator: format == .csv ? "\r\n" : "\n") + "\n"
    }

    public static func write(_ snapshot: ReportSnapshot, format: Format, to url: URL?) throws {
        guard let url else { return }
        try Data(render(snapshot, format: format).utf8).write(to: url, options: .atomic)
    }
}
