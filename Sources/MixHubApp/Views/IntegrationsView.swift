import MixHubCore
import SwiftUI

private struct IntegrationRoadmapItem: Identifiable {
    let id: String
    let name: String
    let symbol: String
    let specSlug: String
    let protocolName: String
    let description: String
}

struct IntegrationsView: View {
    @State private var confirmReset = false
    @Environment(HubStore.self) private var store

    private let roadmap: [IntegrationRoadmapItem] = [
        IntegrationRoadmapItem(
            id: "probes",
            name: "Live Quota Probes (Claude / Codex / Gemini)",
            symbol: "gauge.with.dots.needle.67percent",
            specSlug: "002-live-quota-probes",
            protocolName: "QuotaProbe",
            description: "Read local CLI session logs (~/.claude, ~/.codex) and live usage status probes automatically."
        ),
        IntegrationRoadmapItem(
            id: "github",
            name: "GitHub Repositories & Issues",
            symbol: "chevron.left.forwardslash.chevron.right",
            specSlug: "003-board-connectors",
            protocolName: "TaskSourceConnector",
            description: "Sync assigned issues, PRs, and repositories using your local `gh` CLI authentication."
        ),
        IntegrationRoadmapItem(
            id: "jira",
            name: "Jira Boards & Sprints",
            symbol: "checklist",
            specSlug: "003-board-connectors",
            protocolName: "TaskSourceConnector",
            description: "Pull sprint tickets with acceptance criteria into your personal Night Shift inbox."
        ),
        IntegrationRoadmapItem(
            id: "trello",
            name: "Trello Boards & Idea Lists",
            symbol: "rectangle.split.3x1",
            specSlug: "003-board-connectors",
            protocolName: "TaskSourceConnector",
            description: "Sync personal roadmaps and pending idea cards directly from Trello lists."
        ),
        IntegrationRoadmapItem(
            id: "runner",
            name: "Night Shift Git Worktree Runner",
            symbol: "moon.stars.fill",
            specSlug: "night-shift-runner",
            protocolName: "AgentWorker",
            description: "Execute queued tasks in isolated git worktrees overnight with caffeinate & Morning Briefing triage."
        )
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Integrations & Spec Kit Roadmap")
                            .font(.largeTitle.bold())
                        Text("MixHubCore exposes Sendable protocols so each connector can be built cleanly as its own Spec Kit feature.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Reset Starter Data") {
                        confirmReset = true
                    }
                    .confirmationDialog("Replace projects, tasks, questions and all activity history with sample data?", isPresented: $confirmReset, titleVisibility: .visible) {
                        Button("Reset workspace", role: .destructive) { store.resetToStarterData() }
                    }
                    .buttonStyle(.bordered)
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 14)], spacing: 14) {
                    ForEach(roadmap) { item in
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Image(systemName: item.symbol)
                                    .font(.title3)
                                    .foregroundStyle(Color.accentColor)
                                Text(item.name)
                                    .font(.headline)
                                Spacer()
                            }

                            Text(item.description)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)

                            HStack(spacing: 8) {
                                Text(item.specSlug)
                                    .font(.caption.monospaced())
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color.accentColor.opacity(0.14), in: Capsule())
                                Text("protocol \(item.protocolName)")
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
            .padding(24)
        }
    }
}
