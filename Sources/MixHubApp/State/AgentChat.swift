import Foundation
import MixHubCore
import Observation

struct ChatLine: Identifiable {
    let id = UUID()
    let author: String
    let text: String
    var calls: [String] = []
    var fromUser: Bool { author == "You" }
}

@MainActor @Observable
final class AgentChat {
    var kind: AIProviderKind = LocalEnvironmentDetector().detectCLIPath(for: .codex) != nil ? .codex : .claude
    var selectedModelFlag: String? = nil
    var prompt = ""
    var folder: String?
    var messages: [ChatLine] = []
    var proposal: AgentProposal?
    var error: String?
    var startedAt: Date?
    private var task: Task<Void, Never>?
    private var turnID: UUID?
    weak var reports: ReportStore?
    private var cancellation: (() -> Void)?
    private let client: any AgentClient

    init(client: any AgentClient = LocalAgentClient()) { self.client = client }

    var running: Bool { task != nil }
    var busy: Bool { running || proposal != nil }

    func send(state: HubState, selectedProjectID: UUID?) {
        let question = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !busy, !question.isEmpty else { return }
        let id = UUID()
        turnID = id
        startedAt = Date()
        let history = messages.suffix(8).map { "\($0.author): \($0.text.prefix(2000))" }.joined(separator: "\n")
        let request =
            "Selected projectID: \(selectedProjectID?.uuidString ?? "none")\nPrior conversation:\n\(history)\nLatest user request:\n\(question)"
        messages.append(ChatLine(author: "You", text: question))
        prompt = ""
        error = nil
        let selected = folder
        folder = nil
        let modelFlag = selectedModelFlag
        let authorLabel: String = {
            guard let modelFlag,
                  let provider = state.providers.first(where: { $0.kind == kind }),
                  let model = provider.availableModels.first(where: { $0.cliModelFlag == modelFlag })
            else { return kind.defaultName }
            return "\(kind.defaultName) · \(model.displayName)"
        }()
        let generation = state.history.generation
        let record: @MainActor (AgentFailure, Date?) -> Void = { [weak reports, kind] failure, retry in
            reports?.record(failure.event(id: id, provider: kind, requestedModel: modelFlag, retryAt: retry), generation: generation)
        }
        cancellation = { record(.cancelled, nil) }
        var active = client
        if var local = client as? LocalAgentClient {
            local.standalone = reports?.standalone ?? []
            local.reportWarnings = reports?.warning.map { [$0] } ?? []
            active = local
        }
        task = Task { [weak self, client = active, kind, modelFlag, authorLabel] in
            defer {
                if self?.turnID == id {
                    self?.cancellation = nil
                    self?.task = nil
                    self?.startedAt = nil
                }
            }
            do {
                let reply = try await client.ask(
                    request, using: kind, modelFlag: modelFlag, state: state, folder: selected)
                guard let self, turnID == id else { return }
                messages.append(ChatLine(author: authorLabel, text: reply.text, calls: reply.calls))
                proposal = reply.proposal
            } catch {
                guard let self, turnID == id else { return }
                let failure = error as? AgentError
                record(failure?.failure ?? .unknown, failure?.retryAt)
                self.error = error.localizedDescription
                self.prompt = question
                self.folder = selected
                messages.append(ChatLine(author: "MixHub", text: "Request failed. Nothing was applied."))
            }
        }
    }

    func stop() {
        cancellation?()
        cancellation = nil
        turnID = nil
        task?.cancel()
        task = nil
        startedAt = nil
        messages.append(ChatLine(author: "MixHub", text: "Stopped. Nothing was applied."))
    }

    func resolve(_ store: HubStore, apply: Bool) {
        guard let proposal else { return }
        do {
            if apply { try store.applyAgentProposal(proposal) }
            messages.append(
                ChatLine(
                    author: "MixHub",
                    text: apply ? "Applied \(proposal.session.changes.count) changes." : "Draft discarded."))
            self.proposal = nil
            error = nil
        } catch { self.error = error.localizedDescription }
    }

    func clear() {
        guard !busy else { return }
        messages = []
        prompt = ""
        error = nil
        folder = nil
    }
}
