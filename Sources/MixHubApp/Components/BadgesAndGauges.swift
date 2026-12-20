import MixHubCore
import SwiftUI

extension ModelTier {
    var tintColor: Color {
        switch self {
        case .high: .purple
        case .mid: .blue
        case .low: .teal
        }
    }
}

extension WasteUrgency {
    var tintColor: Color {
        switch self {
        case .critical: .orange
        case .high: .yellow
        case .medium: .blue
        case .low: .green
        case .reserved: .red
        case .unlimited: .mint
        }
    }
}

extension AIProviderKind {
    var accentColor: Color {
        switch self {
        case .claude: .orange
        case .codex: .green
        case .gemini: .blue
        case .opencode: .mint
        }
    }
}

struct TierBadge: View {
    let tier: ModelTier

    var body: some View {
        Text(tier.label.uppercased())
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(tier.tintColor.opacity(0.16), in: Capsule())
            .foregroundStyle(tier.tintColor)
    }
}

struct UrgencyPill: View {
    let urgency: WasteUrgency

    var body: some View {
        Text(urgency.label)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(urgency.tintColor.opacity(0.16), in: Capsule())
            .foregroundStyle(urgency.tintColor)
    }
}

struct SourceBadge: View {
    let source: TaskSourceKind
    var externalRef: String? = nil

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: source.symbolName)
                .font(.caption2)
            Text(externalRef ?? source.label)
                .font(.caption2.weight(.medium))
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Color.secondary.opacity(0.12), in: Capsule())
        .foregroundStyle(.secondary)
    }
}

struct QuotaGaugeBar: View {
    let provider: AIProvider

    private var fillRatio: Double {
        provider.quota.isUnlimited ? 1.0 : Double(provider.quota.remainingPercent) / 100.0
    }

    private var reserveRatio: Double {
        provider.quota.isUnlimited ? 0.0 : Double(provider.safetyReservePercent) / 100.0
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 5)
                    .fill(Color.secondary.opacity(0.15))

                RoundedRectangle(cornerRadius: 5)
                    .fill(provider.isEnabled ? provider.kind.accentColor.gradient : Color.gray.gradient)
                    .frame(width: max(4, geo.size.width * fillRatio))

                if !provider.quota.isUnlimited && provider.safetyReservePercent > 0 {
                    Rectangle()
                        .fill(Color.primary.opacity(0.65))
                        .frame(width: 2, height: geo.size.height + 2)
                        .offset(x: geo.size.width * reserveRatio)
                        .help("Safety reserve floor: \(provider.safetyReservePercent)%")
                }
            }
        }
        .frame(height: 8)
    }
}

enum ResetFormatter {
    static func string(for quota: QuotaSnapshot, now: Date = Date()) -> String {
        if quota.isUnlimited { return "Always Free" }
        guard let hours = quota.hoursUntilReset(from: now) else { return "No reset set" }
        if hours < 1 {
            return "Resets in <1h"
        } else if hours < 24 {
            return "Resets in \(Int(hours.rounded()))h"
        } else {
            let days = Int((hours / 24.0).rounded())
            return "Resets in \(days)d"
        }
    }
}
