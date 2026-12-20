import AppKit
import Foundation
import MixHubCore
import Observation

/// Sidebar navigation destinations for the main MixHub window.
enum HubSection: String, CaseIterable, Identifiable, Hashable {
    case overview
    case agent
    case projects
    case tasksAndIdeas
    case nightShift
    case subscriptions
    case integrations

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: "Overview"
        case .agent: "Agent"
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
        case .agent: "bubble.left.and.text.bubble.right"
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
    let chat = AgentChat()
    var selectedSection: HubSection = .overview
    var selectedProjectID: UUID?
    var scanningProjectIDs: Set<UUID> = []
    var state: HubState
    var lastStatusMessage: String?
    var lastReviewerMap: [UUID: UUID] = [:]
    var lastReviewerModelMap: [UUID: String] = [:]

    private let repository: any StateRepository
    private let engine: HubWorkspaceEngine
    private let detector: LocalEnvironmentDetector
    private let analyzer: any ProjectAnalyzer

    init(
        repository: any StateRepository = JSONStateRepository(),
        engine: HubWorkspaceEngine = HubWorkspaceEngine(),
        detector: LocalEnvironmentDetector = LocalEnvironmentDetector(),
        analyzer: any ProjectAnalyzer = LocalProjectScanner()
    ) {
        self.repository = repository
        self.engine = engine
        self.detector = detector
        self.analyzer = analyzer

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
        self.selectedProjectID = self.state.projects.first?.id
    }

    // MARK: - Agent

