import AppKit
import MixHubCore
import SwiftUI

enum MixHubBranding {
    static let title = "MixHub"
    static let tagline = "Your Night Shift Orchestrator"
    static let introSubtitle = "Unify Claude, ChatGPT/Codex, Google/Gemini, and free models—turn unused quota into completed work while you sleep."

    @MainActor
    static var logoNSImage: NSImage? {
        guard let url = Bundle.module.url(forResource: "MixHubLogo", withExtension: "png") else {
            return nil
        }
        return NSImage(contentsOf: url)
    }

    /// Renders a macOS HIG-compliant Dock icon (1024px grid, 824px continuous squircle,
    /// transparent outer margin, subtle inner glass rim, and soft drop shadow) so it matches
    /// native macOS Dock apps like Xcode, Terminal, and ChatGPT.
    @MainActor
    static var dockIconNSImage: NSImage? {
        guard let source = logoNSImage else { return nil }
        let canvasSize: CGFloat = 512
        let innerSize: CGFloat = canvasSize * (824.0 / 1024.0) // Apple macOS HIG icon grid
        let cornerRadius: CGFloat = innerSize * 0.225

        let iconView = ZStack {
            Color.clear
            Image(nsImage: source)
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .scaleEffect(1.08)
                .frame(width: innerSize, height: innerSize)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(0.32),
                                    Color.white.opacity(0.08),
                                    Color.black.opacity(0.22)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 2
                        )
                )
                .shadow(color: Color.black.opacity(0.32), radius: 10, x: 0, y: 6)
        }
        .frame(width: canvasSize, height: canvasSize)

        let renderer = ImageRenderer(content: iconView)
        renderer.scale = 2.0 // 1024×1024 backing store
        return renderer.nsImage
    }
}

struct MixHubLogoView: View {
    var size: CGFloat = 44

    var body: some View {
        Group {
            if let nsImage = MixHubBranding.logoNSImage {
                Image(nsImage: nsImage)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
            } else {
                ZStack {
                    LinearGradient(
                        colors: [Color(red: 0.10, green: 0.12, blue: 0.28), Color(red: 0.19, green: 0.16, blue: 0.38)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Image(systemName: "moon.stars.fill")
                        .font(.system(size: size * 0.45, weight: .semibold))
                        .foregroundStyle(.white)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.75)
        )
        .shadow(color: Color.indigo.opacity(0.25), radius: size * 0.14, y: 2)
    }
}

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
        case .sessionLimited: .red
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
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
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

struct SessionQuotaGaugeBar: View {
    let window: QuotaWindow
    let accentColor: Color
    var isEnabled: Bool = true

    private var effectiveRemaining: Int {
        window.effectiveRemainingPercent()
    }

    private var fillRatio: Double {
        Double(effectiveRemaining) / 100.0
    }

    private var barColor: Color {
        if !isEnabled { return .gray }
        if effectiveRemaining <= 0 { return .red }
        if effectiveRemaining <= 15 { return .orange }
        return accentColor
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.secondary.opacity(0.15))

                if effectiveRemaining > 0 {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(barColor.gradient)
                        .frame(width: max(4, geo.size.width * fillRatio))
                } else {
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(Color.red.opacity(0.55), lineWidth: 1)
                }
            }
        }
        .frame(height: 6)
    }
}

enum ResetFormatter {
    static func string(for quota: QuotaSnapshot, now: Date = Date()) -> String {
        if quota.isUnlimited { return "Always Free" }
        return resetString(for: quota.resetAt, now: now)
    }

    static func resetString(for date: Date?, now: Date = Date()) -> String {
        guard let date else { return "No reset set" }
        let seconds = date.timeIntervalSince(now)
        if seconds <= 0 { return "Reset ready" }
        let totalMinutes = Int((seconds / 60.0).rounded())
        if totalMinutes < 60 {
            return "Resets in \(max(1, totalMinutes))m"
        }
        let hours = totalMinutes / 60
        let mins = totalMinutes % 60
        if hours < 24 {
            return mins > 0 ? "Resets in \(hours)h \(mins)m" : "Resets in \(hours)h"
        }
        let days = Int((Double(hours) / 24.0).rounded())
        return "Resets in \(days)d"
    }
}
