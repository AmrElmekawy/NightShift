import AppKit
import Foundation
import MixHubCore
import Observation

/// Sidebar navigation destinations for the main MixHub window.
enum HubSection: String, CaseIterable, Identifiable, Hashable {
    case overview
    case projects
    case tasksAndIdeas
    case nightShift
    case subscriptions
    case integrations

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: "Overview"
        case .projects: "Projects"
        case .tasksAndIdeas: "Tasks & Ideas"
        case .nightShift: "Night Shift"
        case .subscriptions: "AI Subscriptions"
        case .integrations: "Integrations"
        }
    }

    var symbolName: String {
        switch self {
        case .overview: "gauge.with.dots.needle.67percent"
        case .projects: "folder.badge.gearshape"
        case .tasksAndIdeas: "checklist"
        case .nightShift: "moon.stars.fill"
        case .subscriptions: "cpu"
        case .integrations: "puzzlepiece.extension"
        }
    }
}

/// Main reactive state store bridging `MixHubCore` with SwiftUI views and Menu Bar Extra.
@Observable
@MainActor
final class HubStore {
    var selectedSection: HubSection = .overview
    var state: HubState
    var lastStatusMessage: String?
    var lastReviewerMap: [UUID: UUID] = [:]

    private let repository: any StateRepository
    private let scheduler: QuotaScheduler
    private let detector: LocalEnvironmentDetector

    init(
        repository: any StateRepository = JSONStateRepository(),
        scheduler: QuotaScheduler = QuotaScheduler(),
        detector: LocalEnvironmentDetector = LocalEnvironmentDetector()
    ) {
        self.repository = repository
        self.scheduler = scheduler
        self.detector = detector

        let detected = detector.detectAll()
        if let saved = try? repository.load() {
            var hydrated = saved
            for idx in hydrated.providers.indices {
                hydrated.providers[idx].detectedCLIPath = detected[hydrated.providers[idx].kind]
            }
            self.state = hydrated
        } else {
            let starter = SeedData.makeStarterState(detectedCLIs: detected)
            self.state = starter
            try? repository.save(starter)
        }
    }

    // MARK: - Computed Queries

    var queuedItems: [WorkItem] {
        state.workItems
            .filter { $0.status == .queuedForNightShift }
            .sorted {
                if $0.priority != $1.priority { return $0.priority < $1.priority }
                return $0.createdAt < $1.createdAt
            }
    }

    var pendingIdeas: [WorkItem] {
        state.workItems
            .filter { $0.kind == .idea && $0.status != .done }
            .sorted { $0.createdAt > $1.createdAt }
    }

    var activeProjects: [Project] {
        state.projects
            .filter { $0.status != .archived }
            .sorted { $0.lastTouchedAt > $1.lastTouchedAt }
    }

    var urgentProviders: [AIProvider] {
        state.providers.filter { provider in
            guard provider.isEnabled else { return false }
            let urgency = provider.wasteUrgency()
            return urgency == .critical || urgency == .high
        }
    }

    func provider(for id: UUID?) -> AIProvider? {
        guard let id else { return nil }
        return state.providers.first { $0.id == id }
    }

    func project(for id: UUID?) -> Project? {
        guard let id else { return nil }
        return state.projects.first { $0.id == id }
    }

    func itemCount(for projectID: UUID) -> Int {
        state.workItems.filter { $0.projectID == projectID && $0.status != .done }.count
    }

    // MARK: - Projects CRUD

