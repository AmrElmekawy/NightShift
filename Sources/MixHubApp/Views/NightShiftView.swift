import MixHubCore
import SwiftUI

struct NightShiftView: View {
    @Environment(HubStore.self) private var store
    private var runner: NightShiftCoordinator { store.nightShiftRunner }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                forceRunCard
                controlsCard
                if !store.inProgressItems.isEmpty {
                    inProgressSection
                }
                if !store.readyForReviewItems.isEmpty {
                    readyForReviewSection
                }
                queueSection
            }
            .padding(24)
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("Night Shift")
                    .font(.largeTitle.bold())
                Text("Prioritize your queue, force-run a timed session in isolated git worktrees, and review finished branches.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                store.showReports()
            } label: {
                Label("Reports", systemImage: "chart.bar.doc.horizontal")
            }
            .buttonStyle(.bordered)

            Button {
                store.autoDistributeNightShift()
            } label: {
                Label("Auto-Distribute", systemImage: "wand.and.stars")
            }
            .buttonStyle(.bordered)
            .disabled(runner.isRunning)
        }
    }

    private var forceRunCard: some View {
        @Bindable var model = runner
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                HStack(spacing: 8) {
                    Image(systemName: runner.isRunning ? "bolt.circle.fill" : "moon.stars.fill")
                        .font(.title2)
                        .foregroundStyle(runner.isRunning ? .green : .indigo)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(runner.isRunning ? "Night Shift Active" : "Force Start Night Shift")
                            .font(.headline)
                        if runner.isRunning {
                            TimelineView(.periodic(from: .now, by: 1)) { context in
                                Text(sessionClockText(at: context.date))
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        } else if let summary = runner.lastSummary {
                            Text(summary)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            Text("Runs queued tasks sequentially in isolated git worktrees with caffeinate sleep guard.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Spacer()

                Picker("Duration", selection: $model.selectedDuration) {
                    ForEach(NightShiftDuration.allCases) { duration in
                        Text(duration.label).tag(duration)
                    }
                }
                .labelsHidden()
                .frame(width: 115)
                .disabled(runner.isRunning)

                if runner.isRunning {
                    Button(role: .destructive) {
                        store.stopNightShift()
                    } label: {
                        Label("Stop Session", systemImage: "stop.circle.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                } else {
                    Button {
                        store.startNightShift()
                    } label: {
                        Label("Run Night Shift Now", systemImage: "play.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(store.queuedItems.isEmpty)
                }
            }

            if !runner.liveLogs.isEmpty {
                Divider()
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(runner.liveLogs.suffix(4), id: \.self) { line in
                        Text(line)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
        }
        .padding(16)
        .background(
            runner.isRunning ? Color.green.opacity(0.08) : Color.indigo.opacity(0.06),
            in: RoundedRectangle(cornerRadius: 12)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(runner.isRunning ? Color.green.opacity(0.35) : Color.indigo.opacity(0.18), lineWidth: 1)
        )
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

    // MARK: - Section 1: In Progress (Live)

    private var inProgressSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("In Progress (\(store.inProgressItems.count))", systemImage: "gearshape.2.fill")
                .font(.headline)
                .foregroundStyle(.green)

            ForEach(store.inProgressItems) { item in
                let record = store.runRecord(for: item.id)
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let elapsed = record.map { max(0, Int(context.date.timeIntervalSince($0.startedAt))) } ?? 0
                    HStack(alignment: .center, spacing: 14) {
                        ProgressView()
                            .controlSize(.small)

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
                            if let record {
                                HStack(spacing: 10) {
                                    Label(record.branchName, systemImage: "arrow.triangle.branch")
                                        .font(.caption.monospaced())
                                        .foregroundStyle(.secondary)
                                    Text("• Running \(formattedDuration(elapsed))")
                                        .font(.caption.monospacedDigit().weight(.semibold))
                                        .foregroundStyle(.green)
                                }
                            }
                        }

                        Spacer()

                        if let record {
                            Label("\(record.providerKind.defaultName) · \(record.modelName)", systemImage: record.providerKind.symbolName)
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(record.providerKind.accentColor.opacity(0.14), in: Capsule())
                                .foregroundStyle(record.providerKind.accentColor)
                        }
                    }
                    .padding(14)
                    .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(Color.green.opacity(0.45), lineWidth: 1.2)
                    )
                }
            }
        }
    }

    // MARK: - Section 2: Ready to Review

    private var readyForReviewSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Ready to Review (\(store.readyForReviewItems.count))", systemImage: "checkmark.seal.fill")
                .font(.headline)
                .foregroundStyle(.blue)

            ForEach(store.readyForReviewItems) { item in
                let record = store.runRecord(for: item.id)
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top, spacing: 12) {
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
                            if let record {
                                HStack(spacing: 10) {
                                    Label(record.branchName, systemImage: "arrow.triangle.branch")
                                        .font(.caption.monospaced())
                                        .foregroundStyle(.secondary)
                                    Text("• \(record.commitCount) commit(s)")
                                        .font(.caption.weight(.medium))
                                    if let sec = record.durationSeconds {
                                        Text("• \(formattedDuration(sec))")
                                            .font(.caption.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }
                                    Label("\(record.providerKind.defaultName) · \(record.modelName)", systemImage: record.providerKind.symbolName)
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(record.providerKind.accentColor)
                                }
                            }
                        }

                        Spacer()

                        HStack(spacing: 8) {
                            Button {
                                _ = store.approveRunnerTask(item.id, mergeToMain: true)
                            } label: {
                                Label("Merge & Done", systemImage: "arrow.triangle.merge")
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)

                            Button {
                                _ = store.approveRunnerTask(item.id, mergeToMain: false)
                            } label: {
                                Text("Mark Done")
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)

                            Button(role: .destructive) {
                                store.discardRunnerTask(item.id, requeue: false)
                            } label: {
                                Text("Discard")
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }

                    if let record, !record.summary.isEmpty {
                        Text(record.summary)
                            .font(.callout)
                            .foregroundStyle(.primary)
                            .textSelection(.enabled)
                            .lineLimit(4)
                    }

                    if let record, !record.diffStat.isEmpty {
                        Text(record.diffStat)
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(nsColor: .windowBackgroundColor).opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
                    }
                }
                .padding(14)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(Color.blue.opacity(0.3), lineWidth: 1)
                )
            }
        }
    }

    // MARK: - Section 3: Queued Next

    private var queueSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Queued Next (\(store.queuedItems.count))")
                    .font(.headline)
                Spacer()
                Text("Isolated worktrees · main branch is never modified without approval")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if store.queuedItems.isEmpty {
                ContentUnavailableView(
                    "Night Shift queue is empty",
                    systemImage: "moon.stars",
                    description: Text("Go to Projects or Tasks & Ideas and mark items you want finished in Night Shift.")
                )
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
            } else {
                ForEach(store.queuedItems) { item in
                    let project = store.project(for: item.projectID)
                    let hasLocalRepo = project?.localPath != nil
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
                                if let project {
                                    Text(project.name)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                if !hasLocalRepo {
                                    Text("No local folder")
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.orange.opacity(0.16), in: Capsule())
                                        .foregroundStyle(.orange)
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
                                Label("Unassigned (Reserve Protected)", systemImage: "exclamationmark.triangle.fill")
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

    private func sessionClockText(at now: Date) -> String {
        let elapsed = runner.sessionStartedAt.map { max(0, Int(now.timeIntervalSince($0))) } ?? 0
        if let endsAt = runner.sessionEndsAt {
            let remaining = max(0, Int(endsAt.timeIntervalSince(now)))
            return "Elapsed \(formattedDuration(elapsed)) · \(formattedDuration(remaining)) remaining · \(runner.completedCount) ready"
        }
        return "Elapsed \(formattedDuration(elapsed)) · \(runner.completedCount) ready"
    }

    private func formattedDuration(_ seconds: Int) -> String {
        let m = seconds / 60
        let s = seconds % 60
        return String(format: "%d:%02d", m, s)
    }
}
