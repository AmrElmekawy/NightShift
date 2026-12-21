import MixHubCore
import SwiftUI

struct SubscriptionsView: View {
    @Environment(HubStore.self) private var store

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("AI Subscriptions & Free Models")
                            .font(.largeTitle.bold())
                        Text("Tune safety reserves, supported tiers, and simulate quota or cooldown states to test automatic failover.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        store.refreshLiveQuotas()
                    } label: {
                        if store.isRefreshingQuotas {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.small)
                                Text("Refreshing…")
                            }
                        } else {
                            Label("Refresh Live Quotas", systemImage: "gauge.with.dots.needle.67percent")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(store.isRefreshingQuotas)

                    Button {
                        store.refreshLocalCLIs()
                    } label: {
                        Label("Scan Local CLIs", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.bordered)
                }

                ForEach(store.state.providers) { provider in
                    SubscriptionDetailCard(provider: provider)
                }
            }
            .padding(24)
        }
    }
}

private struct SubscriptionDetailCard: View {
    @Environment(HubStore.self) private var store
    let provider: AIProvider

    @State private var showingAddModel = false
    @State private var newModelName = ""
    @State private var newModelFlag = ""
    @State private var newModelTier: ModelTier = .high

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                Image(systemName: provider.kind.symbolName)
                    .font(.title2)
                    .foregroundStyle(provider.kind.accentColor)
                    .frame(width: 30)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(provider.displayName)
                            .font(.title3.bold())
                        Text(provider.planLabel)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        UrgencyPill(urgency: provider.wasteUrgency())
                    }

                    if let cliPath = provider.detectedCLIPath {
                        Label("Detected CLI: \(cliPath)", systemImage: "checkmark.circle.fill")
                            .font(.caption.monospaced())
                            .foregroundStyle(.green)
                    } else {
                        Label("CLI '\(provider.kind.defaultExecutableName)' not found on PATH yet", systemImage: "minus.circle")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                Button {
                    store.toggleSimulatedCooldown(provider.id)
                } label: {
                    Text(provider.quota.isCoolingDown() ? "Clear Cooldown" : "Test Cooldown")
                }
                .buttonStyle(.bordered)
                .tint(provider.quota.isCoolingDown() ? .red : .secondary)

                Toggle(
                    "Enabled",
                    isOn: Binding(
                        get: { provider.isEnabled },
                        set: { store.toggleProviderEnabled(provider.id, enabled: $0) }
                    )
                )
                .toggleStyle(.switch)
                .labelsHidden()
            }

            if !provider.quota.isUnlimited {
                VStack(alignment: .leading, spacing: 10) {
                    if let session = provider.quota.sessionWindow {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("\(session.label) Rolling Limit: \(session.effectiveRemainingPercent())% left")
                                    .font(.caption.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(session.isExhausted() ? .red : .primary)
                                Spacer()
                                Text(ResetFormatter.resetString(for: session.resetAt))
                                    .font(.caption2)
                                    .foregroundStyle(session.isExhausted() ? .red : .secondary)
                            }
                            SessionQuotaGaugeBar(
                                window: session,
                                accentColor: provider.kind.accentColor,
                                isEnabled: provider.isEnabled
                            )
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Weekly Limit: \(provider.quota.remainingPercent)% left")
                                .font(.caption.weight(.semibold).monospacedDigit())
                            Spacer()
                            Text(ResetFormatter.string(for: provider.quota))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        QuotaGaugeBar(provider: provider)
                    }

                    HStack(spacing: 18) {
                        VStack(alignment: .leading, spacing: 4) {
                            let sessionPct = provider.quota.sessionWindow?.effectiveRemainingPercent() ?? 100
                            Text("5-Hour Remaining: \(sessionPct)%")
                                .font(.caption.monospacedDigit())
                            Slider(
                                value: Binding(
                                    get: { Double(provider.quota.sessionWindow?.effectiveRemainingPercent() ?? 100) },
                                    set: { store.updateProviderSessionRemaining(provider.id, percent: Int($0)) }
                                ),
                                in: 0...100,
                                step: 1
                            ) { editing in
                                if !editing { store.autoDistributeNightShift() }
                            }
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Weekly Remaining: \(provider.quota.remainingPercent)%")
                                .font(.caption.monospacedDigit())
                            Slider(
                                value: Binding(
                                    get: { Double(provider.quota.remainingPercent) },
                                    set: { store.updateProviderRemaining(provider.id, percent: Int($0)) }
                                ),
                                in: 0...100,
                                step: 1
                            ) { editing in
                                if !editing { store.autoDistributeNightShift() }
                            }
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Weekly Reserve: \(provider.safetyReservePercent)% (Spendable: \(provider.quota.spendablePercent(safetyReservePercent: provider.safetyReservePercent))%)")
                                .font(.caption.monospacedDigit())
                            Slider(
                                value: Binding(
                                    get: { Double(provider.safetyReservePercent) },
                                    set: { store.updateProviderReserve(provider.id, percent: Int($0)) }
                                ),
                                in: 0...80,
                                step: 5
                            ) { editing in
                                if !editing { store.autoDistributeNightShift() }
                            }
                        }
                    }
                }
            } else {
                QuotaGaugeBar(provider: provider)
            }

            HStack(spacing: 10) {
                Text("Allowed Model Tiers:")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)

                ForEach(ModelTier.allCases) { tier in
                    let active = provider.supports(tier)
                    Button {
                        store.toggleProviderTier(provider.id, tier: tier)
                        store.autoDistributeNightShift()
                    } label: {
                        Text(tier.label)
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(
                                active ? tier.tintColor.opacity(0.22) : Color.secondary.opacity(0.1),
                                in: Capsule()
                            )
                            .foregroundStyle(active ? tier.tintColor : .secondary)
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                Text("Telemetry: \(provider.quota.source.label)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Divider()

            // Models & Tier Mapping
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Models & Tier Defaults (\(provider.availableModels.count))", systemImage: "slider.horizontal.3")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            showingAddModel.toggle()
                        }
                    } label: {
                        Label(showingAddModel ? "Close" : "Add Model", systemImage: showingAddModel ? "xmark" : "plus")
                            .font(.caption)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                if showingAddModel {
                    HStack(spacing: 8) {
                        TextField("Model name (e.g. Gemini Neon, Claude Opus 4.6)", text: $newModelName)
                            .textFieldStyle(.roundedBorder)
                        TextField("CLI flag (optional)", text: $newModelFlag)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 140)
                        Picker("Tier", selection: $newModelTier) {
                            ForEach(ModelTier.allCases) { tier in
                                Text(tier.label).tag(tier)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 80)

                        Button("Save") {
                            store.addModel(
                                to: provider.id,
                                displayName: newModelName,
                                cliModelFlag: newModelFlag,
                                tier: newModelTier,
                                makeDefaultForTier: false
                            )
                            newModelName = ""
                            newModelFlag = ""
                            showingAddModel = false
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .disabled(newModelName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    .padding(10)
                    .background(Color(nsColor: .windowBackgroundColor).opacity(0.65), in: RoundedRectangle(cornerRadius: 8))
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 8)], spacing: 8) {
                    ForEach(provider.availableModels) { model in
                        HStack(spacing: 8) {
                            Button {
                                store.setDefaultModelForTier(providerID: provider.id, modelID: model.id)
                            } label: {
                                Image(systemName: model.isDefaultForTier ? "star.fill" : "star")
                                    .foregroundStyle(model.isDefaultForTier ? .yellow : .secondary)
                                    .font(.caption)
                            }
                            .buttonStyle(.plain)
                            .help(model.isDefaultForTier ? "Default model for \(model.tier.label) tier" : "Set as default for \(model.tier.label) tier")

                            VStack(alignment: .leading, spacing: 1) {
                                Text(model.displayName)
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)
                                if let flag = model.cliModelFlag {
                                    Text(flag)
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }

                            Spacer()

                            TierBadge(tier: model.tier)

                            Button {
                                store.toggleModelEnabled(providerID: provider.id, modelID: model.id)
                            } label: {
                                Image(systemName: model.isEnabled ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(model.isEnabled ? .green : .secondary)
                                    .font(.caption)
                            }
                            .buttonStyle(.plain)
                            .help(model.isEnabled ? "Disable model" : "Enable model")

                            if provider.availableModels.count > 1 {
                                Button {
                                    store.removeModel(providerID: provider.id, modelID: model.id)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                                .help("Remove model")
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Color(nsColor: .windowBackgroundColor).opacity(0.65), in: RoundedRectangle(cornerRadius: 8))
                        .opacity(model.isEnabled ? 1.0 : 0.5)
                    }
                }
            }
        }
        .padding(16)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
    }
}
