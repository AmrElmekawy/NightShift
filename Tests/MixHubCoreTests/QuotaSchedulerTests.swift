import Foundation
import Testing
@testable import MixHubCore

@Suite("QuotaScheduler & WasteUrgency")
struct QuotaSchedulerTests {
    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)

    @Test("Waste urgency marks soon-expiring quota as critical and at-reserve as reserved")
    func wasteUrgencyCalculation() {
        let critical = QuotaSnapshot(
            remainingPercent: 60,
            resetAt: fixedNow.addingTimeInterval(6 * 3600),
            isUnlimited: false
        )
        #expect(critical.wasteUrgency(safetyReservePercent: 20, now: fixedNow) == .critical)

        let reserved = QuotaSnapshot(
            remainingPercent: 20,
            resetAt: fixedNow.addingTimeInterval(4 * 3600),
            isUnlimited: false
        )
        #expect(reserved.wasteUrgency(safetyReservePercent: 20, now: fixedNow) == .reserved)

        let unlimited = QuotaSnapshot(
            remainingPercent: 100,
            resetAt: nil,
            isUnlimited: true
        )
        #expect(unlimited.wasteUrgency(safetyReservePercent: 0, now: fixedNow) == .unlimited)
    }

    @Test("High-tier task picks soonest-expiring High provider first")
    func expiryFirstHighTierRouting() {
        let claude = AIProvider(
            kind: .claude,
            planLabel: "Weekly",
            supportedTiers: [.high, .mid],
            quota: QuotaSnapshot(remainingPercent: 70, resetAt: fixedNow.addingTimeInterval(8 * 3600)),
            safetyReservePercent: 20
        )
        let codex = AIProvider(
            kind: .codex,
            planLabel: "Weekly",
            supportedTiers: [.high, .mid],
            quota: QuotaSnapshot(remainingPercent: 80, resetAt: fixedNow.addingTimeInterval(5 * 24 * 3600)),
            safetyReservePercent: 20
        )
        let task = WorkItem(
            title: "Complex architecture refactor",
            tier: .high,
            status: .queuedForNightShift,
            priority: 1,
            createdAt: fixedNow
        )

        let decisions = QuotaScheduler().distribute(
            items: [task],
            providers: [codex, claude],
            projects: [],
            plan: NightShiftPlan(crossModelReviewEnabled: true),
            now: fixedNow
        )

        let decision = decisions[task.id]
        #expect(decision?.providerID == claude.id)
        #expect(decision?.reviewerProviderID == codex.id)
    }

    @Test("Auto-failover reroutes when preferred provider is cooling down or at reserve")
    func failoverWhenPreferredUnavailable() {
        let claude = AIProvider(
            kind: .claude,
            planLabel: "Weekly",
            supportedTiers: [.high, .mid],
            quota: QuotaSnapshot(
                remainingPercent: 60,
                resetAt: fixedNow.addingTimeInterval(10 * 3600),
                cooldownUntil: fixedNow.addingTimeInterval(2 * 3600)
            ),
            safetyReservePercent: 20
        )
        let gemini = AIProvider(
            kind: .gemini,
            planLabel: "AI Pro",
            supportedTiers: [.high, .mid, .low],
            quota: QuotaSnapshot(remainingPercent: 60, resetAt: fixedNow.addingTimeInterval(16 * 3600)),
            safetyReservePercent: 15
        )
        let project = Project(
            name: "MixHub",
            defaultTier: .high,
            preferredProviderID: claude.id
        )
        let task = WorkItem(
            projectID: project.id,
            title: "Build failover engine",
            tier: .high,
            status: .queuedForNightShift,
            priority: 1,
            createdAt: fixedNow
        )

        let decisions = QuotaScheduler().distribute(
            items: [task],
            providers: [claude, gemini],
            projects: [project],
            plan: NightShiftPlan(autoFailoverEnabled: true),
            now: fixedNow
        )

        #expect(decisions[task.id]?.providerID == gemini.id)
        #expect(decisions[task.id]?.reason.contains("Failover") == true)
    }

    @Test("Tasks remain unassigned rather than violating safety reserve")
    func neverViolatesSafetyReserve() {
        let claude = AIProvider(
            kind: .claude,
            planLabel: "Weekly",
            supportedTiers: [.high],
            quota: QuotaSnapshot(remainingPercent: 20, resetAt: fixedNow.addingTimeInterval(5 * 3600)),
            safetyReservePercent: 20
        )
        let openCode = AIProvider(
            kind: .opencode,
            planLabel: "Free",
            supportedTiers: [.low],
            quota: QuotaSnapshot(remainingPercent: 100, resetAt: nil, isUnlimited: true),
            safetyReservePercent: 0
        )
        let highTask = WorkItem(
            title: "Hard distributed lock bug",
            tier: .high,
            status: .queuedForNightShift,
            createdAt: fixedNow
        )

        let decisions = QuotaScheduler().distribute(
            items: [highTask],
            providers: [claude, openCode],
            projects: [],
            plan: NightShiftPlan(),
            now: fixedNow
        )

        #expect(decisions[highTask.id]?.providerID == nil)
    }

    @Test("Low-tier tasks offload to free unlimited provider when paid providers are not critically expiring")
    func lowTierOffloadsToFreeProvider() {
        let codex = AIProvider(
            kind: .codex,
            planLabel: "Weekly",
            supportedTiers: [.high, .mid, .low],
            quota: QuotaSnapshot(remainingPercent: 75, resetAt: fixedNow.addingTimeInterval(4 * 24 * 3600)),
            safetyReservePercent: 20
        )
        let openCode = AIProvider(
            kind: .opencode,
            planLabel: "Free",
            supportedTiers: [.low, .mid],
            quota: QuotaSnapshot(remainingPercent: 100, resetAt: nil, isUnlimited: true),
            safetyReservePercent: 0
        )
        let lintTask = WorkItem(
            title: "Add unit tests and fix lint warnings",
            tier: .low,
            status: .queuedForNightShift,
            createdAt: fixedNow
        )

        let decisions = QuotaScheduler().distribute(
            items: [lintTask],
            providers: [codex, openCode],
            projects: [],
            plan: NightShiftPlan(),
            now: fixedNow
        )

        #expect(decisions[lintTask.id]?.providerID == openCode.id)
    }
}
