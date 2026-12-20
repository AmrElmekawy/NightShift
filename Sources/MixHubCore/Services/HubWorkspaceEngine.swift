import Foundation

/// Pure state-transition engine covering every MixHub workspace action.
/// Keeping all mutations here makes every UI workflow 100% unit-testable inside `MixHubCoreTests`.
public struct HubWorkspaceEngine: Sendable {
    private let scheduler: QuotaScheduler

    public init(scheduler: QuotaScheduler = QuotaScheduler()) {
        self.scheduler = scheduler
    }

    // MARK: - Projects

    @discardableResult
    public func addProject(
        to state: inout HubState,
        name: String,
        summary: String = "",
        localPath: String? = nil,
        remoteURL: String? = nil,
        source: TaskSourceKind = .local,
        defaultTier: ModelTier = .mid,
        preferredProviderID: UUID? = nil,
        now: Date = Date()
    ) -> Project? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let project = Project(
            name: trimmed,
            summary: summary.trimmingCharacters(in: .whitespacesAndNewlines),
            localPath: localPath?.isEmpty == true ? nil : localPath,
            remoteURL: remoteURL?.isEmpty == true ? nil : remoteURL,
            source: source,
            defaultTier: defaultTier,
            preferredProviderID: preferredProviderID,
            status: .active,
            lastTouchedAt: now
        )
        state.projects.insert(project, at: 0)
        return project
    }

    public func updateProjectTier(
        in state: inout HubState,
        projectID: UUID,
        tier: ModelTier,
        now: Date = Date()
    ) {
        guard let idx = state.projects.firstIndex(where: { $0.id == projectID }) else { return }
        state.projects[idx].defaultTier = tier
        state.projects[idx].lastTouchedAt = now
    }

    public func updateProjectPreferredProvider(
        in state: inout HubState,
        projectID: UUID,
        providerID: UUID?,
        now: Date = Date()
    ) {
        guard let idx = state.projects.firstIndex(where: { $0.id == projectID }) else { return }
        state.projects[idx].preferredProviderID = providerID
        state.projects[idx].lastTouchedAt = now
    }

    public func updateProjectLocalPath(
        in state: inout HubState,
        projectID: UUID,
        localPath: String?,
        now: Date = Date()
    ) {
        guard let idx = state.projects.firstIndex(where: { $0.id == projectID }) else { return }
        let trimmed = localPath?.trimmingCharacters(in: .whitespacesAndNewlines)
        state.projects[idx].localPath = trimmed?.isEmpty == true ? nil : trimmed
        state.projects[idx].lastTouchedAt = now
    }

    public func deleteProject(in state: inout HubState, projectID: UUID) {
        state.projects.removeAll { $0.id == projectID }
        state.scanReports.removeValue(forKey: projectID)
        for idx in state.workItems.indices where state.workItems[idx].projectID == projectID {
            state.workItems[idx].projectID = nil
        }
    }

    // MARK: - Project Scan Reports & Suggested Tasks

    /// Stores a new scan report while marking suggestions that already match existing tasks or prior dismissals.
    public func storeScanReport(
        _ report: ProjectScanReport,
        in state: inout HubState
    ) {
        let existingTitles = Set(
            state.workItems
                .filter { $0.projectID == report.projectID }
                .map { $0.title.lowercased() }
        )
        let priorDismissed = Set(
            (state.scanReports[report.projectID]?.suggestions ?? [])
                .filter(\.isDismissed)
                .map(\.fingerprint)
        )
        let priorAccepted = Set(
            (state.scanReports[report.projectID]?.suggestions ?? [])
                .filter(\.isAccepted)
                .map(\.fingerprint)
        )

        var merged = report
        for idx in merged.suggestions.indices {
            let suggestion = merged.suggestions[idx]
            if existingTitles.contains(suggestion.title.lowercased()) || priorAccepted.contains(suggestion.fingerprint) {
                merged.suggestions[idx].isAccepted = true
            } else if priorDismissed.contains(suggestion.fingerprint) {
                merged.suggestions[idx].isDismissed = true
            }
        }

        state.scanReports[report.projectID] = merged
    }

    /// Converts selected suggested tasks into `WorkItem`s under the project (optionally queued directly for Night Shift).
    @discardableResult
    public func acceptSuggestions(
        in state: inout HubState,
        projectID: UUID,
        suggestionIDs: Set<UUID>,
        queueForNightShift: Bool,
        now: Date = Date()
    ) -> [WorkItem] {
        guard var report = state.scanReports[projectID] else { return [] }
        let projectSource = state.projects.first { $0.id == projectID }?.source ?? .local

        var created: [WorkItem] = []
        for idx in report.suggestions.indices {
            let suggestion = report.suggestions[idx]
            guard suggestionIDs.contains(suggestion.id), !suggestion.isAccepted else { continue }

            let detailsText: String
            if let ref = suggestion.fileReference, !suggestion.details.contains(ref) {
                detailsText = "\(suggestion.details) (\(ref))"
            } else {
                detailsText = suggestion.details
            }

            let item = WorkItem(
                projectID: projectID,
                title: suggestion.title,
                details: detailsText,
                kind: suggestion.kind,
                source: projectSource,
                externalRef: suggestion.fileReference,
                tier: suggestion.recommendedTier,
                status: queueForNightShift ? .queuedForNightShift : .backlog,
                priority: suggestion.category == .bug ? 1 : 2,
                createdAt: now
            )
            state.workItems.insert(item, at: 0)
            created.append(item)
            report.suggestions[idx].isAccepted = true
        }

        state.scanReports[projectID] = report
        return created
    }

    public func dismissSuggestion(
        in state: inout HubState,
        projectID: UUID,
        suggestionID: UUID
    ) {
        guard var report = state.scanReports[projectID],
              let idx = report.suggestions.firstIndex(where: { $0.id == suggestionID }) else { return }
        report.suggestions[idx].isDismissed = true
        state.scanReports[projectID] = report
    }

    // MARK: - Work Items & Ideas

    @discardableResult
    public func addWorkItem(
        to state: inout HubState,
        title: String,
        details: String = "",
        projectID: UUID? = nil,
        kind: WorkItemKind = .task,
        source: TaskSourceKind = .local,
        externalRef: String? = nil,
        tier: ModelTier? = nil,
        queueForNightShift: Bool = false,
        priority: Int = 2,
        now: Date = Date()
    ) -> WorkItem? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let inheritedTier = projectID.flatMap { id in state.projects.first { $0.id == id }?.defaultTier }
        let item = WorkItem(
            projectID: projectID,
            title: trimmed,
            details: details.trimmingCharacters(in: .whitespacesAndNewlines),
            kind: kind,
            source: source,
            externalRef: externalRef?.isEmpty == true ? nil : externalRef,
            tier: tier ?? inheritedTier ?? .mid,
            status: queueForNightShift ? .queuedForNightShift : .backlog,
            priority: min(max(priority, 1), 3),
            createdAt: now
        )
        state.workItems.insert(item, at: 0)
        return item
    }

    public func toggleNightShiftQueue(in state: inout HubState, itemID: UUID) {
        guard let idx = state.workItems.firstIndex(where: { $0.id == itemID }) else { return }
        if state.workItems[idx].status == .queuedForNightShift {
            state.workItems[idx].status = .backlog
            state.workItems[idx].assignedProviderID = nil
            state.workItems[idx].routingReason = nil
        } else {
            state.workItems[idx].status = .queuedForNightShift
        }
    }

    public func updateWorkItemTier(in state: inout HubState, itemID: UUID, tier: ModelTier) {
        guard let idx = state.workItems.firstIndex(where: { $0.id == itemID }) else { return }
        state.workItems[idx].tier = tier
    }

    public func updateWorkItemStatus(in state: inout HubState, itemID: UUID, status: WorkItemStatus) {
        guard let idx = state.workItems.firstIndex(where: { $0.id == itemID }) else { return }
        state.workItems[idx].status = status
    }

    public func updateWorkItemPriority(in state: inout HubState, itemID: UUID, priority: Int) {
        guard let idx = state.workItems.firstIndex(where: { $0.id == itemID }) else { return }
        state.workItems[idx].priority = min(max(priority, 1), 3)
    }

    public func deleteWorkItem(in state: inout HubState, itemID: UUID) {
        state.workItems.removeAll { $0.id == itemID }
    }

    // MARK: - AI Subscriptions

    public func setProviderEnabled(in state: inout HubState, providerID: UUID, enabled: Bool) {
        guard let idx = state.providers.firstIndex(where: { $0.id == providerID }) else { return }
        state.providers[idx].isEnabled = enabled
    }

    public func setProviderRemaining(
        in state: inout HubState,
        providerID: UUID,
        percent: Int,
        now: Date = Date()
    ) {
        guard let idx = state.providers.firstIndex(where: { $0.id == providerID }) else { return }
        state.providers[idx].quota.remainingPercent = min(max(percent, 0), 100)
        state.providers[idx].quota.updatedAt = now
    }

    public func setProviderReserve(in state: inout HubState, providerID: UUID, percent: Int) {
        guard let idx = state.providers.firstIndex(where: { $0.id == providerID }) else { return }
        state.providers[idx].safetyReservePercent = min(max(percent, 0), 100)
    }

    public func toggleProviderTier(in state: inout HubState, providerID: UUID, tier: ModelTier) {
        guard let idx = state.providers.firstIndex(where: { $0.id == providerID }) else { return }
        if state.providers[idx].supportedTiers.contains(tier) {
            // Keep at least one tier active on every provider.
            if state.providers[idx].supportedTiers.count > 1 {
                state.providers[idx].supportedTiers.removeAll { $0 == tier }
            }
        } else {
            state.providers[idx].supportedTiers.append(tier)
            state.providers[idx].supportedTiers.sort { $0.rank > $1.rank }
        }
    }

    public func toggleCooldown(
        in state: inout HubState,
        providerID: UUID,
        durationSeconds: TimeInterval = 3 * 3600,
        now: Date = Date()
    ) {
        guard let idx = state.providers.firstIndex(where: { $0.id == providerID }) else { return }
        if state.providers[idx].quota.isCoolingDown(at: now) {
            state.providers[idx].quota.cooldownUntil = nil
        } else {
            state.providers[idx].quota.cooldownUntil = now.addingTimeInterval(durationSeconds)
        }
    }

    // MARK: - Night Shift Distribution

    @discardableResult
    public func distributeNightShift(
        in state: inout HubState,
        now: Date = Date()
    ) -> (assignedCount: Int, totalCount: Int, reviewerMap: [UUID: UUID]) {
        let decisions = scheduler.distribute(
            items: state.workItems,
            providers: state.providers,
            projects: state.projects,
            plan: state.nightShift,
            now: now
        )

        var assignedCount = 0
        var reviewerMap: [UUID: UUID] = [:]

        for idx in state.workItems.indices {
            let itemID = state.workItems[idx].id
            if let decision = decisions[itemID] {
                state.workItems[idx].assignedProviderID = decision.providerID
                state.workItems[idx].routingReason = decision.reason
                if decision.providerID != nil {
                    assignedCount += 1
                }
                if let reviewerID = decision.reviewerProviderID {
                    reviewerMap[itemID] = reviewerID
                }
            }
        }

        state.nightShift.lastDistributedAt = now
        return (assignedCount, decisions.count, reviewerMap)
    }
}
