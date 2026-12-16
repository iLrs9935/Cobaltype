import CobaltypeCore
import SwiftUI

/// Crisp 5pt rounded-rect fidelity tag matching dinggao.design's `New` / `Free` badge aesthetic.
struct FidelityBadge: View {
    let tier: FidelityTier

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(dotColor)
                .frame(width: 5.5, height: 5.5)
            Text(shortLabel)
                .font(.system(size: 11, weight: .medium))
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .foregroundStyle(textColor)
        .background(
            RoundedRectangle(cornerRadius: CobaltypeTheme.radiusTag, style: .continuous)
                .fill(bgColor)
        )
        .overlay(
            RoundedRectangle(cornerRadius: CobaltypeTheme.radiusTag, style: .continuous)
                .strokeBorder(ringColor, lineWidth: 0.8)
        )
    }

    private var shortLabel: String {
        switch tier {
        case .pixelLossless: return L("100% 无损")
        case .visuallyLossless: return L("视觉无损")
        case .highFidelity: return L("高保真")
        case .balanced: return L("均衡")
        case .aggressive: return L("极限压缩")
        }
    }

    private var textColor: Color {
        switch tier {
        case .pixelLossless: return CobaltypeTheme.signalGreen
        case .visuallyLossless, .highFidelity: return CobaltypeTheme.signalBlue
        case .balanced: return CobaltypeTheme.inkSecondary
        case .aggressive: return CobaltypeTheme.signalOrange
        }
    }

    private var dotColor: Color {
        switch tier {
        case .pixelLossless: return CobaltypeTheme.signalGreen
        case .visuallyLossless, .highFidelity: return CobaltypeTheme.signalSky
        case .balanced: return CobaltypeTheme.inkMuted
        case .aggressive: return CobaltypeTheme.signalOrange
        }
    }

    private var bgColor: Color {
        switch tier {
        case .pixelLossless: return CobaltypeTheme.signalGreenTint
        case .visuallyLossless, .highFidelity: return CobaltypeTheme.signalSkyTint
        case .balanced: return CobaltypeTheme.controlTray
        case .aggressive: return CobaltypeTheme.signalOrangeTint
        }
    }

    private var ringColor: Color {
        switch tier {
        case .pixelLossless: return CobaltypeTheme.signalGreen.opacity(0.25)
        case .visuallyLossless, .highFidelity: return CobaltypeTheme.signalSky.opacity(0.32)
        case .balanced: return CobaltypeTheme.hairline
        case .aggressive: return CobaltypeTheme.signalOrange.opacity(0.28)
        }
    }
}

/// Crisp 5pt rectangular savings tag (replaces pill badges).
struct SavingsBadge: View {
    let ratio: Double

    var body: some View {
        let saved = ratio > 0.001
        Text(FormatHelpers.formatSavings(ratio))
            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
            .monospacedDigit()
            .padding(.horizontal, 6)
            .padding(.vertical, 2.5)
            .foregroundStyle(saved ? CobaltypeTheme.signalGreen : CobaltypeTheme.inkMuted)
            .background(
                RoundedRectangle(cornerRadius: CobaltypeTheme.radiusTag, style: .continuous)
                    .fill(saved ? CobaltypeTheme.signalGreenTint : CobaltypeTheme.controlTray)
            )
            .overlay(
                RoundedRectangle(cornerRadius: CobaltypeTheme.radiusTag, style: .continuous)
                    .strokeBorder(saved ? CobaltypeTheme.signalGreen.opacity(0.22) : CobaltypeTheme.hairline, lineWidth: 0.75)
            )
    }
}

/// Minimal `4pt` neutral tag (mirrors dinggao.design's `Free` tag).
struct NeutralFormatTag: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
            .foregroundStyle(CobaltypeTheme.inkSecondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2.5)
            .background(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(CobaltypeTheme.controlTray)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(CobaltypeTheme.hairline, lineWidth: 0.75)
            )
    }
}

/// Subtle neutral checkerboard pattern for transparent PNG/HEIC previews.
struct CheckerboardView: View {
    var tileSize: CGFloat = 10

    var body: some View {
        Canvas { context, size in
            let light = Color.primary.opacity(0.025)
            let dark = Color.primary.opacity(0.065)
            let cols = Int(ceil(size.width / tileSize))
            let rows = Int(ceil(size.height / tileSize))
            for r in 0..<rows {
                for c in 0..<cols {
                    let rect = CGRect(
                        x: CGFloat(c) * tileSize,
                        y: CGFloat(r) * tileSize,
                        width: tileSize,
                        height: tileSize
                    )
                    context.fill(Path(rect), with: .color((r + c).isMultiple(of: 2) ? light : dark))
                }
            }
        }
    }
}
