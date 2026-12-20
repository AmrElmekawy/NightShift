import MixHubCore
import SwiftUI

struct ProjectsView: View {
    @Environment(HubStore.self) private var store
    @State private var showingAddSheet = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Projects")
                        .font(.largeTitle.bold())
                    Text("Assign a default AI model tier (High / Mid / Low) and optional preferred subscription per project.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    showingAddSheet = true
                } label: {
                    Label("Add Project", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
            }

            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(store.state.projects) { project in
                        ProjectRowCard(project: project)
                    }
                }
            }
        }
        .padding(24)
        .sheet(isPresented: $showingAddSheet) {
            AddProjectSheet()
        }
    }
}

private struct ProjectRowCard: View {
    @Environment(HubStore.self) private var store
    let project: Project

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(project.name)
                            .font(.headline)
                        SourceBadge(source: project.source)
                        Text("\(store.itemCount(for: project.id)) open items")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if !project.summary.isEmpty {
                        Text(project.summary)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    if let path = project.localPath {
                        Label(path, systemImage: "folder")
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer()
                Button(role: .destructive) {
                    store.deleteProject(project.id)
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .help("Remove project")
            }

            Divider()

            HStack(spacing: 20) {
                HStack(spacing: 8) {
                    Text("Default Model Tier:")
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
                    .frame(width: 190)
                }

                HStack(spacing: 8) {
                    Text("Preferred Subscription:")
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
                    .frame(width: 185)
                }

                Spacer()
            }
        }
        .padding(16)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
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

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Add Project")
                .font(.title2.bold())

            Form {
                TextField("Project Name", text: $name)
                TextField("Short Summary", text: $summary)

                HStack {
                    TextField("Local Folder Path (optional)", text: $localPath)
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
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Create Project") {
                    store.addProject(
                        name: name,
                        summary: summary,
                        localPath: localPath,
                        remoteURL: remoteURL,
                        source: source,
                        defaultTier: defaultTier,
                        preferredProviderID: preferredProviderID
                    )
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 520)
    }
}
