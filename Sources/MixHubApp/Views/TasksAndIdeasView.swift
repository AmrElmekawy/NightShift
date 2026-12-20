import MixHubCore
import SwiftUI

struct TasksAndIdeasView: View {
    @Environment(HubStore.self) private var store
    @State private var selectedKind: WorkItemKind? = nil
    @State private var selectedSource: TaskSourceKind? = nil
    @State private var searchText = ""
    @State private var showingAddSheet = false

    private var filteredItems: [WorkItem] {
        store.state.workItems.filter { item in
            if let focus = store.focusedTaskID, focus != item.id { return false }
            if let selectedKind, item.kind != selectedKind { return false }
            if let selectedSource, item.source != selectedSource { return false }
            if !searchText.isEmpty {
                let query = searchText.lowercased()
                let matchesTitle = item.title.lowercased().contains(query)
                let matchesDetails = item.details.lowercased().contains(query)
                let matchesRef = item.externalRef?.lowercased().contains(query) ?? false
                if !matchesTitle && !matchesDetails && !matchesRef { return false }
            }
            return true
        }
        .sorted { lhs, rhs in
            if lhs.status == .queuedForNightShift && rhs.status != .queuedForNightShift { return true }
            if lhs.status != .queuedForNightShift && rhs.status == .queuedForNightShift { return false }
            return lhs.createdAt > rhs.createdAt
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Tasks, Roadmap & Pending Ideas")
                        .font(.largeTitle.bold())
                    Text("Organize work across Local, GitHub, Jira, and Trello, and pick what runs tonight.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    showingAddSheet = true
                } label: {
                    Label("New Item", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
            }

            HStack(spacing: 12) {
                TextField("Search tasks, ideas, ticket IDs…", text: $searchText)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 280)

                Picker("Kind", selection: $selectedKind) {
                    Text("All Types").tag(WorkItemKind?.none)
                    ForEach(WorkItemKind.allCases) { kind in
                        Text(kind.label).tag(WorkItemKind?.some(kind))
                    }
                }
                .frame(width: 140)

                Picker("Source", selection: $selectedSource) {
                    Text("All Sources").tag(TaskSourceKind?.none)
                    ForEach(TaskSourceKind.allCases) { source in
                        Text(source.label).tag(TaskSourceKind?.some(source))
                    }
                }
                .frame(width: 140)

                Spacer()

                Text("\(filteredItems.count) items")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if store.focusedTaskID != nil {
                Button("Show all tasks") { store.focusedTaskID = nil }
            }
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(filteredItems) { item in
                        WorkItemRow(item: item)
                    }
                }
            }
        }
        .padding(24)
        .onDisappear { store.focusedTaskID = nil }
        .sheet(isPresented: $showingAddSheet) {
            AddWorkItemSheet()
        }
    }
}

private struct WorkItemRow: View {
    @Environment(HubStore.self) private var store
    let item: WorkItem

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Button {
                store.toggleNightShiftQueue(item.id)
            } label: {
                Image(systemName: item.status == .queuedForNightShift ? "moon.stars.fill" : "moon.stars")
                    .foregroundStyle(item.status == .queuedForNightShift ? .indigo : .secondary)
                    .font(.title3)
            }
            .buttonStyle(.borderless)
            .disabled(!item.status.actionable)
            .help(item.status == .queuedForNightShift ? "Remove from Night Shift" : "Queue for Night Shift")

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Image(systemName: item.kind.symbolName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(item.title)
                        .font(.headline)
                    if let project = store.project(for: item.projectID) {
                        Text(project.name)
                            .font(.caption2.weight(.medium))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.accentColor.opacity(0.12), in: Capsule())
                    }
                }
                if !item.details.isEmpty {
                    Text(item.details)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }

            Spacer()

            WorkItemActions(item: item)
            SourceBadge(source: item.source, externalRef: item.externalRef)

            Picker(
                "Tier",
                selection: Binding(
                    get: { item.tier },
                    set: { store.updateWorkItemTier(item.id, tier: $0) }
                )
            ) {
                ForEach(ModelTier.allCases) { tier in
                    Text(tier.label).tag(tier)
                }
            }
            .labelsHidden()
            .frame(width: 78)

            Button(role: .destructive) {
                store.deleteWorkItem(item.id)
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
        }
        .padding(14)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct AddWorkItemSheet: View {
    @Environment(HubStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var details = ""
    @State private var projectID: UUID? = nil
    @State private var kind: WorkItemKind = .task
    @State private var source: TaskSourceKind = .local
    @State private var externalRef = ""
    @State private var tier: ModelTier = .mid
    @State private var priority = 2
    @State private var queueForNightShift = true

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("New Task / Idea")
                .font(.title2.bold())

            Form {
                TextField("Title", text: $title)
                TextField("Details / Acceptance Criteria", text: $details, axis: .vertical)
                    .lineLimit(2...4)

                Picker("Project", selection: $projectID) {
                    Text("No Project (Inbox)").tag(UUID?.none)
                    ForEach(store.state.projects) { project in
                        Text(project.name).tag(UUID?.some(project.id))
                    }
                }
                .onChange(of: projectID) { _, newValue in
                    if let project = store.project(for: newValue) {
                        tier = project.defaultTier
                        source = project.source
                    }
                }

                Picker("Type", selection: $kind) {
                    ForEach(WorkItemKind.allCases) { kind in
                        Text(kind.label).tag(kind)
                    }
                }

                Picker("Source Board", selection: $source) {
                    ForEach(TaskSourceKind.allCases) { source in
                        Text(source.label).tag(source)
                    }
                }

                TextField("Ticket / Card Ref (e.g. JIRA-142, GH-18)", text: $externalRef)

                Picker("Model Tier", selection: $tier) {
                    ForEach(ModelTier.allCases) { tier in
                        Text("\(tier.label) — \(tier.subtitle)").tag(tier)
                    }
                }

                Picker("Priority", selection: $priority) {
                    Text("P1 (Finish First)").tag(1)
                    Text("P2 (Normal)").tag(2)
                    Text("P3 (Stretch)").tag(3)
                }

                Toggle("Queue for Tonight's Night Shift", isOn: $queueForNightShift)
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Save Item") {
                    store.addWorkItem(
                        title: title,
                        details: details,
                        projectID: projectID,
                        kind: kind,
                        source: source,
                        externalRef: externalRef,
                        tier: tier,
                        queueForNightShift: queueForNightShift,
                        priority: priority
                    )
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 520)
    }
}
