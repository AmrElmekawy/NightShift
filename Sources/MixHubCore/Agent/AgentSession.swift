import Foundation

public struct AgentError: LocalizedError, Sendable {
    public let errorDescription: String?
    public let retryAt: Date?
    public let failure: AgentFailure
    public init(_ message: String, failure: AgentFailure = .unknown, retryAt: Date? = nil) { self.retryAt = retryAt; errorDescription = message; self.failure = failure }
}

public struct AgentProposal: Sendable {
    public let base: HubState
    public let session: AgentSession

    @discardableResult
    public func commit(current: HubState, repository: any StateRepository) throws -> HubState {
        guard current == base else { throw AgentError("Workspace changed. Discard this draft and ask again.") }
        guard !session.changes.isEmpty else { throw AgentError("Nothing to apply.") }
        var next = session.state
        if session.calls.contains("reset") {
            guard session.changes.count == 1 else { throw AgentError("Reset must be reviewed separately.") }
            next.history = ReportHistory()
        } else {
            next.history = current.history
            let now = Date()
            for pending in session.pendingQuestions {
                guard let item = next.workItems.first(where: { $0.blockerID == pending.id && $0.id == pending.taskID }) else { continue }
                next.history.questions.append(InformationRequest(id: pending.id, taskID: item.id, question: pending.question,
                    context: pending.context, openedAt: now, openedBy: .agent))
            }
            try ActivityRecorder.record(from: current, to: &next, actor: .agent, now: now, provider: session.provider)
        }
        try repository.save(next)
        return next
    }
}

typealias Arguments = [String: Any]

extension Dictionary where Key == String, Value == Any {
    func uuid(_ key: String) -> UUID? { (self[key] as? String).flatMap(UUID.init(uuidString:)) }
    func string(_ key: String) -> String? { self[key] as? String }
    func flag(_ key: String) -> Bool? { self[key] as? Bool }
    var tier: ModelTier? { string("tier").flatMap(ModelTier.init(rawValue:)) }
}

/// One private turn. Each call succeeds in full or leaves the previous draft intact.
public struct AgentSession: Codable, Sendable {
    public private(set) var state: HubState
    public private(set) var changes: [String] = []
    public private(set) var destructive = false
    public private(set) var reviewers: [UUID: UUID] = [:]
    public private(set) var reviewerModels: [UUID: String] = [:]
    public private(set) var calls: [String] = []
    let provider: AIProviderKind?
    let report: AgentReport
    private(set) var pendingQuestions: [InformationRequest] = []
    let folder: String?
    private var engine: HubWorkspaceEngine { HubWorkspaceEngine() }

    public init(state: HubState, folder: String? = nil, provider: AIProviderKind? = nil, standalone: [ActivityEvent] = [], warnings: [String] = []) {
        self.provider = provider
        self.report = AgentReport(history: state.history, standalone: standalone, warnings: warnings)
        self.state = state
        self.state.history.events = []
        self.state.history.commandIDs = nil
        self.state.history.questions = []
        self.state.history.undated = []
        self.folder = folder
    }

    @discardableResult
    mutating func call(_ name: String, _ args: Arguments) throws -> String {
        guard let tool = AgentTool.catalog.first(where: { $0.name == name }) else { throw AgentError("Unknown tool.") }
        try tool.validate(args)
        guard calls.count < 100 else { throw AgentError("Turn limit reached.") }
        var next = self
        next.calls.append(name)
        let result: String
        if name == "workspace" {
            result = try next.read(args)
        } else if name == "activity_report" {
            result = try report.read(args)
        } else {
            guard !calls.contains("reset") else { throw AgentError("Review the reset before making further edits.") }
            let description = try next.mutate(name, args)
            let routing = next.engine.distributeNightShift(in: &next.state)
            next.reviewers = routing.reviewerMap
            next.reviewerModels = routing.reviewerModelMap
            if name == "project", args.flag("attachFolder") == true, let folder {
                next.changes.append(description + "\nFolder · \(folder)")
            } else {
                next.changes.append(description)
            }
            result =
                "Pending approval. \(description)\n\(routing.assignedCount)/\(routing.totalCount) queued items assigned."
        }
        self = next
        return result
    }

    private func project(_ args: Arguments) throws -> Project {
        guard let project = state.projects.first(where: { $0.id == args.uuid("projectID") }) else {
            throw AgentError("Use an existing projectID from workspace projects.")
        }
        return project
    }

