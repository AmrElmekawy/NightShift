import MixHubCore
import SwiftUI

struct DashboardOverviewView: View {
    @Environment(HubStore.self) private var store
    @State private var quickIdeaTitle: String = ""
    @State private var quickIdeaTier: ModelTier = .mid

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                headerSection
                aiQuotaGridSection
                tonightQueueSection
                HStack(alignment: .top, spacing: 18) {
                    recentProjectsSection
                    pendingIdeasSection
                }
            }
            .padding(24)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var headerSection: some View {
        HStack(alignment: .center, spacing: 16) {
            MixHubLogoView(size: 56)

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(MixHubBranding.title)
                        .font(.largeTitle.bold())
                    Text("·")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.tertiary)
                    Text(MixHubBranding.tagline)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [.indigo, .blue, .teal],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                }
                Text(MixHubBranding.introSubtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            HStack(spacing: 10) {
                Button {
                    store.autoDistributeNightShift()
                } label: {
                    Label("Auto-Distribute Models", systemImage: "wand.and.stars")
                }
                .buttonStyle(.borderedProminent)

                Button {
                    store.selectedSection = .nightShift
                } label: {
                    Label("Night Shift (\(store.queuedItems.count))", systemImage: "moon.stars.fill")
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(16)
        .background(
            LinearGradient(
                colors: [
                    Color.indigo.opacity(0.08),
                    Color.blue.opacity(0.05),
                    Color(nsColor: .controlBackgroundColor)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 14)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(Color.indigo.opacity(0.15), lineWidth: 1)
        )
    }

    private var aiQuotaGridSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("AI Subscriptions & Fuel Gauges", systemImage: "cpu")
                    .font(.headline)
                Spacer()
                Button {
                    store.refreshLiveQuotas()
                } label: {
                    if store.isRefreshingQuotas {
                        HStack(spacing: 4) {
                            ProgressView().controlSize(.mini)
                            Text("Syncing…")
                        }
                    } else {
                        Label("Refresh Live", systemImage: "arrow.clockwise")
                    }
                }
                .buttonStyle(.link)
                .disabled(store.isRefreshingQuotas)

                Button("Manage Subscriptions") {
                    store.selectedSection = .subscriptions
                }
                .buttonStyle(.link)
            }

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 14, alignment: .top),
                    GridItem(.flexible(), spacing: 14, alignment: .top)
                ],
                spacing: 14
            ) {
                ForEach(store.state.providers) { provider in
                    ProviderSummaryCard(provider: provider)
                }
            }
        }
    }

    private var tonightQueueSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Tonight's Night Shift Plan", systemImage: "moon.stars.fill")
                    .font(.headline)
                if let urgent = store.urgentProviders.first {
                    Text("• \(urgent.displayName) \(ResetFormatter.string(for: urgent.quota))")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                }
                Spacer()
                Text("Starts \(store.state.nightShift.formattedStartTime) • Budget cap \(store.state.nightShift.maxSessionBudgetPercent)%")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if store.queuedItems.isEmpty {
                ContentUnavailableView(
                    "No tasks queued for tonight",
                    systemImage: "moon.zzz",
                    description: Text("Add tasks or ideas and toggle them into tonight's queue.")
                )
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
            } else {
                VStack(spacing: 8) {
                    ForEach(store.queuedItems) { item in
                        HStack(spacing: 12) {
                            Text("P\(item.priority)")
                                .font(.caption.monospacedDigit().weight(.bold))
                                .frame(width: 26, height: 22)
                                .background(Color.secondary.opacity(0.14), in: RoundedRectangle(cornerRadius: 6))

                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.title)
                                    .font(.body.weight(.medium))
                                    .lineLimit(1)
                                if let reason = item.routingReason {
                                    Text(reason)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }

                            Spacer()

                            TierBadge(tier: item.tier)

                            if let assigned = store.provider(for: item.assignedProviderID) {
                                let labelText = item.assignedModelName ?? assigned.displayName
                                HStack(spacing: 4) {
                                    Image(systemName: assigned.kind.symbolName)
                                        .foregroundStyle(assigned.kind.accentColor)
                                    Text(labelText)
                                        .font(.caption.weight(.semibold))
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(assigned.kind.accentColor.opacity(0.12), in: Capsule())
                            } else {
                                Text("Unassigned")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.red)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.red.opacity(0.12), in: Capsule())
                            }
                        }
                        .padding(12)
                        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
        }
    }

    private var recentProjectsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Recent Projects", systemImage: "folder")
                    .font(.headline)
                Spacer()
                Button("View All") {
                    store.selectedSection = .projects
                }
                .buttonStyle(.link)
            }

            VStack(spacing: 8) {
                ForEach(store.activeProjects.prefix(4)) { project in
                    Button {
                        store.openProject(project.id)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(project.name)
                                    .font(.subheadline.weight(.semibold))
                                Text(project.summary.isEmpty ? (project.localPath ?? "Click to view tasks & scan") : project.summary)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            if store.actionableSuggestionCount(for: project.id) > 0 {
                                Label("\(store.actionableSuggestionCount(for: project.id))", systemImage: "sparkles")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.orange)
                            }
                            SourceBadge(source: project.source)
                            TierBadge(tier: project.defaultTier)
                        }
                        .padding(10)
                        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private var pendingIdeasSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Pending Ideas", systemImage: "lightbulb")
                    .font(.headline)
                Spacer()
                Button("All Tasks & Ideas") {
                    store.selectedSection = .tasksAndIdeas
                }
                .buttonStyle(.link)
            }

            HStack(spacing: 8) {
                TextField("Capture a quick idea before you forget…", text: $quickIdeaTitle)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(captureQuickIdea)

                Picker("Tier", selection: $quickIdeaTier) {
                    ForEach(ModelTier.allCases) { tier in
                        Text(tier.label).tag(tier)
                    }
                }
                .labelsHidden()
                .frame(width: 78)

                Button("Add", action: captureQuickIdea)
                    .buttonStyle(.borderedProminent)
                    .disabled(quickIdeaTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            VStack(spacing: 8) {
                ForEach(store.pendingIdeas.prefix(4)) { idea in
                    HStack {
                        Image(systemName: "lightbulb.fill")
                            .foregroundStyle(.yellow)
                        Text(idea.title)
                            .font(.subheadline)
                            .lineLimit(1)
                        Spacer()
                        TierBadge(tier: idea.tier)
                        Button {
                            store.toggleNightShiftQueue(idea.id)
                        } label: {
                            Image(systemName: idea.status == .queuedForNightShift ? "moon.stars.fill" : "moon.stars")
                        }
                        .buttonStyle(.borderless)
                        .help("Queue for tonight's Night Shift")
                    }
                    .padding(10)
                    .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func captureQuickIdea() {
        guard !quickIdeaTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        store.addWorkItem(
            title: quickIdeaTitle,
            kind: .idea,
            source: .local,
            tier: quickIdeaTier,
            queueForNightShift: false
        )
        quickIdeaTitle = ""
    }
}

private struct ProviderSummaryCard: View {
    let provider: AIProvider

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // 1. Header Row (fixed single-line)
            HStack(spacing: 8) {
                Image(systemName: provider.kind.symbolName)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(provider.kind.accentColor)
                    .frame(width: 18)
                Text(provider.displayName)
                    .font(.headline)
                    .lineLimit(1)
                Spacer(minLength: 8)
                UrgencyPill(urgency: provider.wasteUrgency())
            }

            // 2. Uniform 2-row Quota Body
            if provider.quota.isUnlimited {
                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("5h Limit")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("Unlimited · No 5h cap")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        QuotaGaugeBar(provider: provider)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Weekly")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("Always Free · Offloads Low/Mid tasks")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        QuotaGaugeBar(provider: provider)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    if let session = provider.quota.sessionWindow {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text("\(session.label) Limit")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(session.isExhausted() ? .red : .secondary)
                                Spacer()
                                Text("\(session.effectiveRemainingPercent())% left · \(ResetFormatter.resetString(for: session.resetAt))")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(session.isExhausted() ? .red : .secondary)
                                    .lineLimit(1)
                            }
                            SessionQuotaGaugeBar(
                                window: session,
                                accentColor: provider.kind.accentColor,
                                isEnabled: provider.isEnabled
                            )
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text("Weekly")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(provider.quota.remainingPercent)% left (res \(provider.safetyReservePercent)%) · \(ResetFormatter.string(for: provider.quota))")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        QuotaGaugeBar(provider: provider)
                    }
                }
            }

            Spacer(minLength: 0)

            Divider()
                .opacity(0.6)

            // 3. Pinned Footer Row
            HStack(spacing: 6) {
                ForEach(provider.supportedTiers) { tier in
                    TierBadge(tier: tier)
                }
                Spacer()
                if provider.quota.source == .liveProbe {
                    Label("Live", systemImage: "dot.radiowaves.left.and.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.blue)
                }
                if provider.quota.isCoolingDown() {
                    Text("COOLDOWN")
                        .font(.caption2.bold())
                        .foregroundStyle(.red)
                } else if provider.isCLIInstalled {
                    Label("CLI", systemImage: "checkmark.circle.fill")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.green)
                }
            }
        }
        .padding(15)
        .frame(maxWidth: .infinity, minHeight: 158, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.04), radius: 3, x: 0, y: 1)
        .opacity(provider.isEnabled ? 1.0 : 0.55)
    }
}
