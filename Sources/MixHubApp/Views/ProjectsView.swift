import MixHubCore
import SwiftUI

struct ProjectsView: View {
    @Environment(HubStore.self) private var store
    @State private var showingAddSheet = false

    private var selectedProject: Project? {
        if let id = store.selectedProjectID, let match = store.project(for: id) {
            return match
        }
        return store.state.projects.first
    }

    var body: some View {
        HSplitView {
            // Left: Project Picker List
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Projects")
                        .font(.title2.bold())
                    Spacer()
                    Button {
                        showingAddSheet = true
                    } label: {
                        Label("Add", systemImage: "plus")
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                .padding(.horizontal, 14)
                .padding(.top, 16)

                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(store.state.projects) { project in
                            ProjectListItemRow(
                                project: project,
                                isSelected: selectedProject?.id == project.id
                            )
                            .onTapGesture {
                                store.selectedProjectID = project.id
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 14)
                }
            }
            .frame(minWidth: 250, idealWidth: 280, maxWidth: 340)
            .background(Color(nsColor: .windowBackgroundColor))

            // Right: Selected Project Detail Workspace
            Group {
                if let project = selectedProject {
                    ProjectDetailView(project: project)
                } else {
                    ContentUnavailableView(
                        "Select or Add a Project",
                        systemImage: "folder.badge.plus",
                        description: Text("Add a local project folder to scan for bugs, TODOs, and Night Shift tasks.")
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .sheet(isPresented: $showingAddSheet) {
            AddProjectSheet()
        }
    }
}

private struct ProjectListItemRow: View {
    @Environment(HubStore.self) private var store
    let project: Project
    let isSelected: Bool

    var body: some View {
        let suggestionCount = store.actionableSuggestionCount(for: project.id)
        let openTasks = store.itemCount(for: project.id)

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: project.localPath != nil ? "folder.fill" : "folder")
                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                Text(project.name)
                    .font(.headline)
                    .lineLimit(1)
                Spacer()
                TierBadge(tier: project.defaultTier)
            }

            HStack(spacing: 8) {
                Text("\(openTasks) tasks")
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                if store.isScanning(projectID: project.id) {
                    Text("Scanning…")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.blue)
                } else if suggestionCount > 0 {
                    Label("\(suggestionCount) suggested", systemImage: "sparkles")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.orange)
                }

                Spacer()
                SourceBadge(source: project.source)
            }
        }
        .padding(11)
        .background(
            isSelected ? Color.accentColor.opacity(0.14) : Color(nsColor: .controlBackgroundColor),
            in: RoundedRectangle(cornerRadius: 10)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(isSelected ? Color.accentColor.opacity(0.45) : Color.clear, lineWidth: 1)
        )
        .contentShape(Rectangle())
    }
}

private struct AddProjectSheet: View {
    @Environment(HubStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var summary = ""
    @State private var localPath = ""
    @State private var remoteURL = ""
    @State private var source: TaskSourceKind = .local
    @State private var defaultTier: ModelTier = .mid
    @State private var preferredProviderID: UUID? = nil
    @State private var preferredModelID: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Add Project")
                .font(.title2.bold())

            Text("Attach a local folder to automatically scan for bugs, TODOs, roadmaps, and recommended Night Shift tasks.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Form {
                TextField("Project Name", text: $name)
                TextField("Short Summary", text: $summary)

                HStack {
                    TextField("Local Folder Path (recommended)", text: $localPath)
                    Button("Choose…") {
                        if let picked = store.pickLocalFolder() {
                            localPath = picked
                            if name.isEmpty {
                                name = URL(fileURLWithPath: picked).lastPathComponent
                            }
                        }
                    }
                }

                TextField("Git / Board URL (optional)", text: $remoteURL)

                Picker("Primary Source", selection: $source) {
                    ForEach(TaskSourceKind.allCases) { kind in
                        Text(kind.label).tag(kind)
                    }
                }

                Picker("Default Model Tier", selection: $defaultTier) {
                    ForEach(ModelTier.allCases) { tier in
                        Text("\(tier.label) — \(tier.subtitle)").tag(tier)
                    }
                }

                Picker("Preferred Subscription", selection: $preferredProviderID) {
                    Text("Auto (Expiry-First)").tag(UUID?.none)
                    ForEach(store.state.providers) { provider in
                        Text(provider.displayName).tag(UUID?.some(provider.id))
                    }
                }
                .onChange(of: preferredProviderID) { _, newProviderID in
                    if let modelID = preferredModelID, let newProviderID {
                        let owned = store.provider(for: newProviderID)?.model(for: modelID) != nil
                        if !owned { preferredModelID = nil }
                    }
                }

                Picker("Preferred Model", selection: $preferredModelID) {
                    if let provider = store.provider(for: preferredProviderID) {
                        let fallbackName = provider.defaultModel(for: defaultTier)?.displayName ?? "Tier Default"
                        Text("Auto (\(fallbackName))").tag(String?.none)
                        ForEach(provider.enabledModels) { model in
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
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button(localPath.isEmpty ? "Create Project" : "Create & Scan Project") {
                    store.addProject(
                        name: name,
                        summary: summary,
                        localPath: localPath,
                        remoteURL: remoteURL,
                        source: source,
                        defaultTier: defaultTier,
                        preferredProviderID: preferredProviderID,
                        preferredModelID: preferredModelID
                    )
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 540)
    }
}