    func applyAgentProposal(_ proposal: AgentProposal) throws {
        guard scanningProjectIDs.isEmpty else { throw AgentError("Wait for project scans to finish.") }
        try proposal.commit(current: state, repository: repository)
        state = proposal.session.state
        lastReviewerMap = proposal.session.reviewers
        lastReviewerModelMap = proposal.session.reviewerModels
        if project(for: selectedProjectID) == nil { selectedProjectID = state.projects.first?.id }
        lastStatusMessage = "Applied \(proposal.session.changes.count) agent change(s)"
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

    func workItems(for projectID: UUID) -> [WorkItem] {
        state.workItems
            .filter { $0.projectID == projectID }
            .sorted { lhs, rhs in
                if lhs.status == .queuedForNightShift && rhs.status != .queuedForNightShift { return true }
                if lhs.status != .queuedForNightShift && rhs.status == .queuedForNightShift { return false }
                if lhs.priority != rhs.priority { return lhs.priority < rhs.priority }
                return lhs.createdAt > rhs.createdAt
            }
    }

    func scanReport(for projectID: UUID) -> ProjectScanReport? {
        state.scanReports[projectID]
    }

    func actionableSuggestionCount(for projectID: UUID) -> Int {
        state.scanReports[projectID]?.actionableSuggestions.count ?? 0
    }

    func isScanning(projectID: UUID) -> Bool {
        scanningProjectIDs.contains(projectID)
    }

    func openProject(_ projectID: UUID) {
        selectedProjectID = projectID
        selectedSection = .projects
    }

    // MARK: - Projects CRUD & Scanning

    func addProject(
        name: String,
        summary: String,
        localPath: String?,
        remoteURL: String?,
        source: TaskSourceKind,
        defaultTier: ModelTier,
        preferredProviderID: UUID?,
        preferredModelID: String? = nil
    ) {
        if let added = engine.addProject(
            to: &state,
            name: name,
            summary: summary,
            localPath: localPath,
            remoteURL: remoteURL,
            source: source,
            defaultTier: defaultTier,
            preferredProviderID: preferredProviderID,
            preferredModelID: preferredModelID
        ) {
            selectedProjectID = added.id
            persist("Added project \"\(added.name)\"")
            if added.localPath != nil {
                scanProject(added.id)
            }
        }
    }

    func updateProjectTier(_ projectID: UUID, tier: ModelTier) {
        engine.updateProjectTier(in: &state, projectID: projectID, tier: tier)
        autoDistributeNightShift()
    }

    func updateProjectPreferredProvider(_ projectID: UUID, providerID: UUID?) {
        engine.updateProjectPreferredProvider(in: &state, projectID: projectID, providerID: providerID)
        autoDistributeNightShift()
    }

    func updateProjectPreferredModel(_ projectID: UUID, modelID: String?) {
        engine.updateProjectPreferredModel(in: &state, projectID: projectID, modelID: modelID)
        autoDistributeNightShift()
    }

    func attachLocalFolder(to projectID: UUID) {
        guard let picked = pickLocalFolder() else { return }
        engine.updateProjectLocalPath(in: &state, projectID: projectID, localPath: picked)
        persist("Attached folder to project")
        scanProject(projectID)
    }

    func scanProject(_ projectID: UUID) {
        guard let project = project(for: projectID) else { return }
        guard !scanningProjectIDs.contains(projectID) else { return }

        scanningProjectIDs.insert(projectID)
        lastStatusMessage = "Scanning \"\(project.name)\"…"
        let analyzer = self.analyzer

        Task { [weak self] in
            let report = await Task.detached(priority: .userInitiated) {
                await analyzer.analyze(project: project)
            }.value

            guard let self else { return }
            self.scanningProjectIDs.remove(projectID)
            self.engine.storeScanReport(report, in: &self.state)
            if let error = report.errorMessage {
                self.persist("Scan note for \"\(project.name)\": \(error)")
            } else {
                let count = self.actionableSuggestionCount(for: projectID)
                self.persist("Scanned \"\(project.name)\" — \(count) suggested tasks ready")
            }
        }
    }

    func acceptSuggestions(
        projectID: UUID,
        suggestionIDs: Set<UUID>,
        queueForNightShift: Bool
    ) {
        guard !suggestionIDs.isEmpty else { return }
        let added = engine.acceptSuggestions(
            in: &state,
            projectID: projectID,
            suggestionIDs: suggestionIDs,
            queueForNightShift: queueForNightShift
        )
        guard !added.isEmpty else { return }
        if queueForNightShift {
            autoDistributeNightShift()
            lastStatusMessage = "Added \(added.count) suggested task(s) to Night Shift & auto-distributed models"
        } else {
            persist("Added \(added.count) suggested task(s) to project backlog")
        }
    }

    func dismissSuggestion(projectID: UUID, suggestionID: UUID) {
        engine.dismissSuggestion(in: &state, projectID: projectID, suggestionID: suggestionID)
        persist()
    }

    func deleteProject(_ projectID: UUID) {
        engine.deleteProject(in: &state, projectID: projectID)
        if selectedProjectID == projectID {
            selectedProjectID = state.projects.first?.id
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

    // MARK: - Provider Model Catalog

    func addModel(
        to providerID: UUID,
        displayName: String,
        cliModelFlag: String?,
        tier: ModelTier,
        makeDefaultForTier: Bool = false
    ) {
        if let added = engine.addModel(
            to: &state,
            providerID: providerID,
            displayName: displayName,
            cliModelFlag: cliModelFlag,
            tier: tier,
            makeDefaultForTier: makeDefaultForTier
        ) {
            autoDistributeNightShift()
            lastStatusMessage = "Added model \"\(added.displayName)\" (\(tier.label))"
        }
    }

    func setDefaultModelForTier(providerID: UUID, modelID: String) {
        engine.setDefaultModelForTier(in: &state, providerID: providerID, modelID: modelID)
        autoDistributeNightShift()
    }

    func toggleModelEnabled(providerID: UUID, modelID: String) {
        engine.toggleModelEnabled(in: &state, providerID: providerID, modelID: modelID)
        autoDistributeNightShift()
    }

    func removeModel(providerID: UUID, modelID: String) {
        engine.removeModel(in: &state, providerID: providerID, modelID: modelID)
        autoDistributeNightShift()
    }

    // MARK: - Night Shift Distribution

    func autoDistributeNightShift() {
        let result = engine.distributeNightShift(in: &state)
        lastReviewerMap = result.reviewerMap
        lastReviewerModelMap = result.reviewerModelMap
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