    private func provider(_ args: Arguments) throws -> AIProvider {
        guard let value = state.providers.first(where: { $0.kind.rawValue == args.string("provider") }) else {
            throw AgentError("Unknown provider.")
        }
        return value
    }

    private mutating func mutate(_ name: String, _ args: Arguments) throws -> String {
        let action = args.string("action")
        let source = args.string("source").flatMap(TaskSourceKind.init(rawValue:))
        switch name {
        case "project":
            let target: Project
            if action == "create" {
                guard args["projectID"] == nil, let title = args.string("name"),
                    let created = engine.addProject(to: &state, name: title)
                else { throw AgentError("Create requires name and no ID.") }
                target = created
            } else {
                target = try project(args)
            }
            if action == "delete" {
                destructive = true
                engine.deleteProject(in: &state, projectID: target.id)
                return "Delete project “\(target.name)” (\(target.id)). Keep its tasks unlinked."
            }
            guard let index = state.projects.firstIndex(where: { $0.id == target.id }) else {
                throw AgentError("Missing project.")
            }
            if let name = args.string("name") { state.projects[index].name = name }
            if let summary = args.string("summary") { state.projects[index].summary = summary }
            if let source { state.projects[index].source = source }
            if let remote = args.string("remoteURL") { state.projects[index].remoteURL = remote }
            if let tier = args.tier { engine.updateProjectTier(in: &state, projectID: target.id, tier: tier) }
            if let key = args.string("provider") {
                let id = key == "auto" ? nil : try provider(args).id
                engine.updateProjectPreferredProvider(in: &state, projectID: target.id, providerID: id)
                if id == nil { engine.updateProjectPreferredModel(in: &state, projectID: target.id, modelID: nil) }
            }
            if let model = args.string("modelID") {
                let preferred = state.projects[index].preferredProviderID
                guard
                    model == "auto"
                        || state.providers.contains(where: {
                            (preferred == nil || $0.id == preferred) && $0.model(for: model)?.isEnabled == true
                        })
                else { throw AgentError("Choose an enabled model belonging to that provider.") }
                engine.updateProjectPreferredModel(
                    in: &state, projectID: target.id, modelID: model == "auto" ? nil : model)
            }
            var summary = try describe("project “\(target.name)” (\(target.id))", args)
            if args.flag("attachFolder") == true {
                guard let folder else { throw AgentError("Choose a folder in Agent before sending.") }
                engine.updateProjectLocalPath(in: &state, projectID: target.id, localPath: folder)
                summary += "\nAttach selected folder. " + (try scan(state.projects[index]))
            }
            return summary
        case "scan":
            return try scan(project(args))
        case "suggestions":
            let target = try project(args)
            let ids = Set((args["ids"] as? [String] ?? []).compactMap(UUID.init(uuidString:)))
            let suggestions = state.scanReports[target.id]?.actionableSuggestions.filter { ids.contains($0.id) } ?? []
            guard !ids.isEmpty, suggestions.count == ids.count else {
                throw AgentError("Use actionable IDs from the current report.")
            }
            if action == "dismiss" {
                for id in ids { engine.dismissSuggestion(in: &state, projectID: target.id, suggestionID: id) }
            } else {
                engine.acceptSuggestions(
                    in: &state, projectID: target.id, suggestionIDs: ids, queueForNightShift: action == "queue")
            }
            return "\(action?.capitalized ?? "") · \(target.name)\n" + suggestions.map(\.title).joined(separator: "\n")
        case "request_input":
            guard let id = args.uuid("itemID"), let question = args.string("question") else { throw AgentError("Choose a task and question.") }
            try ActivityRecorder.apply(.request(id, question, args.string("context") ?? ""), to: &state)
            let request = state.history.questions.removeLast()
            pendingQuestions.append(request)
            let title = state.workItems.first { $0.id == id }?.title ?? ""
            return "Pause “\(title)” (\(id)) for input\n\(request.question)\n\(request.context)"
        case "item":
            let item: WorkItem
            if args["projectID"] != nil { _ = try project(args) }
            if action == "create" {
                guard args["itemID"] == nil, let title = args.string("title"),
                    let created = engine.addWorkItem(to: &state, title: title, projectID: args.uuid("projectID"))
                else {
                    throw AgentError("Create requires title and no ID.")
                }
                item = created
            } else {
                guard let existing = state.workItems.first(where: { $0.id == args.uuid("itemID") }) else {
                    throw AgentError("Use an existing itemID from workspace tasks.")
                }
                item = existing
            }
            if action == "delete" {
                destructive = true
                engine.deleteWorkItem(in: &state, itemID: item.id)
                return "Delete \(item.kind.label) “\(item.title)” (\(item.id))"
            }
            guard let index = state.workItems.firstIndex(where: { $0.id == item.id }) else {
                throw AgentError("Missing task.")
            }
            if let title = args.string("title") { state.workItems[index].title = title }
            if let details = args.string("details") { state.workItems[index].details = details }
            if let ref = args.string("externalRef") { state.workItems[index].externalRef = ref }
            if let projectID = args.uuid("projectID") { state.workItems[index].projectID = projectID }
            if let kind = args.string("kind").flatMap(WorkItemKind.init(rawValue:)) {
                state.workItems[index].kind = kind
            }
            if let source { state.workItems[index].source = source }
            if let tier = args.tier { engine.updateWorkItemTier(in: &state, itemID: item.id, tier: tier) }
            if let priority = args["priority"] as? Int {
                engine.updateWorkItemPriority(in: &state, itemID: item.id, priority: priority)
            }
            if let status = args.string("status").flatMap(WorkItemStatus.init(rawValue:)) {
                guard !status.blocked, !item.status.blocked, item.status != .done || status == .backlog || status == .done else {
                    throw AgentError("Resolve blockers in Reports or reopen a completed task to backlog first.")
                }
                if item.status == .queuedForNightShift && status != item.status {
                    engine.toggleNightShiftQueue(in: &state, itemID: item.id)
                }
                engine.updateWorkItemStatus(in: &state, itemID: item.id, status: status)
            }
            return try describe("item “\(item.title)” (\(item.id))", args)
        case "provider", "model":
            return try configure(name, args)
        case "plan":
            if let budget = args["budget"] as? Int { state.nightShift.maxSessionBudgetPercent = budget }
            if let hour = args["hour"] as? Int { state.nightShift.startHour = hour }
            if let minute = args["minute"] as? Int { state.nightShift.startMinute = minute }
            if let enabled = args.flag("autoFailover") { state.nightShift.autoFailoverEnabled = enabled }
            if let enabled = args.flag("review") { state.nightShift.crossModelReviewEnabled = enabled }
            if let enabled = args.flag("autoSchedule") { state.nightShift.isAutoScheduleEnabled = enabled }
            return try describe("Redistribute Night Shift", args)
        case "refresh_clis":
            let paths = LocalEnvironmentDetector().detectAll()
            for i in state.providers.indices { state.providers[i].detectedCLIPath = paths[state.providers[i].kind] }
            return "Refresh local CLIs · Found " + paths.keys.map(\.rawValue).sorted().joined(separator: ", ")
        case "reset":
            destructive = true
            state = SeedData.makeStarterState(detectedCLIs: LocalEnvironmentDetector().detectAll())
            return "RESET · Replace all projects, tasks, reports and settings with starter data."
        default: throw AgentError("Unknown action.")
        }
    }

