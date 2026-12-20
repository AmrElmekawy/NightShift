import SwiftUI

struct MainContentView: View {
    @Environment(HubStore.self) private var store

    var body: some View {
        @Bindable var bindableStore = store

        NavigationSplitView {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    MixHubLogoView(size: 32)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(MixHubBranding.title)
                            .font(.headline.weight(.bold))
                        Text("Night Shift Orchestrator")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.top, 10)
                .padding(.bottom, 8)

                List(HubSection.allCases, selection: $bindableStore.selectedSection) { section in
                    Label {
                        HStack {
                            Text(section.title)
                            Spacer()
                            if section == .agent {
                                if let proposal = store.chat.proposal {
                                    Text("Draft · \(proposal.session.changes.count)")
                                        .font(.caption2.monospacedDigit().weight(.bold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.accentColor.opacity(0.2), in: Capsule())
                                        .foregroundStyle(Color.accentColor)
                                } else if store.chat.running {
                                    Circle()
                                        .fill(Color.accentColor)
                                        .frame(width: 7, height: 7)
                                }
                            } else if section == .reports && !store.state.history.open.isEmpty {
                                Text("\(store.state.history.open.count)")
                                    .font(.caption.bold()).padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(.orange.opacity(0.2), in: Capsule())
                                    .accessibilityLabel("\(store.state.history.open.count) open questions")
                            } else if section == .nightShift {
                                if store.nightShiftRunner.isRunning {
                                    Text("Running")
                                        .font(.caption2.weight(.bold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.green.opacity(0.22), in: Capsule())
                                        .foregroundStyle(.green)
                                } else if !store.readyForReviewItems.isEmpty {
                                    Text("Review · \(store.readyForReviewItems.count)")
                                        .font(.caption2.monospacedDigit().weight(.bold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.blue.opacity(0.2), in: Capsule())
                                        .foregroundStyle(.blue)
                                } else if !store.queuedItems.isEmpty {
                                    Text("\(store.queuedItems.count)")
                                        .font(.caption2.monospacedDigit().weight(.bold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.indigo.opacity(0.2), in: Capsule())
                                }
                            } else if section == .subscriptions && !store.urgentProviders.isEmpty {
                                Circle()
                                    .fill(Color.orange)
                                    .frame(width: 7, height: 7)
                            }
                        }
                    } icon: {
                        Image(systemName: section.symbolName)
                    }
                    .tag(section)
                }
                .listStyle(.sidebar)
            }
            .navigationSplitViewColumnWidth(min: 205, ideal: 225, max: 260)
        } detail: {
            VStack(spacing: 0) {
                if let message = store.loadError {
                    ContentUnavailableView {
                        Label("Unable to open workspace", systemImage: "externaldrive.badge.exclamationmark")
                    } description: {
                        Text(message)
                    } actions: {
                        Button("Retry") { store.retryLoad() }
                    }
                } else {
                    switch store.selectedSection {
                    case .overview:
                        DashboardOverviewView()
                    case .agent:
                        AgentView()
                    case .projects:
                        ProjectsView()
                    case .tasksAndIdeas:
                        TasksAndIdeasView()
                    case .nightShift:
                        NightShiftView()
                    case .reports:
                        ReportsView()
                    case .subscriptions:
                        SubscriptionsView()
                    case .integrations:
                        IntegrationsView()
                    }

                }
                if let error = store.saveError ?? store.reports.warning {
                    Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.orange).padding(8)
                } else if let status = store.lastStatusMessage {
                    Divider()
                    HStack {
                        Image(systemName: "info.circle")
                            .foregroundStyle(.secondary)
                        Text(status)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("MixHub")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                    .background(Color(nsColor: .underPageBackgroundColor))
                }
            }
        }
        .frame(minWidth: 1020, minHeight: 660)
    }
}
