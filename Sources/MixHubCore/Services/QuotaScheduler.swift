import Foundation

/// Output of `QuotaScheduler` for a single queued work item.
public struct SchedulingDecision: Hashable, Sendable {
    public let workItemID: UUID
    public let providerID: UUID?
    public let reviewerProviderID: UUID?
    public let reason: String

    public init(
        workItemID: UUID,
        providerID: UUID?,
        reviewerProviderID: UUID? = nil,
        reason: String
    ) {
        self.workItemID = workItemID
        self.providerID = providerID
        self.reviewerProviderID = reviewerProviderID
        self.reason = reason
    }
}

/// Deterministic expiry-first scheduler that distributes Night Shift tasks across AI subscriptions.
public struct QuotaScheduler: Sendable {
    public init() {}

    /// Estimated quota weight per task tier during distribution planning.
    public static func estimatedCostPercent(for tier: ModelTier) -> Int {
        switch tier {
        case .high: 12
        case .mid: 8
        case .low: 4
        }
    }

    /// Computes optimal provider assignments for all queued Night Shift items.
    public func distribute(
        items: [WorkItem],
        providers: [AIProvider],
        projects: [Project],
        plan: NightShiftPlan,
        now: Date = Date()
    ) -> [UUID: SchedulingDecision] {
        let projectByID = Dictionary(uniqueKeysWithValues: projects.map { ($0.id, $0) })

        // Track remaining spendable budget per provider for this Night Shift session.
        var remainingBudget: [UUID: Int] = [:]
        var assignedCounts: [UUID: Int] = [:]

        for provider in providers {
            assignedCounts[provider.id] = 0
            if provider.isAvailableForScheduling(at: now) {
                if provider.quota.isUnlimited {
                    remainingBudget[provider.id] = Int.max
                } else {
                    let spendable = provider.quota.spendablePercent(
                        safetyReservePercent: provider.safetyReservePercent
                    )
                    let capped = min(spendable, plan.maxSessionBudgetPercent)
                    remainingBudget[provider.id] = max(0, capped)
                }
            } else {
                remainingBudget[provider.id] = 0
            }
        }

        let orderedItems = items
            .filter { $0.status == .queuedForNightShift }
            .sorted {
                if $0.priority != $1.priority { return $0.priority < $1.priority }
                return $0.createdAt < $1.createdAt
            }

        var decisions: [UUID: SchedulingDecision] = [:]

        for item in orderedItems {
            let cost = Self.estimatedCostPercent(for: item.tier)
            let eligible = providers.filter { provider in
                guard provider.isAvailableForScheduling(at: now) else { return false }
                guard provider.supports(item.tier) else { return false }
                let budget = remainingBudget[provider.id] ?? 0
                return provider.quota.isUnlimited || budget >= cost
            }

            let projectPreferredID = item.projectID.flatMap { projectByID[$0]?.preferredProviderID }
            var selected: AIProvider?
            var reason: String = ""

            if let preferredID = projectPreferredID {
                if let preferred = eligible.first(where: { $0.id == preferredID }) {
                    selected = preferred
                    reason = "Project preferred (\(preferred.displayName)) • \(preferred.wasteUrgency(at: now).label)"
                } else if !plan.autoFailoverEnabled {
                    decisions[item.id] = SchedulingDecision(
                        workItemID: item.id,
                        providerID: nil,
                        reviewerProviderID: nil,
                        reason: "Preferred provider unavailable (auto-failover off)"
                    )
                    continue
                }
            }

            if selected == nil {
                let ranked = rankCandidates(
                    eligible,
                    for: item.tier,
                    assignedCounts: assignedCounts,
                    remainingBudget: remainingBudget,
                    now: now
                )
                if let best = ranked.first {
                    selected = best
                    let urgencyLabel = best.wasteUrgency(at: now).label
                    if projectPreferredID != nil {
                        reason = "Failover → \(best.displayName) (\(urgencyLabel))"
                    } else if best.quota.isUnlimited {
                        reason = "\(best.displayName) • Free tier offloads \(item.tier.label) work"
                    } else {
                        reason = "\(best.displayName) • \(urgencyLabel) (\(best.quota.remainingPercent)% left)"
                    }
                }
            }

            guard let chosen = selected else {
                decisions[item.id] = SchedulingDecision(
                    workItemID: item.id,
                    providerID: nil,
                    reviewerProviderID: nil,
                    reason: "No eligible \(item.tier.label)-tier provider above safety reserve"
                )
                continue
            }

            // Deduct simulated session budget.
            assignedCounts[chosen.id, default: 0] += 1
            if !chosen.quota.isUnlimited {
                remainingBudget[chosen.id] = max(0, (remainingBudget[chosen.id] ?? 0) - cost)
            }

            // Optional cross-model reviewer from a different eligible provider.
            var reviewerID: UUID?
            if plan.crossModelReviewEnabled {
                let reviewers = providers.filter { candidate in
                    candidate.id != chosen.id &&
                    candidate.isAvailableForScheduling(at: now) &&
                    (candidate.supports(.high) || candidate.supports(.mid))
                }
                let rankedReviewers = rankCandidates(
                    reviewers,
                    for: .mid,
                    assignedCounts: assignedCounts,
                    remainingBudget: remainingBudget,
                    now: now
                )
                reviewerID = rankedReviewers.first?.id
            }

            decisions[item.id] = SchedulingDecision(
                workItemID: item.id,
                providerID: chosen.id,
                reviewerProviderID: reviewerID,
                reason: reason
            )
        }

        return decisions
    }

    private func rankCandidates(
        _ candidates: [AIProvider],
        for tier: ModelTier,
        assignedCounts: [UUID: Int],
        remainingBudget: [UUID: Int],
        now: Date
    ) -> [AIProvider] {
        candidates.sorted { lhs, rhs in
            let lhsScore = effectiveScore(for: lhs, tier: tier, now: now)
            let rhsScore = effectiveScore(for: rhs, tier: tier, now: now)
            if lhsScore != rhsScore {
                return lhsScore > rhsScore
            }

            let lhsCount = assignedCounts[lhs.id] ?? 0
            let rhsCount = assignedCounts[rhs.id] ?? 0
            if lhsCount != rhsCount {
                return lhsCount < rhsCount
            }

            let lhsBudget = remainingBudget[lhs.id] ?? 0
            let rhsBudget = remainingBudget[rhs.id] ?? 0
            if lhsBudget != rhsBudget {
                return lhsBudget > rhsBudget
            }

            let lhsReset = lhs.quota.resetAt ?? .distantFuture
            let rhsReset = rhs.quota.resetAt ?? .distantFuture
            return lhsReset < rhsReset
        }
    }

    private func effectiveScore(for provider: AIProvider, tier: ModelTier, now: Date) -> Int {
        let urgency = provider.wasteUrgency(at: now)
        // For Low-tier chores, prefer free unlimited models unless a paid subscription is critically expiring.
        if tier == .low && urgency == .unlimited {
            return 4 // beats .medium/.low paid urgency, yields only to .critical (5)
        }
        return urgency.priorityScore
    }
}
