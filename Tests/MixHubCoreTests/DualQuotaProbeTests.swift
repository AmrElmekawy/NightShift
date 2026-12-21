import Foundation
import Testing
@testable import MixHubCore

@Suite("Dual 5-Hour & Weekly Quotas + Live Codex Probe")
struct DualQuotaProbeTests {
    private let fixedNow = Date(timeIntervalSince1970: 1_797_793_000)

    @Test("Exhausted 5-hour window blocks scheduling even when weekly quota is high, then unlocks after reset")
    func fiveHourExhaustionBlocksAndRecovers() {
        let resetInTwoHours = fixedNow.addingTimeInterval(2 * 3600)
        let codex = AIProvider(
            kind: .codex,
            planLabel: "Plus",
            supportedTiers: [.high, .mid],
            quota: QuotaSnapshot(
                remainingPercent: 84,
                resetAt: fixedNow.addingTimeInterval(6 * 24 * 3600),
                sessionWindow: QuotaWindow(
                    remainingPercent: 0,
                    windowDurationMinutes: 300,
                    resetAt: resetInTwoHours
                ),
                source: .liveProbe,
                updatedAt: fixedNow
            ),
            safetyReservePercent: 20
        )

        #expect(codex.quota.isSessionExhausted(at: fixedNow))
        #expect(codex.wasteUrgency(at: fixedNow) == .sessionLimited)
        #expect(codex.isAvailableForScheduling(at: fixedNow) == false)

        // After the 5-hour window resets, Codex becomes schedulable again automatically.
        let afterReset = resetInTwoHours.addingTimeInterval(60)
        #expect(codex.quota.isSessionExhausted(at: afterReset) == false)
        #expect(codex.isAvailableForScheduling(at: afterReset) == true)
    }

    @Test("QuotaScheduler automatically fails over when preferred provider hits 5-hour limit")
    func schedulerFailsOverOnFiveHourLimit() {
        var state = SeedData.makeStarterState(now: fixedNow)
        let engine = HubWorkspaceEngine()
        let codexID = state.providers.first { $0.kind == .codex }!.id

        engine.setProviderSessionRemaining(in: &state, providerID: codexID, percent: 0, now: fixedNow)
        let project = engine.addProject(
            to: &state,
            name: "Codex Pinned Project",
            defaultTier: .high,
            preferredProviderID: codexID,
            now: fixedNow
        )!
        let task = engine.addWorkItem(
            to: &state,
            title: "Build live probe",
            projectID: project.id,
            tier: .high,
            queueForNightShift: true,
            priority: 1,
            now: fixedNow
        )!

        _ = engine.distributeNightShift(in: &state, now: fixedNow)
        let routed = state.workItems.first { $0.id == task.id }!
        #expect(routed.assignedProviderID != nil)
        #expect(routed.assignedProviderID != codexID)
    }

    @Test("CodexQuotaProbe parses codex app-server primary (5h) and secondary (weekly) limits")
    func parsesCodexAppServerRateLimits() throws {
        let json = """
        {"id":2,"result":{"rateLimits":{"limitId":"codex","primary":{"usedPercent":100,"windowDurationMins":300,"resetsAt":1797801960},"secondary":{"usedPercent":16,"windowDurationMins":10080,"resetsAt":1798388760}}}}
        """
        let snapshot = try CodexQuotaProbe.parseRateLimitsResponse(Data(json.utf8), now: fixedNow)

        #expect(snapshot.source == .liveProbe)
        #expect(snapshot.remainingPercent == 84)
        #expect(snapshot.resetAt == Date(timeIntervalSince1970: 1_798_388_760))
        #expect(snapshot.sessionWindow?.remainingPercent == 0)
        #expect(snapshot.sessionWindow?.windowDurationMinutes == 300)
        #expect(snapshot.sessionWindow?.resetAt == Date(timeIntervalSince1970: 1_797_801_960))
        #expect(snapshot.isSessionExhausted(at: fixedNow))
        #expect(snapshot.wasteUrgency(safetyReservePercent: 20, now: fixedNow) == .sessionLimited)
    }

    @Test("Backward compatibility: QuotaSnapshot JSON without sessionWindow decodes cleanly")
    func legacyQuotaSnapshotDecodes() throws {
        let legacyJSON = """
        {"remainingPercent":65,"isUnlimited":false,"source":"estimated","updatedAt":"2026-12-20T18:00:00Z"}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(QuotaSnapshot.self, from: Data(legacyJSON.utf8))
        #expect(decoded.remainingPercent == 65)
        #expect(decoded.sessionWindow == nil)
        #expect(decoded.isSessionExhausted() == false)
    }
}
