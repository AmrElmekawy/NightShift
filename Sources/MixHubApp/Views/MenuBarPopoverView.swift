import AppKit
import MixHubCore
import SwiftUI

struct MenuBarPopoverView: View {
    @Environment(HubStore.self) private var store
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                MixHubLogoView(size: 24)
                VStack(alignment: .leading, spacing: 0) {
                    Text(MixHubBranding.title)
                        .font(.headline)
                    Text(MixHubBranding.tagline)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if store.nightShiftRunner.isRunning {
                    Text("Running")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.green)
                } else {
                    Text("\(store.queuedItems.count) queued")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }

            Divider()

            VStack(spacing: 10) {
                ForEach(store.state.providers) { provider in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Image(systemName: provider.kind.symbolName)
                                .foregroundStyle(provider.kind.accentColor)
                            Text(provider.displayName)
                                .font(.subheadline.weight(.medium))
                            Spacer()
                            if provider.quota.isUnlimited {
                                Text("Free")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.mint)
                            } else {
                                Text("\(provider.quota.remainingPercent)%")
                                    .font(.caption.monospacedDigit().weight(.semibold))
                            }
                        }
                        QuotaGaugeBar(provider: provider)
                        HStack {
                            Text(ResetFormatter.string(for: provider.quota))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(provider.wasteUrgency().label)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(provider.wasteUrgency().tintColor)
                        }
                    }
                    .opacity(provider.isEnabled ? 1.0 : 0.45)
                }
            }

            Divider()

            Button {
                store.showReports(attention: !store.state.history.open.isEmpty)
                openWindow(id: "main-dashboard")
                NSApp.activate(ignoringOtherApps: true)
            } label: {
                Label("Reports · \(store.state.history.open.count) open questions", systemImage: "chart.bar.doc.horizontal")
            }
            HStack {
                Button {
                    openWindow(id: "main-dashboard")
                    NSApp.activate(ignoringOtherApps: true)
                } label: {
                    Label("Open Dashboard", systemImage: "macwindow")
                }
                .buttonStyle(.borderedProminent)

                Spacer()

                Button {
                    store.autoDistributeNightShift()
                } label: {
                    Image(systemName: "wand.and.stars")
                }
                .buttonStyle(.bordered)
                .help("Auto-Distribute Night Shift Queue")

                Button {
                    NSApp.terminate(nil)
                } label: {
                    Image(systemName: "power")
                }
                .buttonStyle(.bordered)
                .help("Quit MixHub")
            }
        }
        .padding(14)
        .frame(width: 310)
    }
}
