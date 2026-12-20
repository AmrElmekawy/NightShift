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

/// Main reactive state store bridging `MixHubCore` (`HubWorkspaceEngine`) with SwiftUI views and Menu Bar Extra.
@Observable
@MainActor
final class HubStore {
    var selectedSection: HubSection = .overview
    var state: HubState
    var lastStatusMessage: String?
    var lastReviewerMap: [UUID: UUID] = [:]

    private let repository: any StateRepository
    private let engine: HubWorkspaceEngine
    private let detector: LocalEnvironmentDetector

    init(
        repository: any StateRepository = JSONStateRepository(),
        engine: HubWorkspaceEngine = HubWorkspaceEngine(),
        detector: LocalEnvironmentDetector = LocalEnvironmentDetector()
    ) {
        self.repository = repository
        self.engine = engine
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
        if let added = engine.addProject(
            to: &state,
            name: name,
            summary: summary,
            localPath: localPath,
            remoteURL: remoteURL,
            source: source,
            defaultTier: defaultTier,
            preferredProviderID: preferredProviderID
        ) {
            persist("Added project \"\(added.name)\"")
        }
    }

    func updateProjectTier(_ projectID: UUID, tier: ModelTier) {
        engine.updateProjectTier(in: &state, projectID: projectID, tier: tier)
        persist()
    }

    func updateProjectPreferredProvider(_ projectID: UUID, providerID: UUID?) {
        engine.updateProjectPreferredProvider(in: &state, projectID: projectID, providerID: providerID)
        persist()
    }

    func deleteProject(_ projectID: UUID) {
        engine.deleteProject(in: &state, projectID: projectID)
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
        guard let added = engine.addWorkItem(
            to: &state,
            title: title,
            details: details,
            projectID: projectID,
            kind: kind,
            source: source,
            externalRef: externalRef,
            tier: tier,
            queueForNightShift: queueForNightShift,
            priority: priority
        ) else { return }

        if queueForNightShift {
            autoDistributeNightShift()
        } else {
            persist("Added \(added.kind.label.lowercased()) \"\(added.title)\"")
        }
    }

    func toggleNightShiftQueue(_ itemID: UUID) {
        engine.toggleNightShiftQueue(in: &state, itemID: itemID)
        autoDistributeNightShift()
    }

    func updateWorkItemTier(_ itemID: UUID, tier: ModelTier) {
        engine.updateWorkItemTier(in: &state, itemID: itemID, tier: tier)
        if state.workItems.first(where: { $0.id == itemID })?.status == .queuedForNightShift {
            autoDistributeNightShift()
        } else {
            persist()
        }
    }

    func updateWorkItemStatus(_ itemID: UUID, status: WorkItemStatus) {
        engine.updateWorkItemStatus(in: &state, itemID: itemID, status: status)
        persist()
    }

    func updateWorkItemPriority(_ itemID: UUID, priority: Int) {
        engine.updateWorkItemPriority(in: &state, itemID: itemID, priority: priority)
        if state.workItems.first(where: { $0.id == itemID })?.status == .queuedForNightShift {
            autoDistributeNightShift()
        } else {
            persist()
        }
    }

    func deleteWorkItem(_ itemID: UUID) {
        engine.deleteWorkItem(in: &state, itemID: itemID)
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
        engine.setProviderEnabled(in: &state, providerID: providerID, enabled: enabled)
        autoDistributeNightShift()
    }

    func updateProviderRemaining(_ providerID: UUID, percent: Int) {
        engine.setProviderRemaining(in: &state, providerID: providerID, percent: percent)
        persist()
    }

    func updateProviderReserve(_ providerID: UUID, percent: Int) {
        engine.setProviderReserve(in: &state, providerID: providerID, percent: percent)
        persist()
    }

    func toggleProviderTier(_ providerID: UUID, tier: ModelTier) {
        engine.toggleProviderTier(in: &state, providerID: providerID, tier: tier)
        persist()
    }

    func toggleSimulatedCooldown(_ providerID: UUID) {
        engine.toggleCooldown(in: &state, providerID: providerID)
        autoDistributeNightShift()
    }

    // MARK: - Night Shift Distribution

    func autoDistributeNightShift() {
        let result = engine.distributeNightShift(in: &state)
        lastReviewerMap = result.reviewerMap
        persist("Distributed \(result.assignedCount)/\(result.totalCount) queued tasks across subscriptions")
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
