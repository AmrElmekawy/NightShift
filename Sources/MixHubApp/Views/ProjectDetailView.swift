import MixHubCore
import SwiftUI

struct ProjectDetailView: View {
    @Environment(HubStore.self) private var store
    let project: Project

    @State private var selectedSuggestionIDs: Set<UUID> = []
    @State private var newTaskTitle = ""
    @State private var newTaskKind: WorkItemKind = .task
    @State private var newTaskTier: ModelTier = .mid
    @State private var queueNewTaskForNightShift = true

    private var report: ProjectScanReport? {
        store.scanReport(for: project.id)
    }

    private var projectTasks: [WorkItem] {
        store.workItems(for: project.id)
    }

    private var queuedProjectTasksCount: Int {
        projectTasks.filter { $0.status == .queuedForNightShift }.count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                headerCard
                Button("Project reports") { store.showReports(project: project.id) }
                scanReportSection
                projectTasksSection
            }
            .padding(22)
        }
        .onAppear {
            newTaskTier = project.defaultTier
            pruneSelection()
        }
        .onChange(of: project.id) { _, _ in
            selectedSuggestionIDs.removeAll()
            newTaskTier = project.defaultTier
        }
        .onChange(of: report?.scannedAt) { _, _ in
            pruneSelection()
        }
    }

    // MARK: - Project Header

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text(project.name)
                            .font(.title.bold())
                        SourceBadge(source: project.source)
                        TierBadge(tier: project.defaultTier)
                    }

                    if !project.summary.isEmpty {
                        Text(project.summary)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    HStack(spacing: 8) {
                        if let path = project.localPath {
                            Label(path, systemImage: "folder.fill")
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Button("Change") {
                                store.attachLocalFolder(to: project.id)
                            }
                            .buttonStyle(.link)
                            .font(.caption)
                        } else {
                            Label("No local folder attached", systemImage: "folder.badge.questionmark")
                                .font(.caption)
                                .foregroundStyle(.orange)
                            Button("Attach Folder & Scan") {
                                store.attachLocalFolder(to: project.id)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                }

                Spacer()

                HStack(spacing: 8) {
                    Button {
                        store.scanProject(project.id)
                    } label: {
                        if store.isScanning(projectID: project.id) {
                            HStack(spacing: 6) {
                                ProgressView()
                                    .controlSize(.small)
                                Text("Scanning…")
                            }
                        } else {
                            Label("Scan Project", systemImage: "sparkle.magnifyingglass")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(project.localPath == nil || store.isScanning(projectID: project.id))

                    Button(role: .destructive) {
                        store.deleteProject(project.id)
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.bordered)
                    .help("Remove project")
                }
            }

            Divider()

            HStack(spacing: 16) {
                HStack(spacing: 6) {
                    Text("Tier:")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    Picker(
                        "Tier",
                        selection: Binding(
                            get: { project.defaultTier },
                            set: { store.updateProjectTier(project.id, tier: $0) }
                        )
                    ) {
                        ForEach(ModelTier.allCases) { tier in
                            Text(tier.label).tag(tier)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 170)
                }

                HStack(spacing: 6) {
                    Text("Provider:")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    Picker(
                        "Preferred",
                        selection: Binding<UUID?>(
                            get: { project.preferredProviderID },
                            set: { store.updateProjectPreferredProvider(project.id, providerID: $0) }
                        )
                    ) {
                        Text("Auto (Expiry-First)").tag(UUID?.none)
                        ForEach(store.state.providers) { provider in
                            Text(provider.displayName).tag(UUID?.some(provider.id))
                        }
                    }
                    .frame(width: 165)
                }

                HStack(spacing: 6) {
                    Text("Model:")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    Picker(
                        "Model",
                        selection: Binding<String?>(
                            get: { project.preferredModelID },
                            set: { store.updateProjectPreferredModel(project.id, modelID: $0) }
                        )
                    ) {
                        if let chosenProvider = store.provider(for: project.preferredProviderID) {
                            let defaultName = chosenProvider.defaultModel(for: project.defaultTier)?.displayName ?? "Tier Default"
                            Text("Auto (\(defaultName))").tag(String?.none)
                            ForEach(chosenProvider.enabledModels) { model in
                                Text("\(model.displayName) [\(model.tier.label)]").tag(String?.some(model.id))
                            }
                        } else {
                            Text("Auto (By Tier)").tag(String?.none)
                            ForEach(store.state.providers) { provider in
                                ForEach(provider.enabledModels) { model in
                                    Text("\(provider.displayName) · \(model.displayName)").tag(String?.some(model.id))
                                }
                            }
                        }
                    }
                    .frame(width: 195)
                }

                Spacer()
            }
        }
        .padding(16)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Suggested Tasks Report

    private var scanReportSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Suggested Tasks Report", systemImage: "doc.text.magnifyingglass")
                    .font(.headline)

                if let report, report.errorMessage == nil {
                    Text("• \(report.filesScanned) files scanned")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()

                if let report, !report.actionableSuggestions.isEmpty {
                    let allSelected = selectedSuggestionIDs.count == report.actionableSuggestions.count
                    Button(allSelected ? "Clear Selection" : "Select All (\(report.actionableSuggestions.count))") {
                        if allSelected {
                            selectedSuggestionIDs.removeAll()
                        } else {
                            selectedSuggestionIDs = Set(report.actionableSuggestions.map(\.id))
                        }
                    }
                    .buttonStyle(.link)
                    .font(.caption)
                }
            }

            if store.isScanning(projectID: project.id) {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Inspecting repository for bugs, TODOs, roadmaps, and missing tests…")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
            } else if let report {
                if let errorMessage = report.errorMessage {
                    HStack(spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Text(errorMessage)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Attach Folder") {
                            store.attachLocalFolder(to: project.id)
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding(14)
                    .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        // Detected stack & repo health pills
                        HStack(spacing: 8) {
                            ForEach(report.detectedStacks, id: \.self) { stack in
                                Label(stack, systemImage: "cpu")
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.blue.opacity(0.14), in: Capsule())
                                    .foregroundStyle(.blue)
                            }
                            if let branch = report.gitBranch {
                                Label("git: \(branch)", systemImage: "arrow.triangle.branch")
                                    .font(.caption2.monospaced())
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.secondary.opacity(0.12), in: Capsule())
                            }
                            Label(
                                report.hasTests ? "Tests found" : "No tests detected",
                                systemImage: report.hasTests ? "checkmark.shield.fill" : "exclamationmark.shield"
                            )
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background((report.hasTests ? Color.green : Color.orange).opacity(0.14), in: Capsule())
                            .foregroundStyle(report.hasTests ? .green : .orange)

                            Spacer()
                        }

                        if report.actionableSuggestions.isEmpty {
                            HStack(spacing: 8) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                                Text("All scanned recommendations are handled or no issues were flagged.")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 6)
                        } else {
                            VStack(spacing: 8) {
                                ForEach(report.actionableSuggestions) { suggestion in
                                    SuggestedTaskRow(
                                        suggestion: suggestion,
                                        isSelected: selectedSuggestionIDs.contains(suggestion.id),
                                        onToggle: {
                                            if selectedSuggestionIDs.contains(suggestion.id) {
                                                selectedSuggestionIDs.remove(suggestion.id)
                                            } else {
                                                selectedSuggestionIDs.insert(suggestion.id)
                                            }
                                        },
                                        onDismiss: {
                                            selectedSuggestionIDs.remove(suggestion.id)
                                            store.dismissSuggestion(projectID: project.id, suggestionID: suggestion.id)
                                        }
                                    )
                                }
                            }

                            HStack(spacing: 10) {
                                Text("\(selectedSuggestionIDs.count) selected")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Button {
                                    let ids = selectedSuggestionIDs
                                    selectedSuggestionIDs.removeAll()
                                    store.acceptSuggestions(
                                        projectID: project.id,
                                        suggestionIDs: ids,
                                        queueForNightShift: false
                                    )
                                } label: {
                                    Label("Add to Project Backlog", systemImage: "plus.circle")
                                }
                                .buttonStyle(.bordered)
                                .disabled(selectedSuggestionIDs.isEmpty)

                                Button {
                                    let ids = selectedSuggestionIDs
                                    selectedSuggestionIDs.removeAll()
                                    store.acceptSuggestions(
                                        projectID: project.id,
                                        suggestionIDs: ids,
                                        queueForNightShift: true
                                    )
                                } label: {
                                    Label("Add Selected to Night Shift (\(selectedSuggestionIDs.count))", systemImage: "moon.stars.fill")
                                }
                                .buttonStyle(.borderedProminent)
                                .disabled(selectedSuggestionIDs.isEmpty)
                            }
                            .padding(.top, 4)
                        }
                    }
                    .padding(14)
                    .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
                }
            } else {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Run a scan to get automatic task & bug recommendations")
                            .font(.subheadline.weight(.medium))
                        Text("Reads local files only (zero AI tokens): detects FIXME/BUG/TODO comments, roadmaps, missing tests, and oversized files.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if project.localPath != nil {
                        Button {
                            store.scanProject(project.id)
                        } label: {
                            Label("Scan Now", systemImage: "sparkle.magnifyingglass")
                        }
                        .buttonStyle(.borderedProminent)
                    } else {
                        Button {
                            store.attachLocalFolder(to: project.id)
                        } label: {
                            Label("Attach Folder & Scan", systemImage: "folder.badge.plus")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .padding(14)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
            }
        }
    }

    // MARK: - Project Tasks & Night Shift Selection

    private var projectTasksSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Project Tasks (\(projectTasks.count))", systemImage: "checklist")
                    .font(.headline)
                Text("• \(queuedProjectTasksCount) marked for Night Shift")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(queuedProjectTasksCount > 0 ? .indigo : .secondary)
                Spacer()
                if queuedProjectTasksCount > 0 {
                    Button {
                        store.selectedSection = .nightShift
                    } label: {
                        Label("Review Night Shift Plan", systemImage: "moon.stars.fill")
                    }
                    .buttonStyle(.link)
                    .font(.caption)
                }
            }

            // Quick add task directly to this project
            HStack(spacing: 8) {
                TextField("Add a task or bug for \(project.name)…", text: $newTaskTitle)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(addQuickTask)

                Picker("Type", selection: $newTaskKind) {
                    ForEach(WorkItemKind.allCases) { kind in
                        Text(kind.label).tag(kind)
                    }
                }
                .labelsHidden()
                .frame(width: 96)

                Picker("Tier", selection: $newTaskTier) {
                    ForEach(ModelTier.allCases) { tier in
                        Text(tier.label).tag(tier)
                    }
                }
                .labelsHidden()
                .frame(width: 78)

                Toggle("Night Shift", isOn: $queueNewTaskForNightShift)
                    .toggleStyle(.checkbox)
                    .font(.caption)

                Button("Add", action: addQuickTask)
                    .buttonStyle(.borderedProminent)
                    .disabled(newTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if projectTasks.isEmpty {
                ContentUnavailableView(
                    "No tasks added to \(project.name) yet",
                    systemImage: "checklist",
                    description: Text("Select suggestions from the scan report above or add a task manually.")
                )
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
            } else {
                VStack(spacing: 8) {
                    ForEach(projectTasks) { item in
                        ProjectTaskCheckboxRow(item: item)
                    }
                }
            }
        }
    }

    private func addQuickTask() {
        guard !newTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        store.addWorkItem(
            title: newTaskTitle,
            projectID: project.id,
            kind: newTaskKind,
            source: project.source,
            tier: newTaskTier,
            queueForNightShift: queueNewTaskForNightShift
        )
        newTaskTitle = ""
    }

    private func pruneSelection() {
        let validIDs = Set((report?.actionableSuggestions ?? []).map(\.id))
        selectedSuggestionIDs = selectedSuggestionIDs.intersection(validIDs)
    }
}

