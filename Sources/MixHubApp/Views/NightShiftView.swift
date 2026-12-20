import MixHubCore
import SwiftUI

struct NightShiftView: View {
    @Environment(HubStore.self) private var store

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                controlsCard
                queueSection
            }
            .padding(24)
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("Night Shift Planner")
                    .font(.largeTitle.bold())
                Text("Before you sleep, prioritize your queue and distribute work across subscriptions without wasting expiring quota.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                store.autoDistributeNightShift()
            } label: {
                Label("Auto-Distribute Models", systemImage: "wand.and.stars")
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private var controlsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 24) {
                Toggle(
                    "Auto-Schedule Nightly (\(store.state.nightShift.formattedStartTime))",
                    isOn: Binding(
                        get: { store.state.nightShift.isAutoScheduleEnabled },
                        set: { value in store.updateNightShiftPlan { $0.isAutoScheduleEnabled = value } }
                    )
                )

                Toggle(
                    "Auto-Failover on Limit/Reserve",
                    isOn: Binding(
                        get: { store.state.nightShift.autoFailoverEnabled },
                        set: { value in store.updateNightShiftPlan { $0.autoFailoverEnabled = value } }
                    )
                )

                Toggle(
                    "Cross-Model Code Review",
                    isOn: Binding(
                        get: { store.state.nightShift.crossModelReviewEnabled },
                        set: { value in store.updateNightShiftPlan { $0.crossModelReviewEnabled = value } }
                    )
                )
            }

            HStack(spacing: 14) {
                Text("Max Session Burn Cap per Subscription: \(store.state.nightShift.maxSessionBudgetPercent)%")
                    .font(.subheadline.monospacedDigit())
                    .frame(width: 310, alignment: .leading)
                Slider(
                    value: Binding(
                        get: { Double(store.state.nightShift.maxSessionBudgetPercent) },
                        set: { value in store.updateNightShiftPlan { $0.maxSessionBudgetPercent = Int(value) } }
                    ),
                    in: 10...100,
                    step: 5
                )
            }
        }
        .padding(16)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
    }

    private var queueSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Queued Tasks (\(store.queuedItems.count))")
                    .font(.headline)
                Spacer()
                Button("Reports") { store.showReports() }
                Text("Planning and routing only · Overnight execution is planned")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if store.queuedItems.isEmpty {
                ContentUnavailableView(
                    "Night Shift queue is empty",
                    systemImage: "moon.stars",
                    description: Text("Go to Tasks & Ideas and click the moon icon on any item you want finished tonight.")
                )
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
            } else {
                ForEach(store.queuedItems) { item in
                    HStack(alignment: .center, spacing: 14) {
                        Picker(
                            "Priority",
                            selection: Binding(
                                get: { item.priority },
                                set: { store.updateWorkItemPriority(item.id, priority: $0) }
                            )
                        ) {
                            Text("P1").tag(1)
                            Text("P2").tag(2)
                            Text("P3").tag(3)
                        }
                        .labelsHidden()
                        .frame(width: 60)

                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                Text(item.title)
                                    .font(.headline)
                                TierBadge(tier: item.tier)
                                if let project = store.project(for: item.projectID) {
                                    Text(project.name)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            if let reason = item.routingReason {
                                Text(reason)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Spacer()

                        VStack(alignment: .trailing, spacing: 4) {
                            if let assigned = store.provider(for: item.assignedProviderID) {
                                let builderLabel = item.assignedModelName.map { "\(assigned.displayName) · \($0)" } ?? assigned.displayName
                                Label("Builder: \(builderLabel)", systemImage: assigned.kind.symbolName)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(assigned.kind.accentColor)
                            } else {
                                Label("Planning hold", systemImage: "exclamationmark.triangle.fill")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.red)
                            }

                            if let reviewer = store.provider(for: store.lastReviewerMap[item.id]) {
                                let reviewerLabel = store.lastReviewerModelMap[item.id] ?? reviewer.displayName
                                Label("Reviewer: \(reviewerLabel)", systemImage: "checkmark.shield")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Button {
                            store.toggleNightShiftQueue(item.id)
                        } label: {
                            Image(systemName: "xmark.circle")
                        }
                        .buttonStyle(.borderless)
                        .help("Remove from Night Shift queue")
                    }
                    .padding(14)
                    .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
                }
            }
        }
    }
}