    private mutating func scan(_ project: Project) throws -> String {
        let report = LocalProjectScanner().scan(project: project)
        guard report.errorMessage == nil else {
            throw AgentError("Can't scan this project. Check the attached folder.")
        }
        engine.storeScanReport(report, in: &state)
        return "Scan \(project.name) · \(report.filesScanned) files. Use workspace report for findings."
    }

    private func describe(_ target: String, _ args: Arguments) throws -> String {
        let fields = args.filter { !["action", "projectID", "itemID"].contains($0.key) }
        var lines = [([args.string("action")?.capitalized, target].compactMap { $0 }).joined(separator: " ")]
        if let projectID = args.uuid("projectID"), let project = state.projects.first(where: { $0.id == projectID }) {
            lines.append("Project · \(project.name) (\(projectID))")
        }
        for key in fields.keys.sorted() {
            let data = try JSONSerialization.data(
                withJSONObject: fields[key]!, options: [.fragmentsAllowed, .withoutEscapingSlashes])
            lines.append("\(key) = \(String(decoding: data, as: UTF8.self))")
        }
        return lines.joined(separator: "\n")
    }
}

extension AgentSession {
    private mutating func configure(_ name: String, _ args: Arguments) throws -> String {
        let p = try provider(args)
        if name == "provider" {
            guard (args.tier != nil) == (args.flag("tierEnabled") != nil) else {
                throw AgentError("Supply tier and tierEnabled together.")
            }
            if let tier = args.tier, let enabled = args.flag("tierEnabled"), p.supports(tier) != enabled {
                guard enabled || p.supportedTiers.count > 1 else { throw AgentError("Keep one tier enabled.") }
                engine.toggleProviderTier(in: &state, providerID: p.id, tier: tier)
            }
            if let enabled = args.flag("enabled") {
                engine.setProviderEnabled(in: &state, providerID: p.id, enabled: enabled)
            }
            if let remaining = args["remaining"] as? Int {
                engine.setProviderRemaining(in: &state, providerID: p.id, percent: remaining)
            }
            if let reserve = args["reserve"] as? Int {
                engine.setProviderReserve(in: &state, providerID: p.id, percent: reserve)
            }
            if let cooldown = args.flag("cooldown"), cooldown != p.quota.isCoolingDown(at: Date()) {
                engine.toggleCooldown(in: &state, providerID: p.id)
            }
            return try describe(p.displayName, args)
        }
        if args.string("action") == "add" {
            guard let title = args.string("name"), let tier = args.tier,
                let model = engine.addModel(
                    to: &state, providerID: p.id, displayName: title,
                    cliModelFlag: args.string("cliFlag"), tier: tier,
                    makeDefaultForTier: args.flag("makeDefault") ?? false)
            else { throw AgentError("Add requires name and tier.") }
            return try describe("model \(model.displayName) (\(model.id))", args)
        }
        guard let model = p.model(for: args.string("modelID")) else {
            throw AgentError("Unknown modelID for this provider.")
        }
        let action = args.string("action")
        guard !model.isEnabled || p.enabledModels.count > 1 || !["remove", "disable"].contains(action) else {
            throw AgentError("Keep one model enabled.")
        }
        switch action {
        case "remove":
            destructive = true
            engine.removeModel(in: &state, providerID: p.id, modelID: model.id)
        case "default": engine.setDefaultModelForTier(in: &state, providerID: p.id, modelID: model.id)
        case "enable", "disable":
            if model.isEnabled != (action == "enable") {
                engine.toggleModelEnabled(in: &state, providerID: p.id, modelID: model.id)
            }
        default: throw AgentError("Unknown model action.")
        }
        return try describe("model \(model.displayName)", args)
    }