private struct SuggestedTaskRow: View {
    let suggestion: SuggestedTask
    let isSelected: Bool
    let onToggle: () -> Void
    let onDismiss: () -> Void

    private var categoryColor: Color {
        switch suggestion.category {
        case .bug: .red
        case .roadmap: .purple
        case .todo: .blue
        case .testing: .teal
        case .refactor: .orange
        case .hygiene: .gray
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Button(action: onToggle) {
                Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                    .font(.title3)
                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
            }
            .buttonStyle(.plain)
            .padding(.top, 2)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Label(suggestion.category.label, systemImage: suggestion.category.symbolName)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(categoryColor.opacity(0.15), in: Capsule())
                        .foregroundStyle(categoryColor)

                    Text(suggestion.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                }

                HStack(spacing: 8) {
                    Text(suggestion.details)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    if let ref = suggestion.fileReference {
                        Text(ref)
                            .font(.caption2.monospaced())
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 4))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Spacer()

            TierBadge(tier: suggestion.recommendedTier)

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .help("Dismiss suggestion")
        }
        .padding(10)
        .background(
            isSelected ? Color.accentColor.opacity(0.08) : Color(nsColor: .windowBackgroundColor).opacity(0.65),
            in: RoundedRectangle(cornerRadius: 9)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9)
                .strokeBorder(isSelected ? Color.accentColor.opacity(0.35) : Color.secondary.opacity(0.12), lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture(perform: onToggle)
    }
}

private struct ProjectTaskCheckboxRow: View {
    @Environment(HubStore.self) private var store
    let item: WorkItem