    func addProject(
        name: String,
        summary: String,
        localPath: String?,
        remoteURL: String?,
        source: TaskSourceKind,
        defaultTier: ModelTier,
        preferredProviderID: UUID?
    ) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let project = Project(
            name: trimmed,
            summary: summary.trimmingCharacters(in: .whitespacesAndNewlines),
            localPath: localPath?.isEmpty == true ? nil : localPath,
            remoteURL: remoteURL?.isEmpty == true ? nil : remoteURL,
            source: source,
            defaultTier: defaultTier,
            preferredProviderID: preferredProviderID,
            status: .active,
            lastTouchedAt: Date()
        )
        state.projects.insert(project, at: 0)
        persist("Added project \"\(trimmed)\"")
    }

    func updateProjectTier(_ projectID: UUID, tier: ModelTier) {
        guard let idx = state.projects.firstIndex(where: { $0.id == projectID }) else { return }
        state.projects[idx].defaultTier = tier
        state.projects[idx].lastTouchedAt = Date()
        persist()
    }

    func updateProjectPreferredProvider(_ projectID: UUID, providerID: UUID?) {
        guard let idx = state.projects.firstIndex(where: { $0.id == projectID }) else { return }
        state.projects[idx].preferredProviderID = providerID
        state.projects[idx].lastTouchedAt = Date()
        persist()
    }

    func deleteProject(_ projectID: UUID) {
        state.projects.removeAll { $0.id == projectID }
        for idx in state.workItems.indices where state.workItems[idx].projectID == projectID {
            state.workItems[idx].projectID = nil
        }
        persist("Removed project")
    }

    func pickLocalFolder() -> String? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Select Project Folder"
        return panel.runModal() == .OK ? panel.url?.path : nil
    }

    // MARK: - Work Items & Ideas CRUD

    func addWorkItem(
        title: String,
        details: String = "",
        projectID: UUID? = nil,
        kind: WorkItemKind = .task,
        source: TaskSourceKind = .local,
        externalRef: String? = nil,
        tier: ModelTier? = nil,
        queueForNightShift: Bool = false,
        priority: Int = 2
    ) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let resolvedTier = tier ?? project(for: projectID)?.defaultTier ?? .mid
        let item = WorkItem(
            projectID: projectID,
            title: trimmed,
            details: details.trimmingCharacters(in: .whitespacesAndNewlines),
            kind: kind,
            source: source,
            externalRef: externalRef?.isEmpty == true ? nil : externalRef,
            tier: resolvedTier,
            status: queueForNightShift ? .queuedForNightShift : .backlog,
            priority: priority
        )
        state.workItems.insert(item, at: 0)
        if queueForNightShift {
            autoDistributeNightShift()
        } else {
            persist("Added \(kind.label.lowercased()) \"\(trimmed)\"")
        }
    }

    func toggleNightShiftQueue(_ itemID: UUID) {
        guard let idx = state.workItems.firstIndex(where: { $0.id == itemID }) else { return }
        if state.workItems[idx].status == .queuedForNightShift {
            state.workItems[idx].status = .backlog
            state.workItems[idx].assignedProviderID = nil
            state.workItems[idx].routingReason = nil
        } else {
            state.workItems[idx].status = .queuedForNightShift
        }
        autoDistributeNightShift()
    }

    func updateWorkItemTier(_ itemID: UUID, tier: ModelTier) {
        guard let idx = state.workItems.firstIndex(where: { $0.id == itemID }) else { return }
        state.workItems[idx].tier = tier
        if state.workItems[idx].status == .queuedForNightShift {
            autoDistributeNightShift()
        } else {
            persist()
        }
    }

    func updateWorkItemStatus(_ itemID: UUID, status: WorkItemStatus) {
        guard let idx = state.workItems.firstIndex(where: { $0.id == itemID }) else { return }
        state.workItems[idx].status = status
        persist()
    }

    func updateWorkItemPriority(_ itemID: UUID, priority: Int) {
        guard let idx = state.workItems.firstIndex(where: { $0.id == itemID }) else { return }
        state.workItems[idx].priority = min(max(priority, 1), 3)
        if state.workItems[idx].status == .queuedForNightShift {
            autoDistributeNightShift()
        } else {
            persist()
        }
    }

    func deleteWorkItem(_ itemID: UUID) {
        state.workItems.removeAll { $0.id == itemID }
        persist()
    }

    // MARK: - AI Subscriptions

    func refreshLocalCLIs() {
        let detected = detector.detectAll()
        for idx in state.providers.indices {
            state.providers[idx].detectedCLIPath = detected[state.providers[idx].kind]
        }
        persist("Scanned local CLI tools (\(detected.count) found)")
    }

    func toggleProviderEnabled(_ providerID: UUID, enabled: Bool) {
        guard let idx = state.providers.firstIndex(where: { $0.id == providerID }) else { return }
        state.providers[idx].isEnabled = enabled
        autoDistributeNightShift()
    }

    func updateProviderRemaining(_ providerID: UUID, percent: Int) {
        guard let idx = state.providers.firstIndex(where: { $0.id == providerID }) else { return }
        state.providers[idx].quota.remainingPercent = min(max(percent, 0), 100)
        state.providers[idx].quota.updatedAt = Date()
        persist()
    }

    func updateProviderReserve(_ providerID: UUID, percent: Int) {
        guard let idx = state.providers.firstIndex(where: { $0.id == providerID }) else { return }
        state.providers[idx].safetyReservePercent = min(max(percent, 0), 100)
        persist()
    }

    func toggleProviderTier(_ providerID: UUID, tier: ModelTier) {
        guard let idx = state.providers.firstIndex(where: { $0.id == providerID }) else { return }
        if state.providers[idx].supportedTiers.contains(tier) {
            if state.providers[idx].supportedTiers.count > 1 {
                state.providers[idx].supportedTiers.removeAll { $0 == tier }
            }
        } else {
            state.providers[idx].supportedTiers.append(tier)
            state.providers[idx].supportedTiers.sort { $0.rank > $1.rank }
        }
        persist()
    }

    func toggleSimulatedCooldown(_ providerID: UUID) {
        guard let idx = state.providers.firstIndex(where: { $0.id == providerID }) else { return }
        if state.providers[idx].quota.isCoolingDown() {
            state.providers[idx].quota.cooldownUntil = nil
        } else {
            state.providers[idx].quota.cooldownUntil = Date().addingTimeInterval(3 * 3600)
        }
        autoDistributeNightShift()
    }

    // MARK: - Night Shift Distribution

    func autoDistributeNightShift() {
        let now = Date()
        let decisions = scheduler.distribute(
            items: state.workItems,
            providers: state.providers,
            projects: state.projects,
            plan: state.nightShift,
            now: now
        )
        var reviewerMap: [UUID: UUID] = [:]
        var assignedCount = 0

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

        lastReviewerMap = reviewerMap
        state.nightShift.lastDistributedAt = now
        persist("Distributed \(assignedCount)/\(decisions.count) queued tasks across subscriptions")
    }

    func updateNightShiftPlan(_ mutate: (inout NightShiftPlan) -> Void) {
        mutate(&state.nightShift)
        autoDistributeNightShift()
    }

    func resetToStarterData() {
        let detected = detector.detectAll()
        state = SeedData.makeStarterState(detectedCLIs: detected)
        persist("Reset workspace to sample starter data")
    }

    private func persist(_ message: String? = nil) {
        if let message {
            lastStatusMessage = message
        }
        try? repository.save(state)
    }
}
