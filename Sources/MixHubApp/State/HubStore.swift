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
    case reports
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
        case .reports: "Reports"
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
        case .reports: "chart.bar.doc.horizontal"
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
    let nightShiftRunner = NightShiftCoordinator()
    var selectedSection: HubSection = .overview
    var focusedTaskID: UUID?
    var selectedProjectID: UUID?
    var scanningProjectIDs: Set<UUID> = []
    var isRefreshingQuotas = false
    let reports: ReportStore
    private(set) var state: HubState
    @ObservationIgnored private var committed: HubState
    private(set) var loadError: String?
    var saveError: String?
    var lastStatusMessage: String?
    var lastReviewerMap: [UUID: UUID] = [:]
    var lastReviewerModelMap: [UUID: String] = [:]

    private let repository: any StateRepository
    private let engine: HubWorkspaceEngine
    private let detector: LocalEnvironmentDetector
    private let analyzer: any ProjectAnalyzer

    init(
        repository: any StateRepository = JSONStateRepository(),
        activityRepository: (any AgentActivityRepository)? = nil,
        engine: HubWorkspaceEngine = HubWorkspaceEngine(),
        detector: LocalEnvironmentDetector = LocalEnvironmentDetector(),
        analyzer: any ProjectAnalyzer = LocalProjectScanner()
    ) {
        self.repository = repository
        self.engine = engine
        self.detector = detector
        self.analyzer = analyzer

        let detected = detector.detectAll()
        self.reports = ReportStore(repository: activityRepository ?? (repository as? JSONStateRepository).map { JSONAgentActivityRepository(workspace: $0.fileURL) })
        var initial: HubState
        do {
            if let saved = try repository.load() {
                initial = saved
                let now = Date()
                for idx in initial.providers.indices {
                    initial.providers[idx].detectedCLIPath = detected[initial.providers[idx].kind]
                    if !initial.providers[idx].quota.isUnlimited && initial.providers[idx].quota.sessionWindow == nil {
                        initial.providers[idx].quota.sessionWindow = QuotaWindow(
                            remainingPercent: initial.providers[idx].quota.remainingPercent,
                            windowDurationMinutes: 300,
                            resetAt: now.addingTimeInterval(3 * 3600)
                        )
                    }
                }
            } else {
                initial = SeedData.makeStarterState(detectedCLIs: detected)
                try repository.save(initial)
            }
        } catch {
            initial = HubState(providers: [], projects: [], workItems: [])
            loadError = "Workspace unavailable. Restore state.json or check its permissions, then reopen MixHub. No changes were saved."
        }
        self.state = initial
        self.committed = initial
        self.selectedProjectID = initial.projects.first?.id
        if loadError == nil { reports.load(initial.history.generation) }
        chat.reports = reports
        if loadError == nil, initial.providers.contains(where: { $0.kind == .codex && $0.isCLIInstalled }) {
            refreshLiveQuotas(silent: true)
        }
    }

    func retryLoad() {
        guard loadError != nil else { return }
        do {
            guard let restored = try repository.load() else { throw AgentError("Restore state.json and retry.") }
            state = restored
            committed = restored
            selectedProjectID = restored.projects.first?.id
            reports.load(restored.history.generation)
            loadError = nil
            saveError = nil
        } catch { loadError = "Workspace unavailable. Restore state.json and retry. " + error.localizedDescription }
    }

    // MARK: - Agent

    func applyAgentProposal(_ proposal: AgentProposal) throws {
        guard scanningProjectIDs.isEmpty else { throw AgentError("Wait for project scans to finish.") }
        if let loadError { throw AgentError(loadError) }
        let next = try proposal.commit(current: state, repository: repository)
        if state.history.generation != next.history.generation { reports.replaced(by: next.history.generation) }
        state = next
        committed = next
        saveError = nil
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

    var inProgressItems: [WorkItem] {
        state.workItems.filter { $0.status == .inProgress }
    }

    var readyForReviewItems: [WorkItem] {
        state.workItems
            .filter { $0.status == .readyForReview }
            .sorted { lhs, rhs in
                let lhsDate = state.runRecords[lhs.id]?.finishedAt ?? lhs.createdAt
                let rhsDate = state.runRecords[rhs.id]?.finishedAt ?? rhs.createdAt
                return lhsDate > rhsDate
            }
    }

    func runRecord(for itemID: UUID) -> NightShiftRunRecord? {
        state.runRecords[itemID]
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
            if saveError == nil, added.localPath != nil {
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
        let generation = state.history.generation

        Task { [weak self] in
            let report = await Task.detached(priority: .userInitiated) {
                await analyzer.analyze(project: project)
            }.value

            guard let self else { return }
            self.scanningProjectIDs.remove(projectID)
            guard self.state.history.generation == generation, self.project(for: projectID) != nil else { return }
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
        let result = engine.distributeNightShift(in: &state)
        guard persist("Removed project") else { return }
        lastReviewerMap = result.reviewerMap
        lastReviewerModelMap = result.reviewerModelMap
        if selectedProjectID == projectID {
            selectedProjectID = state.projects.first?.id
        }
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
        autoDistributeNightShift()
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
        autoDistributeNightShift()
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

    func updateProviderSessionRemaining(_ providerID: UUID, percent: Int) {
        engine.setProviderSessionRemaining(in: &state, providerID: providerID, percent: percent)
        persist()
    }

    func refreshLiveQuotas(silent: Bool = false) {
        guard !isRefreshingQuotas else { return }
        let codexCLI = state.providers.first(where: { $0.kind == .codex })?.detectedCLIPath
        guard let codexCLI else {
            if !silent { lastStatusMessage = "No live quota probes available yet (install codex CLI)." }
            return
        }

        isRefreshingQuotas = true
        if !silent { lastStatusMessage = "Refreshing live quotas…" }

        Task { [weak self] in
            let probe = CodexQuotaProbe(cliPath: codexCLI)
            do {
                let snapshot = try await Task.detached(priority: .utility) {
                    try await probe.fetchQuota()
                }.value
                guard let self else { return }
                self.isRefreshingQuotas = false
                self.engine.applyLiveQuotaSnapshot(in: &self.state, kind: .codex, snapshot: snapshot)
                let sessionText = snapshot.sessionWindow.map { "5h: \($0.remainingPercent)% left" } ?? ""
                let msg = "Live Codex quota synced (\(sessionText) · Weekly: \(snapshot.remainingPercent)% left)"
                let routing = self.engine.distributeNightShift(in: &self.state)
                if self.persist(msg) {
                    self.lastReviewerMap = routing.reviewerMap
                    self.lastReviewerModelMap = routing.reviewerModelMap
                }
            } catch {
                guard let self else { return }
                self.isRefreshingQuotas = false
                if !silent {
                    self.lastStatusMessage = "Live quota refresh skipped: \(error.localizedDescription)"
                }
            }
        }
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

    // MARK: - Night Shift Live Runner

    func startNightShift(duration: NightShiftDuration? = nil) {
        nightShiftRunner.start(store: self, duration: duration)
    }

    func stopNightShift() {
        nightShiftRunner.stop(store: self)
    }

    func markTaskRunning(_ itemID: UUID, record: NightShiftRunRecord) {
        guard let idx = state.workItems.firstIndex(where: { $0.id == itemID }) else { return }
        state.workItems[idx].status = .inProgress
        state.runRecords[itemID] = record
        persist("Night Shift running \"\(state.workItems[idx].title)\"")
    }

    func markTaskReadyForReview(_ itemID: UUID, record: NightShiftRunRecord) {
        guard let idx = state.workItems.firstIndex(where: { $0.id == itemID }) else { return }
        state.workItems[idx].status = .readyForReview
        state.runRecords[itemID] = record
        persist("Ready to Review: \"\(state.workItems[idx].title)\" (\(record.commitCount) commit(s))")
    }

    func revertInterruptedTask(_ itemID: UUID) {
        guard let idx = state.workItems.firstIndex(where: { $0.id == itemID }),
              state.workItems[idx].status == .inProgress else { return }
        state.workItems[idx].status = .queuedForNightShift
        if var rec = state.runRecords[itemID] {
            rec.finishedAt = Date()
            rec.outcome = .cancelled
            state.runRecords[itemID] = rec
        }
        autoDistributeNightShift()
    }

    func markTaskRunFailed(_ itemID: UUID, record: NightShiftRunRecord, failure: AgentFailure) {
        guard let idx = state.workItems.firstIndex(where: { $0.id == itemID }) else { return }
        state.workItems[idx].status = .queuedForNightShift
        state.runRecords[itemID] = record
        let event = failure.event(
            id: UUID(),
            provider: record.providerKind,
            requestedModel: record.modelName,
            retryAt: nil
        )
        reports.record(event, generation: state.history.generation)
        persist("Night Shift run failed on \"\(state.workItems[idx].title)\"")
    }

    func handleRunnerUsageStop(
        itemID: UUID,
        providerID: UUID,
        providerKind: AIProviderKind,
        modelName: String,
        retryAt: Date?,
        reason: String,
        runID: UUID
    ) {
        // Put exhausted provider into cooldown.
        if let pIdx = state.providers.firstIndex(where: { $0.id == providerID }) {
            state.providers[pIdx].quota.cooldownUntil = retryAt ?? Date().addingTimeInterval(3 * 3600)
        }
        guard let idx = state.workItems.firstIndex(where: { $0.id == itemID }) else { return }

        if state.nightShift.autoFailoverEnabled {
            // Requeue so the next iteration fails over to another provider, while logging the usage stop.
            state.workItems[idx].status = .queuedForNightShift
            var event = ActivityEvent(.usageStopped, actor: .runner, at: Date(), task: TaskSnapshot(state.workItems[idx], in: state))
            event.provider = providerKind
            event.model = modelName
            event.retryAt = retryAt
            event.runID = runID
            event.reason = reason
            reports.record(event, generation: state.history.generation)
            autoDistributeNightShift()
        } else {
            state.workItems[idx].status = .queuedForNightShift
            persist()
            perform(.stop(itemID, providerKind, modelName, reason, retryAt))
        }
    }

    @discardableResult
    func approveRunnerTask(_ itemID: UUID, mergeToMain: Bool) -> Bool {
        guard let idx = state.workItems.firstIndex(where: { $0.id == itemID }) else { return false }
        let record = state.runRecords[itemID]
        let manager = GitWorktreeManager()

        do {
            if mergeToMain, let record {
                _ = try manager.mergeBranchIntoRepo(repoPath: record.repoPath, branchName: record.branchName)
                manager.removeWorktree(
                    repoPath: record.repoPath, worktreePath: record.worktreePath, deleteBranch: record.branchName)
            } else if let record {
                manager.removeWorktree(
                    repoPath: record.repoPath, worktreePath: record.worktreePath, deleteBranch: nil)
            }

            let now = Date()
            var next = state
            next.workItems[idx].status = .done
            next.workItems[idx].assignedProviderID = nil
            next.workItems[idx].assignedModelID = nil
            next.workItems[idx].assignedModelName = nil
            next.workItems[idx].routingReason = nil
            if var updatedRec = next.runRecords[itemID] {
                updatedRec.outcome = .merged
                next.runRecords[itemID] = updatedRec
            }
            let noteParts: [String] = [
                record.map { mergeToMain ? "Merged \($0.branchName)" : "Approved \($0.branchName)" },
                record.flatMap { $0.diffStat.isEmpty ? nil : $0.diffStat.split(whereSeparator: \.isNewline).last.map(String.init) },
                record.flatMap { $0.summary.isEmpty ? nil : String($0.summary.prefix(240)) }
            ].compactMap { $0 }
            let evidenceNote = noteParts.joined(separator: " · ")

            try ActivityRecorder.record(
                from: committed,
                to: &next,
                actor: .runner,
                now: now,
                result: evidenceNote,
                provider: record?.providerKind
            )
            try repository.save(next)
            state = next
            committed = next
            saveError = nil
            lastStatusMessage = mergeToMain ? "Merged & completed \"\(next.workItems[idx].title)\"" : "Marked done \"\(next.workItems[idx].title)\""
            return true
        } catch {
            saveError = error.localizedDescription
            return false
        }
    }

    func discardRunnerTask(_ itemID: UUID, requeue: Bool) {
        guard let idx = state.workItems.firstIndex(where: { $0.id == itemID }) else { return }
        if let record = state.runRecords[itemID] {
            GitWorktreeManager().removeWorktree(
                repoPath: record.repoPath, worktreePath: record.worktreePath, deleteBranch: record.branchName)
            var discarded = record
            discarded.outcome = .discarded
            state.runRecords[itemID] = discarded
        }
        state.workItems[idx].status = requeue ? .queuedForNightShift : .backlog
        autoDistributeNightShift()
        lastStatusMessage = requeue ? "Discarded worktree & requeued task" : "Discarded worktree & returned to backlog"
    }

    // MARK: - Night Shift Distribution

    func autoDistributeNightShift() {
        let result = engine.distributeNightShift(in: &state)
        if persist("Distributed \(result.assignedCount)/\(result.totalCount) queued tasks across subscriptions") {
            lastReviewerMap = result.reviewerMap
            lastReviewerModelMap = result.reviewerModelMap
        }
    }

    func updateNightShiftPlan(_ mutate: (inout NightShiftPlan) -> Void) {
        mutate(&state.nightShift)
        autoDistributeNightShift()
    }

    func resetToStarterData() {
        let detected = detector.detectAll()
        replace(SeedData.makeStarterState(detectedCLIs: detected))
    }

    func clearHistory() {
        guard reports.warning == nil else { saveError = "Recover Agent history before clearing."; return }
        var next = state
        var history = ReportHistory()
        history.questions = state.history.open
        // Transfer open standalone stops into the atomic workspace replacement.
        history.events = ReportService.rows(state.history.events + reports.standalone).filter {
            $0.resolution == "open" && [.inputRequested,.usageStopped,.planningHeld].contains($0.event.outcome)
        }.map(\.event)
        next.history = history
        replace(next)
    }

    private func replace(_ next: HubState) {
        guard loadError == nil else { return }
        do {
            try repository.save(next)
            state = next
            committed = next
            selectedProjectID = next.projects.first?.id
            lastReviewerMap = [:]
            lastReviewerModelMap = [:]
            reports.replaced(by: next.history.generation)
            saveError = nil
            lastStatusMessage = "Workspace updated"
        } catch { saveError = "Could not replace the workspace. Check disk space and try again." }
    }

    func showReports(project: UUID? = nil, attention: Bool = false, event: UUID? = nil) {
        reports.showingAttention = attention
        if let project {
            reports.history = ReportQuery()
            reports.history.filters[.projectIDs] = [project.uuidString]
        }
        reports.focusedEvent = event
        selectedSection = .reports
    }

    @discardableResult func perform(_ command: ReportCommand, revision: UUID? = nil) -> Bool {
        do {
            if let loadError { throw AgentError(loadError) }
            if let revision, revision != state.history.revision { throw AgentError("Workspace changed. Close this form and reopen it.") }
            let now = Date()
            var next = state
            try ActivityRecorder.apply(command, to: &next, standalone: reports.standalone, now: now)
            let routing = engine.distributeNightShift(in: &next, now: now)
            var note: String?
            if case .complete(_, let value) = command { note = value }
            try ActivityRecorder.record(from: state, to: &next, now: now, result: note)
            try repository.save(next)
            committed = next
            state = next
            lastReviewerMap = routing.reviewerMap
            lastReviewerModelMap = routing.reviewerModelMap
            saveError = nil
            lastStatusMessage = "Saved locally"
            return true
        } catch {
            saveError = error.localizedDescription
            return false
        }
    }

    @discardableResult private func persist(_ message: String? = nil) -> Bool {
        var next = state
        state = committed
        do {
            if let loadError { throw AgentError(loadError) }
            try ActivityRecorder.record(from: committed, to: &next)
            try repository.save(next)
            state = next
            committed = next
            saveError = nil
            if let message { lastStatusMessage = message }
            return true
        } catch {
            saveError = "Could not save changes. \(error.localizedDescription)"
            return false
        }
    }
}
