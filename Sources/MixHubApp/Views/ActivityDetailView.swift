import MixHubCore
import SwiftUI

struct ActivityDetailView: View {
    @Environment(HubStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let row: ReportRow
    let timeline: [ReportRow]
    let revision: UUID
    @State private var answer = ""
    @State private var taskID: UUID?
    @State private var queue = false
    @State private var error: String?
    private var event: ActivityEvent { row.event }
    private var current: WorkItem? { store.state.workItems.first { $0.id == event.task?.id } }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(event.outcome.label).font(.title2.bold())
                Spacer()
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(event.title).font(.headline).textSelection(.enabled)
                    Text(
                        "\(event.occurredAt.formatted()) · \(event.actor.label) · \(event.task?.project ?? "Unlinked")"
                    ).foregroundStyle(.secondary)
                    if let task = event.task {
                        Text("At the time · \(task.previous?.label ?? "New") → \(task.status.label)")
                        if let planned = task.plannedProvider {
                            Text("Previously planned · \(planned.defaultName) · \(task.plannedModel ?? "Unknown")")
                        }
                        if let current {
                            HStack {
                                Text("Now · \(current.title) · \(current.status.label)").lineLimit(2)
                                Spacer()
                                Button("Open task") {
                                    dismiss()
                                    store.focusedTaskID = current.id
                                    store.selectedSection = .tasksAndIdeas
                                }
                                if let id = current.projectID, store.project(for: id) != nil {
                                    Button("Open project") {
                                        dismiss()
                                        store.openProject(id)
                                    }
                                }
                            }
                        } else {
                            Text("Task removed").foregroundStyle(.secondary)
                        }
                    }
                    if let reason = event.reason { Text(reason) }
                    if let note = event.note, !note.isEmpty { Text(note).textSelection(.enabled) }
                    if let q = store.state.history.questions.first(where: { $0.id == event.questionID }) { question(q) }
                    if event.outcome == .usageStopped { usage }
                    if event.actor == .cli && event.outcome != .usageStopped {
                        Text("\(event.provider?.defaultName ?? "Unknown provider") · \(event.model ?? "Unknown model")")
                        Button("Open Agent") {
                            dismiss()
                            store.selectedSection = .agent
                        }
                    }
                    if event.outcome == .planningHeld {
                        Text("No execution attempt. Review subscription and Night Shift settings.")
                        Button("Open Night Shift") {
                            dismiss()
                            store.selectedSection = .nightShift
                        }
                    }
                    if let error { Text(error).foregroundStyle(.red) }
                    Divider()
                    Text("Timeline · all dates").font(.headline)
                    ForEach(timeline) { entry in
                        let e = entry.event
                        VStack(alignment: .leading) {
                            Text("\(e.occurredAt.formatted()) · \(e.outcome.label)").fontWeight(.medium)
                            Text("\(e.actor.label) · \(e.task?.project ?? "Unlinked") · \(e.title)").foregroundStyle(
                                .secondary)
                        }.font(.callout)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 8)
            }
        }.padding(24).frame(width: 570, height: 510)
    }

    @ViewBuilder private func question(_ q: InformationRequest) -> some View {
        Divider()
        Text(q.question).font(.headline).textSelection(.enabled)
        if !q.context.isEmpty { Text(q.context) }
        if let resolved = q.resolvedAt {
            Text(
                "\(q.answer == nil ? "Withdrawn" : "Answered") · \(resolved.formatted()) · \(q.resolvedBy?.label ?? "Unknown")"
            )
            if let answer = q.answer { Text(answer).textSelection(.enabled) }
        } else {
            Text("Opened \(q.openedAt, style: .relative) ago").foregroundStyle(.secondary)
            TextField("Your answer (local only)", text: $answer, axis: .vertical)
                .lineLimit(3...6).textFieldStyle(.roundedBorder)
            Text("Up to 2,000 characters. Keep secrets out of answers. No message will be sent.").font(.caption)
                .foregroundStyle(.secondary)
            Toggle("Queue for Night Shift instead of returning to backlog", isOn: $queue)
            HStack {
                Button("Withdraw question", role: .destructive) { save(.respond(q.id, answer: nil, queue: queue)) }
                Spacer()
                Button(queue ? "Save and queue" : "Save answer") { save(.respond(q.id, answer: answer, queue: queue)) }
                    .buttonStyle(.borderedProminent)
                    .disabled(answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    @ViewBuilder private var usage: some View {
        Divider()
        Text("Observed · \(event.provider?.defaultName ?? "Unknown provider") · \(event.model ?? "Unknown model")")
        if let requested = event.requestedModel { Text("Requested model · \(requested)") }
        if event.note?.isEmpty != false { Text("Last confirmed progress · Unknown") }
        Text("Reset · \(event.retryAt?.formatted() ?? "Unknown")")
        if let id = event.attemptID, row.resolution == "open" {
            if let retry = event.retryAt, retry <= Date() {
                Text("The expected reset time has passed. Check availability before resuming.")
            }
            Text("Check the provider before resuming. MixHub will not retry automatically.")
            if current != nil {
                Toggle("Queue for Night Shift instead of returning to backlog", isOn: $queue)
                Button("Resolve and mark done") { save(.resolve(id, queue: false, completed: true)) }
            } else {
                Picker("Link to task", selection: $taskID) {
                    Text("Choose a task").tag(nil as UUID?)
                    ForEach(store.state.workItems.filter { $0.status.actionable }) { task in
                        Text(task.title).tag(Optional(task.id))
                    }
                }
                if let taskID { Button("Link and pause task") { save(.link(id, task: taskID)) } }
                Button("Open Agent") {
                    dismiss()
                    store.selectedSection = .agent
                }
            }
            Button(queue ? "Resolve and queue" : "Mark resolved") { save(.resolve(id, queue: queue, completed: false)) }
                .buttonStyle(.borderedProminent)
        } else {
            Text("Resolved").foregroundStyle(.secondary)
        }
    }

    private func save(_ command: ReportCommand) {
        if store.perform(command, revision: revision) { dismiss() } else { error = store.saveError }
    }
}