    private var isQueued: Bool {
        item.status == .queuedForNightShift
    }

    var body: some View {
        HStack(spacing: 12) {
            Button {
                store.toggleNightShiftQueue(item.id)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: isQueued ? "checkmark.square.fill" : "square")
                        .font(.title3)
                        .foregroundStyle(isQueued ? .indigo : .secondary)
                }
            }
            .buttonStyle(.plain)
            .disabled(!item.status.actionable)
            .help(isQueued ? "Remove from Night Shift" : "Mark for Night Shift")

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Image(systemName: item.kind.symbolName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(item.title)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                    if let ref = item.externalRef {
                        Text(ref)
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }
                if isQueued, let reason = item.routingReason {
                    Text(reason)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                } else if !item.details.isEmpty {
                    Text(item.details)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            WorkItemActions(item: item)
            if isQueued, let assigned = store.provider(for: item.assignedProviderID) {
                let badgeText = item.assignedModelName ?? assigned.displayName
                Label(badgeText, systemImage: assigned.kind.symbolName)
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(assigned.kind.accentColor.opacity(0.14), in: Capsule())
                    .foregroundStyle(assigned.kind.accentColor)
            } else if isQueued {
                Text("Night Shift")
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color.indigo.opacity(0.14), in: Capsule())
                    .foregroundStyle(.indigo)
            }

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
            .frame(width: 74)

            Button(role: .destructive) {
                store.deleteWorkItem(item.id)
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
        }
        .padding(12)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(isQueued ? Color.indigo.opacity(0.3) : Color.clear, lineWidth: 1)
        )
    }
}
