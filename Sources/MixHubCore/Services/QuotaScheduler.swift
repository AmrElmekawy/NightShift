import Foundation

/// Output of `QuotaScheduler` for a single queued work item.
public struct SchedulingDecision: Hashable, Sendable {
    public let workItemID: UUID
    public let providerID: UUID?
    public let modelID: String?
    public let modelName: String?
    public let reviewerProviderID: UUID?
    public let reviewerModelName: String?
    public let holds: [AIProviderKind: PlanningHold]?
    public let reason: String

    public init(
        workItemID: UUID,
        providerID: UUID?,
        modelID: String? = nil,
        modelName: String? = nil,
        reviewerProviderID: UUID? = nil,
        reviewerModelName: String? = nil,
        holds: [AIProviderKind: PlanningHold]? = nil,
        reason: String
    ) {
        self.workItemID = workItemID
        self.providerID = providerID
        self.modelID = modelID
        self.modelName = modelName
        self.reviewerProviderID = reviewerProviderID
        self.reviewerModelName = reviewerModelName
        self.holds = holds
        self.reason = reason
    }
}

/// Deterministic expiry-first scheduler that distributes Night Shift tasks across AI subscriptions
/// and resolves the concrete model (e.g. Claude Opus, Gemini Neon, GPT-5) for every task.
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

    /// Computes optimal provider + concrete model assignments for all queued Night Shift items.
    public func distribute(
        items: [WorkItem],
        providers: [AIProvider],
        projects: [Project],
        plan: NightShiftPlan,
        now: Date = Date()
    ) -> [UUID: SchedulingDecision] {
        let projectByID = Dictionary(uniqueKeysWithValues: projects.map { ($0.id, $0) })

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
            let project = item.projectID.flatMap { projectByID[$0] }
            let projectPreferredProviderID = project?.preferredProviderID
            let projectPreferredModelID = project?.preferredModelID

            func held(failoverOff: Bool) -> SchedulingDecision {
                var holds: [AIProviderKind: PlanningHold] = [:]
                for p in providers {
                    let spendable = p.quota.spendablePercent(safetyReservePercent: p.safetyReservePercent)
                    let reason: PlanningHold
                    if failoverOff && p.id != projectPreferredProviderID { reason = .failover }
                    else if !p.isEnabled { reason = .disabled }
                    else if p.quota.isCoolingDown(at: now) || p.quota.isSessionExhausted(at: now) { reason = .cooldown }
                    else if spendable == 0 { reason = .reserve }
                    else if !p.quota.isUnlimited && spendable < cost { reason = .capacity }
                    else if !p.quota.isUnlimited && (remainingBudget[p.id] ?? 0) < cost { reason = .budget }
                    else if p.enabledModels.isEmpty { reason = .model }
                    else { reason = .tier }
                    holds[p.kind] = reason
                }
                let summary = holds.map { "\($0.key.defaultName) · \($0.value.rawValue)" }.sorted()
                return SchedulingDecision(workItemID: item.id, providerID: nil, holds: holds,
                    reason: summary.isEmpty ? "No providers configured" : summary.joined(separator: "  /  "))
            }
            let eligible = providers.filter { provider in
                guard !provider.enabledModels.isEmpty else { return false }
                guard provider.isAvailableForScheduling(at: now) else { return false }
                let budget = remainingBudget[provider.id] ?? 0
                guard provider.quota.isUnlimited || budget >= cost else { return false }

                // If the user explicitly pinned a model belonging to this provider, allow it even if tier differs.
                if let pinnedModelID = projectPreferredModelID,
                   let pinnedModel = provider.model(for: pinnedModelID),
                   pinnedModel.isEnabled,
                   (projectPreferredProviderID == nil || projectPreferredProviderID == provider.id) {
                    return true
                }
                return provider.supports(item.tier)
            }

            var selectedProvider: AIProvider?
            var selectedModel: AIModel?
            var reason: String = ""

            // 1. Check explicit project preferred provider and/or pinned model first.
            if let preferredID = projectPreferredProviderID {
                if let preferred = eligible.first(where: { $0.id == preferredID }) {
                    let resolved = resolveModel(on: preferred, pinnedModelID: projectPreferredModelID, tier: item.tier)
                    selectedProvider = preferred
                    selectedModel = resolved
                    let modelLabel = resolved?.displayName ?? preferred.displayName
                    reason = "Project preferred (\(modelLabel)) • \(preferred.wasteUrgency(at: now).label)"
                } else if !plan.autoFailoverEnabled {
                    decisions[item.id] = held(failoverOff: true)
                    continue
                }
            } else if let pinnedModelID = projectPreferredModelID {
                // User pinned a specific model without setting preferredProviderID explicitly.
                if let owner = eligible.first(where: { $0.model(for: pinnedModelID)?.isEnabled == true }),
                   let pinned = owner.model(for: pinnedModelID) {
                    selectedProvider = owner
                    selectedModel = pinned
                    reason = "Project pinned model (\(pinned.displayName)) • \(owner.wasteUrgency(at: now).label)"
                }
            }

            // 2. Otherwise rank eligible providers expiry-first.
            if selectedProvider == nil {
                let ranked = rankCandidates(
                    eligible,
                    for: item.tier,
                    assignedCounts: assignedCounts,
                    remainingBudget: remainingBudget,
                    now: now
                )
                if let best = ranked.first {
                    let resolved = best.defaultModel(for: item.tier)
                    selectedProvider = best
                    selectedModel = resolved
                    let urgencyLabel = best.wasteUrgency(at: now).label
                    let label = resolved?.displayName ?? best.displayName
                    if projectPreferredProviderID != nil || projectPreferredModelID != nil {
                        reason = "Failover → \(label) (\(urgencyLabel))"
                    } else if best.quota.isUnlimited {
                        reason = "\(label) • Free tier offloads \(item.tier.label) work"
                    } else {
                        reason = "\(label) • \(urgencyLabel) (\(best.quota.remainingPercent)% left)"
                    }
                }
            }

            guard let chosen = selectedProvider else {
                decisions[item.id] = held(failoverOff: false)
                continue
            }

            assignedCounts[chosen.id, default: 0] += 1
            if !chosen.quota.isUnlimited {
                remainingBudget[chosen.id] = max(0, (remainingBudget[chosen.id] ?? 0) - cost)
            }

            var reviewerID: UUID?
            var reviewerModelName: String?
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
                if let reviewer = rankedReviewers.first {
                    reviewerID = reviewer.id
                    reviewerModelName = reviewer.defaultModel(for: .high)?.displayName
                        ?? reviewer.defaultModel(for: .mid)?.displayName
                }
            }

            decisions[item.id] = SchedulingDecision(
                workItemID: item.id,
                providerID: chosen.id,
                modelID: selectedModel?.id,
                modelName: selectedModel?.displayName,
                reviewerProviderID: reviewerID,
                reviewerModelName: reviewerModelName,
                reason: reason
            )
        }

        return decisions
    }

    private func resolveModel(
        on provider: AIProvider,
        pinnedModelID: String?,
        tier: ModelTier
    ) -> AIModel? {
        if let pinnedModelID,
           let pinned = provider.model(for: pinnedModelID),
           pinned.isEnabled {
            return pinned
        }
        return provider.defaultModel(for: tier)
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
        if tier == .low && urgency == .unlimited {
            return 4
        }
        return urgency.priorityScore
    }
}
