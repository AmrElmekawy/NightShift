import Foundation
import Testing

@testable import MixHubCore

@Suite struct ReportQueryTests {
    let f = ReportFixture()

    @Test func cairoTotals() throws {
        func counts(_ r: ReportSnapshot) -> [Int] { [r.rows.count, r.completed, r.stops, r.raised, r.open] }
        #expect(try counts(f.run(.last7)) == [8, 3, 2, 1, 2])
        #expect(try counts(f.run(.yesterday)) == [4, 1, 1, 1, 2])
        #expect(try counts(f.run(.today)) == [4, 2, 1, 0, 2])
        #expect(try counts(f.run(.yesterday, [.projectIDs: [f.delivery.id.uuidString]])) == [2, 0, 1, 1, 2])
        let codex = try f.run(.last7, [.outcomes: ["usageStopped"], .providerIDs: ["codex"]])
        #expect(counts(codex) == [1, 0, 1, 0, 2])
        #expect(codex.rows.first?.resolution == "resolved")
        #expect(try counts(f.run(.all)) == [9, 3, 2, 2, 2])
        #expect(try f.run(.last30).rows.count == 9)
        #expect(try f.run(.thisWeek).rows.count == 4)
        var q = ReportQuery()
        q.attention = true
        let r = try ReportService.query(q, history: f.state.history, now: f.now, calendar: f.calendar)
        #expect(r.rows.map(\.event.title) == ["Invoice template", "Pickup radius"])
        q.attention = false
        q.text = "  MÁP "
        q.filters = [
            .actors: ["cli", "manual"], .kinds: ["task"], .tiers: ["mid"], .sources: ["local"],
            .resolutions: ["resolved"], .modelIDs: ["unknown"],
        ]
        q.oldest = true
        let sorted = try ReportService.query(q, history: f.state.history, now: f.now, calendar: f.calendar)
        #expect(sorted.rows.map(\.event.outcome) == [.usageStopped, .completed])
    }

    @Test func boundaries() throws {
        var q = ReportQuery()
        q.period = .custom
        q.from = f.date(19, 23)
        q.through = f.date(19, 4)
        let range = try #require(try q.bounds(now: f.now, calendar: f.calendar))
        #expect(range.contains(f.date(19)))
        #expect(!range.contains(f.date(19).addingTimeInterval(-1)))
        #expect(range.contains(f.date(20).addingTimeInterval(-1)))
        #expect(!range.contains(f.date(20)))
        q.through = f.date(18)
        #expect(throws: AgentError.self) { try q.bounds(now: f.now, calendar: f.calendar) }
        var cal = f.calendar
        cal.timeZone = TimeZone(identifier: "America/New_York")!
        q.period = .today
        for (month, day, hours) in [(3, 8, 23), (11, 1, 25)] {
            let date = cal.date(from: DateComponents(year: 2026, month: month, day: day))!
            let bounds = try #require(try q.bounds(now: date, calendar: cal))
            #expect(bounds.upperBound.timeIntervalSince(bounds.lowerBound) == Double(hours * 3600))
        }
        #expect(try ReportService.query(q, history: f.state.history, now: f.now, calendar: cal).completed == 1)
        q.period = .yesterday
        #expect(try q.bounds(now: f.date(32), calendar: f.calendar)?.lowerBound == f.date(31))
    }

    @Test func performance10000() async throws {
        let seed = f.state.history.events[1]
        var h = ReportHistory()
        for i in 0..<10000 {
            h.append(
                ActivityEvent(.completed, actor: .manual, at: f.now.addingTimeInterval(-Double(i)), task: seed.task))
        }
        var timings: [Double] = []
        for i in 0...30 {
            var q = ReportQuery()
            q.text = i.isMultiple(of: 2) ? "checkout" : "store"
            q.oldest = i.isMultiple(of: 2)
            let start = ContinuousClock.now
            let result = try ReportService.query(q, history: h, now: f.now, calendar: f.calendar)
            let elapsed = start.duration(to: .now).components
            #expect(result.rows.count == 10000 && result.completed == 1)
            if i > 0 { timings.append(Double(elapsed.seconds) * 1000 + Double(elapsed.attoseconds) / 1e15) }
        }
        let p95 = timings.sorted()[28]
        print("Reports 10000 events P95 \(p95) ms")
        #if !DEBUG
            #expect(p95 < 200)
        #endif
        let history = h
        let stale = Task.detached { try ReportService.query(ReportQuery(), history: history) }
        stale.cancel()
        do {
            _ = try await stale.value
            Issue.record("Cancelled query published")
        } catch is CancellationError {}
    }
}
