import MixHubCore
import SwiftUI

struct WorkItemActions: View {
    @Environment(HubStore.self) private var store
    let item: WorkItem
    @State private var action: Outcome?
    @State private var revision = UUID()

    var body: some View {
        Menu {
            if item.status == .done {
                Button("Reopen in backlog") { store.perform(.reopen(item.id)) }
            } else if item.status.blocked {
                Button("Review in Reports") {
                    let event = (store.state.history.events + store.reports.standalone).first {
                        $0.outcome == .inputRequested && $0.questionID == item.blockerID
                            || $0.outcome == .usageStopped && $0.attemptID == item.blockerID
                    }
                    store.showReports(attention: item.status == .waitingForInput, event: event?.id)
                }
            } else {
                Button("Mark done…") { present(.completed) }
                Button("Request input…") { present(.inputRequested) }
                Button("Record usage stop…") { present(.usageStopped) }
            }
        } label: {
            Text(item.status.label).lineLimit(1)
        }
        .fixedSize()
        .accessibilityLabel("Actions for \(item.title), \(item.status.label)")
        .sheet(isPresented: Binding(get: { action != nil }, set: { if !$0 { action = nil } })) {
            if let action { RecordActivityView(item: item, action: action, revision: revision) }
        }
    }

    private func present(_ kind: Outcome) {
        revision = store.state.history.revision
        action = kind
    }
}

private struct RecordActivityView: View {
    @Environment(HubStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let item: WorkItem
    let action: Outcome
    let revision: UUID
    @State private var question = ""
    @State private var note = ""
    @State private var provider: AIProviderKind?
    @State private var model: String?
    @State private var knownReset = false
    @State private var reset = Date()
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(item.title).font(.title2.bold()).lineLimit(3)
            if action == .inputRequested {
                TextField("What do you need to know?", text: $question, axis: .vertical).lineLimit(2...4)
                Text("This task will leave Night Shift until you answer or withdraw the question.")
            }
            if action == .usageStopped {
                Text("Confirm an actual usage limit. Record only what you know about the attempt.")
                Picker("Provider", selection: $provider) {
                    Text("Unknown").tag(nil as AIProviderKind?)
                    ForEach(store.state.providers) { p in Text(p.displayName).tag(Optional(p.kind)) }
                }.onChange(of: provider) { model = nil }
                if let p = store.state.providers.first(where: { $0.kind == provider }) {
                    Picker("Model", selection: $model) {
                        Text("Unknown").tag(nil as String?)
                        ForEach(p.availableModels) { m in Text(m.displayName).tag(Optional(m.displayName)) }
                    }
                }
                Toggle("I know the reset time", isOn: $knownReset)
                if knownReset { DatePicker("Reset", selection: $reset) }
            }
            TextField(
                action == .completed
                    ? "Result (optional)"
                    : action == .usageStopped ? "Last confirmed progress (optional)" : "Context (optional)",
                text: $note, axis: .vertical
            ).lineLimit(3...6)
            Text("Notes stay on this Mac. Avoid entering secrets.").font(.caption).foregroundStyle(.secondary)
            if let error { Text(error).foregroundStyle(.red) }
            HStack {
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button(
                    action == .completed
                        ? "Mark done" : action == .inputRequested ? "Request input" : "Record usage stop"
                ) {
                    let command: ReportCommand =
                        switch action {
                        case .inputRequested: .request(item.id, question, note)
                        case .usageStopped: .stop(item.id, provider, model, note, knownReset ? reset : nil)
                        default: .complete(item.id, note)
                        }
                    if store.perform(command, revision: revision) { dismiss() } else { error = store.saveError }
                }.keyboardShortcut(.defaultAction)
            }
        }.textFieldStyle(.roundedBorder).padding(24).frame(width: 470)
    }
}