    private func read(_ args: Arguments) throws -> String {
        func json<T: Encodable>(_ value: T) throws -> String {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            return String(decoding: try encoder.encode(value), as: UTF8.self)
        }
        switch args.string("section") {
        case "overview":
            return try json([
                "projects": state.projects.count, "items": state.workItems.count,
                "queued": state.workItems.filter { $0.status == .queuedForNightShift }.count,
                "providers": state.providers.count, "folderSelected": folder == nil ? 0 : 1,
            ])
        case "projects":
            return try state.projects.map { project in
                var copy = project
                copy.localPath = project.localPath == nil ? nil : "attached"
                copy.remoteURL = nil
                return try json(copy)
            }.joined(separator: "\n")
        case "providers":
            return try state.providers.map { provider in
                var copy = provider
                copy.detectedCLIPath = provider.isCLIInstalled ? "installed" : nil
                return "\(provider.wasteUrgency().label) " + (try json(copy))
            }.joined(separator: "\n")
        case "report":
            let target = try project(args)
            guard var report = state.scanReports[target.id] else { return "No scan yet." }
            report.scannedPath = ""
            if report.errorMessage != nil { report.errorMessage = "Folder unavailable." }
            return try json(report)
        case "tasks":
            let filtered = state.workItems.filter { item in
                (args["projectID"] == nil || item.projectID == args.uuid("projectID"))
                    && (args["status"] == nil || item.status.rawValue == args.string("status"))
            }
            let offset = args["offset"] as? Int ?? 0
            return "Total \(filtered.count)\n" + (try json(Array(filtered.dropFirst(offset).prefix(50))))
        case "plan":
            let decisions = QuotaScheduler().distribute(
                items: state.workItems, providers: state.providers,
                projects: state.projects, plan: state.nightShift)
            let rows = state.workItems.compactMap { item -> String? in
                guard let decision = decisions[item.id] else { return nil }
                let builder = state.providers.first { $0.id == decision.providerID }?.displayName ?? "Unassigned"
                let reviewer = state.providers.first { $0.id == decision.reviewerProviderID }?.displayName ?? "None"
                return
                    "\(item.title) · \(builder) \(decision.modelName ?? "") · \(decision.reason) · Review \(reviewer) \(decision.reviewerModelName ?? "")"
            }
            return try json(state.nightShift) + "\nRouting preview\n" + rows.joined(separator: "\n")
        default:
            return
                "Local scanner and CLI detection available. Live quota probes, GitHub, Jira, Trello sync and autonomous code execution are planned only."
        }
    }
}
