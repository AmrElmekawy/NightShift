import Foundation
import Testing

@testable import MixHubCore

@Suite struct ReportToolTests {
    @Test func providerSignals() {
        for provider in [AIProviderKind.claude, .codex] {
            for (code, expected) in [
                ("usage_limit_reached", AgentFailure.exhausted), ("rate_limit_error", .throttled),
                ("authentication_error", .authentication), ("timeout", .timeout), ("429", .unknown),
                ("limit", .unknown),
            ] {
                let signal = Data("{\"error\":{\"code\":\"\(code)\"}}".utf8)
                #expect(AgentFailure.classify(signal, provider: provider) == expected)
            }
            #expect(
                AgentFailure.classify(Data("Check your login and usage limits".utf8), provider: provider) == .unknown)
            let payload = Data(#"{"error":{"type":"usage_limit_reached","resets_at":1800000000}}"#.utf8)
            #expect(AgentFailure.resetTime(payload, provider: provider) == Date(timeIntervalSince1970: 1_800_000_000))
            let cancel = AgentFailure.cancelled.event(id: UUID(), provider: provider, requestedModel: "Requested")
            #expect(cancel.model == nil && cancel.outcome == .cancelled && cancel.retryAt == nil)
        }
    }

    @Test func exportAndTool() throws {
        var state = ReportFixture().state
        state.history.events[0].note = "PRIVATE_NOTE"
        state.history.events[0].task?.title = "  =SUM(1,2) \"X\""
        state.history.events[1].task?.title = "/Users/private/path"
        state.history.events[2].task?.title = "token=example"
        var q = ReportQuery()
        q.period = .all
        let report = try ReportService.query(q, history: state.history)
        let csv = ReportExporter.render(report, format: .csv)
        let md = ReportExporter.render(report, format: .md)
        try ReportExporter.write(report, format: .csv, to: nil)
        #expect(csv.contains("'  =SUM(1,2) \"\"X\"\""))
        #expect(csv.components(separatedBy: "\r\n").count == 10)
        var session = try JSONDecoder().decode(
            AgentSession.self, from: JSONEncoder().encode(AgentSession(state: state)))
        let tool = try #require(AgentTool.catalog.first { $0.name == "activity_report" })
        #expect((tool.schema["annotations"] as? Arguments)?["readOnlyHint"] as? Bool == true)
        var args: Arguments = ["period": "all", "pageSize": 2]
        var ids: [String] = []
        var raw = ""
        repeat {
            let json = try session.call("activity_report", args)
            raw += json
            let page = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? Arguments)
            #expect(
                page["completed"] as? Int == 3 && page["usageStops"] as? Int == 2 && page["openQuestions"] as? Int == 2)
            let rows = try #require(page["rows"] as? [Arguments])
            ids += rows.compactMap { $0.string("id") }
            args["cursor"] = page["nextCursor"]
            if let cursor = page["nextCursor"] {
                #expect(throws: AgentError.self) {
                    try session.call("activity_report", ["period": "today", "cursor": cursor])
                }
                var new = AgentSession(state: state)
                #expect(throws: AgentError.self) { try new.call("activity_report", args) }
            }
        } while args["cursor"] != nil
        #expect(ids == report.rows.map { $0.id.uuidString })
        #expect(ids.allSatisfy { csv.contains($0) && md.contains($0) })
        for output in [csv, md, raw] {
            #expect(
                !output.contains("PRIVATE_") && !output.contains("/Users/private") && !output.contains("token=example"))
        }
        for invalid: Arguments in [
            ["period": "unknown"], ["from": "2026-12-19"],
            ["period": "custom", "from": "2026-02-30", "through": "2026-12-19"], ["pageSize": 101], ["wrong": true],
            ["view": "attention", "period": "today"], ["outcomes": ["invalid"]],
        ] {
            #expect(throws: AgentError.self) { try session.call("activity_report", invalid) }
        }
        #expect(session.changes.isEmpty)
    }
}

extension ReportToolTests {
    @Test func structuredSignalsFromIsolatedClients() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let executable = dir.appendingPathComponent("simulated-client")
        let script = #"""
            #!/bin/sh
            cat >/dev/null
            payload='{"is_error":true,"error":{"type":"usage_limit_reached","resets_at":1800000000}}'
            if [ "$1" = "-p" ]; then echo "$payload"; else echo "$payload" >&2; fi
            exit 1
            """#
        try script.write(to: executable, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
        for provider in [AIProviderKind.claude, .codex] {
            do {
                _ = try await LocalAgentClient().run(
                    "test", kind: provider, state: ReportFixture().state, folder: nil, cli: executable,
                    server: executable)
                Issue.record("Unexpected success")
            } catch let error as AgentError {
                #expect(error.failure == .exhausted)
                #expect(error.retryAt == Date(timeIntervalSince1970: 1_800_000_000))
            }
        }
    }

    @Test func reportAfterRelaunch() throws {
        let fixture = ReportFixture()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let repository = JSONStateRepository(fileURL: dir.appendingPathComponent("state.json"))
        try repository.save(fixture.state)
        let state = try #require(try repository.load())
        var session = AgentSession(state: state)
        for period in [ReportPeriod.last7, .yesterday, .today, .all] {
            var query = ReportQuery()
            query.period = period
            let loaded = try ReportService.query(
                query, history: state.history, now: fixture.now, calendar: fixture.calendar)
            let expected = try fixture.run(period)
            #expect(loaded.rows.map(\.event.title) == expected.rows.map(\.event.title))
            #expect(loaded.open == 2)
        }
        let args: Arguments = [
            "period": "all", "projectIDs": [fixture.delivery.id.uuidString], "providerIDs": ["codex"],
            "outcomes": ["usageStopped"],
        ]
        let reply = try session.call("activity_report", args)
        let id = state.history.events[4].id.uuidString
        #expect(reply.contains(id))
        var query = ReportQuery()
        query.period = .all
        query.filters = [
            .projectIDs: [fixture.delivery.id.uuidString], .providerIDs: ["codex"], .outcomes: ["usageStopped"],
        ]
        let report = try ReportService.query(query, history: state.history)
        #expect(report.rows.count == 1 && report.stops == 1)
        for format in [ReportExporter.Format.csv, .md] {
            let path = dir.appendingPathComponent("activity." + format.rawValue)
            try ReportExporter.write(report, format: format, to: path)
            #expect(try String(contentsOf: path, encoding: .utf8).contains(id))
            #expect(throws: (any Error).self) { try ReportExporter.write(report, format: format, to: dir) }
        }
        let attention = try session.call("activity_report", ["view": "attention"])
        #expect(attention.contains("Invoice template") && !attention.contains("PRIVATE_QUESTION"))
    }
}
