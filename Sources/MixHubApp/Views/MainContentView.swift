import SwiftUI

struct MainContentView: View {
    @Environment(HubStore.self) private var store

    var body: some View {
        @Bindable var bindableStore = store

        NavigationSplitView {
            List(HubSection.allCases, selection: $bindableStore.selectedSection) { section in
                Label {
                    HStack {
                        Text(section.title)
                        Spacer()
                        if section == .nightShift && !store.queuedItems.isEmpty {
                            Text("\(store.queuedItems.count)")
                                .font(.caption2.monospacedDigit().weight(.bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.indigo.opacity(0.2), in: Capsule())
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
            .navigationSplitViewColumnWidth(min: 190, ideal: 215, max: 250)
        } detail: {
            VStack(spacing: 0) {
                switch store.selectedSection {
                case .overview:
                    DashboardOverviewView()
                case .projects:
                    ProjectsView()
                case .tasksAndIdeas:
                    TasksAndIdeasView()
                case .nightShift:
                    NightShiftView()
                case .subscriptions:
                    SubscriptionsView()
                case .integrations:
                    IntegrationsView()
                }

                if let status = store.lastStatusMessage {
                    Divider()
                    HStack {
                        Image(systemName: "info.circle")
                            .foregroundStyle(.secondary)
                        Text(status)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("MixHub v0.1 • Spec 001")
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
