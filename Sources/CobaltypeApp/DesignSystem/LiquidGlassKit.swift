import AppKit
import SwiftUI

// MARK: - Editorial Blue & White Studio Design System (DESIGN_SPEC.md)

enum CobaltypeTheme {
    // Editorial Porcelain White & Glacier Mist Surfaces
    static let chromeBackground = adaptiveColor(light: 0xFFFFFF, dark: 0x101521)
    static let stageBackground = adaptiveColor(light: 0xF4F7FB, dark: 0x0B0F19)
    static let controlTray = adaptiveColor(light: 0xEDF2F8, dark: 0x1A2233)
    static let controlTrayHover = adaptiveColor(light: 0xE2EAF5, dark: 0x232E44)
    static let elevatedSurface = adaptiveColor(light: 0xFFFFFF, dark: 0x192132)

    // Midnight Sapphire Ink Typography (no dead black)
    static let inkPrimary = adaptiveColor(light: 0x11223E, dark: 0xF0F4FA)
    static let inkInverse = adaptiveColor(light: 0xFFFFFF, dark: 0xFFFFFF)
    static let inkSecondary = adaptiveColor(light: 0x475A78, dark: 0x9FB0CA)
    static let inkMuted = adaptiveColor(light: 0x7C8DA8, dark: 0x697B98)

    // Editorial French Cobalt & Ice-Blue Accents
    static let editorialCobalt = adaptiveColor(light: 0x1E56C5, dark: 0x3B82F6)
    static let editorialCobaltHover = adaptiveColor(light: 0x2A69E0, dark: 0x60A5FA)
    static let editorialCobaltPressed = adaptiveColor(light: 0x1645A3, dark: 0x2563EB)
    static let editorialCobaltInk = adaptiveColor(light: 0x1748AD, dark: 0x93C5FD)
    static let editorialIceTint = adaptiveColor(light: 0xEBF2FE, lightAlpha: 1.0, dark: 0x3B82F6, darkAlpha: 0.18)
    static let editorialIceBorder = adaptiveColor(light: 0x1E56C5, lightAlpha: 0.34, dark: 0x60A5FA, darkAlpha: 0.42)

    // Sapphire-Tinted 1px Architectural Hairlines
    static let hairline = adaptiveColor(light: 0x11223E, lightAlpha: 0.08, dark: 0xDBEAFE, darkAlpha: 0.10)
    static let hairlineStrong = adaptiveColor(light: 0x11223E, lightAlpha: 0.15, dark: 0xDBEAFE, darkAlpha: 0.18)
    static let hudGlassFill = adaptiveColor(light: 0xFFFFFF, lightAlpha: 0.90, dark: 0x161E2E, darkAlpha: 0.88)

    // Secondary Precision Signals
    static let signalBlue = editorialCobalt
    static let signalSky = adaptiveColor(light: 0x3B82F6, dark: 0x60A5FA)
    static let signalSkyTint = editorialIceTint

    static let signalGreen = adaptiveColor(light: 0x0F8A5F, dark: 0x34D399)
    static let signalGreenTint = adaptiveColor(light: 0xECFDF5, lightAlpha: 1.0, dark: 0x34D399, darkAlpha: 0.14)

    static let signalOrange = adaptiveColor(light: 0xD97706, dark: 0xFBBF24)
    static let signalOrangeTint = adaptiveColor(light: 0xFFFBEB, lightAlpha: 1.0, dark: 0xFBBF24, darkAlpha: 0.14)
    static let destructiveRed = adaptiveColor(light: 0xDC2626, dark: 0xF87171)

    // Radii (crisp rounded rects for chrome; capsule ONLY for floating canvas HUD)
    static let radiusTag: CGFloat = 5
    static let radiusInnerTile: CGFloat = 6
    static let radiusControl: CGFloat = 8
    static let radiusRow: CGFloat = 10
    static let radiusModal: CGFloat = 16
    static let radiusStage: CGFloat = 14

    // Spacing
    static let gapTight: CGFloat = 6
    static let gapControl: CGFloat = 8
    static let gapSection: CGFloat = 12
    static let sectionPadH: CGFloat = 16
    static let sectionPadV: CGFloat = 14

    // Heights
    enum ControlHeight: CGFloat {
        case compact = 30
        case standard = 34
        case medium = 36
        case cta = 40
    }

    // Crisp Keynote Springs
    static let snapSpring = Animation.interpolatingSpring(stiffness: 360, damping: 28)
    static let tabSlideSpring = Animation.interpolatingSpring(stiffness: 380, damping: 30)
    static let hoverEase = Animation.easeOut(duration: 0.15)

    static func adaptiveColor(
        light: UInt32,
        lightAlpha: CGFloat = 1.0,
        dark: UInt32,
        darkAlpha: CGFloat = 1.0
    ) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let hex = isDark ? dark : light
            let alpha = isDark ? darkAlpha : lightAlpha
            let r = CGFloat((hex >> 16) & 0xFF) / 255.0
            let g = CGFloat((hex >> 8) & 0xFF) / 255.0
            let b = CGFloat(hex & 0xFF) / 255.0
            return NSColor(srgbRed: r, green: g, blue: b, alpha: alpha)
        })
    }
}

// MARK: - 1. StudioButton (Crisp 8pt Rounded Rect — Editorial Cobalt Primary & Airy Ice-Blue Selected Tiles)

enum StudioButtonStyleKind {
    /// Solid Editorial French Cobalt (#1E56C5) with crisp white ink
    case primary
    /// Clean #FFFFFF porcelain button with 1px sapphire hairline
    case outline
    /// Soft porcelain #EDF2F8 tile (for unselected presets, formats, ratios)
    case tile
    /// Luminous Editorial Ice-Blue (#EBF2FE) tile with Cobalt ink (#1748AD) and crisp cobalt hairline
    case selectedTile
}

struct StudioButton<Label: View>: View {
    let style: StudioButtonStyleKind
    let height: CobaltypeTheme.ControlHeight
    let cornerRadius: CGFloat
    let fillWidth: Bool
    let action: () -> Void
    @ViewBuilder let label: () -> Label

    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovering = false

    init(
        style: StudioButtonStyleKind = .outline,
        height: CobaltypeTheme.ControlHeight = .standard,
        cornerRadius: CGFloat = CobaltypeTheme.radiusControl,
        fillWidth: Bool = false,
        action: @escaping () -> Void,
        @ViewBuilder label: @escaping () -> Label
    ) {
        self.style = style
        self.height = height
        self.cornerRadius = cornerRadius
        self.fillWidth = fillWidth
        self.action = action
        self.label = label
    }

    var body: some View {
        Button(action: action) {
            label()
                .frame(maxWidth: fillWidth ? .infinity : nil)
                .frame(height: height.rawValue)
                .padding(.horizontal, horizontalPadding)
        }
        .buttonStyle(StudioInteractiveButtonStyle(
            style: style,
            cornerRadius: cornerRadius,
            isHovering: isHovering,
            isEnabled: isEnabled
        ))
        .onHover { hovering in
            withAnimation(CobaltypeTheme.hoverEase) {
                isHovering = hovering
            }
        }
    }

    private var horizontalPadding: CGFloat {
        switch height {
        case .compact: return 10
        case .standard: return 12
        case .medium: return 14
        case .cta: return 18
        }
    }
}

private struct StudioInteractiveButtonStyle: ButtonStyle {
    let style: StudioButtonStyleKind
    let cornerRadius: CGFloat
    let isHovering: Bool
    let isEnabled: Bool

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed && isEnabled
        let hovered = isHovering && isEnabled && !pressed
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        configuration.label
            .foregroundStyle(foregroundColor)
            .background {
                shape
                    .fill(backgroundColor(hovered: hovered, pressed: pressed))
                    .overlay {
                        shape.strokeBorder(borderColor(hovered: hovered), lineWidth: style == .selectedTile ? 1.1 : 1)
                    }
                    .shadow(
                        color: shadowColor(hovered: hovered),
                        radius: style == .primary ? (hovered ? 8 : 5) : 2,
                        y: style == .primary ? (hovered ? 3 : 2) : 1
                    )
            }
            .opacity(isEnabled ? 1.0 : 0.42)
            .scaleEffect(pressed ? 0.98 : 1.0)
            .animation(CobaltypeTheme.snapSpring, value: pressed)
    }

    private var foregroundColor: Color {
        switch style {
        case .primary:
            return CobaltypeTheme.inkInverse
        case .selectedTile:
            return CobaltypeTheme.editorialCobaltInk
        case .outline, .tile:
            return CobaltypeTheme.inkPrimary
        }
    }

    private func backgroundColor(hovered: Bool, pressed: Bool) -> Color {
        switch style {
        case .primary:
            if pressed { return CobaltypeTheme.editorialCobaltPressed }
            return hovered ? CobaltypeTheme.editorialCobaltHover : CobaltypeTheme.editorialCobalt
        case .selectedTile:
            return pressed ? CobaltypeTheme.editorialIceTint.opacity(0.85) : CobaltypeTheme.editorialIceTint
        case .outline:
            return (hovered || pressed) ? CobaltypeTheme.controlTray : CobaltypeTheme.elevatedSurface
        case .tile:
            return (hovered || pressed) ? CobaltypeTheme.controlTrayHover : CobaltypeTheme.controlTray
        }
    }

    private func borderColor(hovered: Bool) -> Color {
        switch style {
        case .primary:
            return Color.white.opacity(0.14)
        case .selectedTile:
            return CobaltypeTheme.editorialIceBorder
        case .outline:
            return hovered ? CobaltypeTheme.editorialIceBorder : CobaltypeTheme.hairlineStrong
        case .tile:
            return hovered ? CobaltypeTheme.hairlineStrong : CobaltypeTheme.hairline
        }
    }

    private func shadowColor(hovered: Bool) -> Color {
        guard isEnabled else { return .clear }
        switch style {
        case .primary: return CobaltypeTheme.editorialCobalt.opacity(hovered ? 0.28 : 0.18)
        case .outline: return CobaltypeTheme.inkPrimary.opacity(0.04)
        case .tile, .selectedTile: return .clear
        }
    }
}

// MARK: - 2. StudioSegmentedControl (8pt Porcelain Tray + Gliding 6pt Pure White Tile)

struct StudioSegmentedControl<Option: Hashable & Identifiable>: View {
    let options: [Option]
    @Binding var selection: Option
    let height: CGFloat
    let title: (Option) -> String

    @Namespace private var thumbNamespace

    init(
        options: [Option],
        selection: Binding<Option>,
        height: CGFloat = 32,
        title: @escaping (Option) -> String
    ) {
        self.options = options
        self._selection = selection
        self.height = height
        self.title = title
    }

    var body: some View {
        HStack(spacing: 3) {
            ForEach(options) { option in
                let isSelected = option == selection
                Button {
                    withAnimation(CobaltypeTheme.tabSlideSpring) {
                        selection = option
                    }
                } label: {
                    Text(title(option))
                        .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? CobaltypeTheme.editorialCobaltInk : CobaltypeTheme.inkSecondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: height - 6)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: CobaltypeTheme.radiusInnerTile, style: .continuous)
                                    .fill(CobaltypeTheme.elevatedSurface)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: CobaltypeTheme.radiusInnerTile, style: .continuous)
                                            .strokeBorder(CobaltypeTheme.hairline, lineWidth: 0.8)
                                    )
                                    .shadow(color: CobaltypeTheme.inkPrimary.opacity(0.06), radius: 2.5, y: 1)
                                    .matchedGeometryEffect(id: "studioSegTile", in: thumbNamespace)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .frame(height: height)
        .background(
            RoundedRectangle(cornerRadius: CobaltypeTheme.radiusControl, style: .continuous)
                .fill(CobaltypeTheme.controlTray)
        )
        .overlay(
            RoundedRectangle(cornerRadius: CobaltypeTheme.radiusControl, style: .continuous)
                .strokeBorder(CobaltypeTheme.hairline, lineWidth: 0.75)
        )
    }
}

// MARK: - 3. StudioToggle (Refined Editorial Cobalt Switch)

struct StudioToggle: View {
    @Binding var isOn: Bool
    @State private var isPressing = false

    var body: some View {
        let trackW: CGFloat = 38
        let trackH: CGFloat = 22
        let thumbH: CGFloat = 18
        let thumbW: CGFloat = isPressing ? 21 : 18

        ZStack(alignment: isOn ? .trailing : .leading) {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(isOn ? CobaltypeTheme.editorialCobalt : CobaltypeTheme.controlTrayHover)
                .frame(width: trackW, height: trackH)
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(isOn ? Color.clear : CobaltypeTheme.hairlineStrong.opacity(0.6), lineWidth: 0.75)
                )

            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.white)
                .frame(width: thumbW, height: thumbH)
                .shadow(color: CobaltypeTheme.inkPrimary.opacity(0.14), radius: 2, y: 1)
                .padding(2)
        }
        .frame(height: 28)
        .contentShape(Rectangle())
        .animation(CobaltypeTheme.snapSpring, value: isOn)
        .animation(CobaltypeTheme.snapSpring, value: isPressing)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in if !isPressing { isPressing = true } }
                .onEnded { value in
                    isPressing = false
                    if abs(value.translation.width) > 6 {
                        isOn = value.translation.width > 0
                    } else {
                        isOn.toggle()
                    }
                }
        )
    }
}

struct StudioToggleRow: View {
    let title: String
    let tooltip: String?
    @Binding var isOn: Bool

    init(_ title: String, tooltip: String? = nil, isOn: Binding<Bool>) {
        self.title = title
        self.tooltip = tooltip
        self._isOn = isOn
    }

    var body: some View {
        HStack {
            Text(title)
                .font(.system(size: 12.5, weight: .regular))
                .foregroundStyle(CobaltypeTheme.inkPrimary)
            Spacer()
            StudioToggle(isOn: $isOn)
        }
        .frame(minHeight: 30)
        .help(tooltip ?? "")
    }
}

// MARK: - 4. PrecisionFaderSlider (Editorial Cobalt Track + Porcelain Fader Cap)

struct PrecisionFaderSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double? = nil

    @State private var isDragging = false

    var body: some View {
        GeometryReader { geo in
            let width = max(1, geo.size.width)
            let fraction = normalizedFraction
            let capW: CGFloat = isDragging ? 18 : 14
            let capH: CGFloat = isDragging ? 22 : 18
            let travel = max(1, width - capW)
            let centerX = capW / 2 + travel * fraction

            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .fill(CobaltypeTheme.controlTrayHover)
                    .frame(height: 4)

                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .fill(isDragging ? CobaltypeTheme.editorialCobaltHover : CobaltypeTheme.editorialCobalt)
                    .frame(width: max(4, centerX), height: 4)

                ZStack {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(CobaltypeTheme.elevatedSurface)
                        .overlay(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .strokeBorder(
                                    isDragging ? CobaltypeTheme.editorialCobalt : CobaltypeTheme.editorialIceBorder,
                                    lineWidth: isDragging ? 1.25 : 1.0
                                )
                        )
                        .shadow(color: CobaltypeTheme.inkPrimary.opacity(isDragging ? 0.14 : 0.08), radius: isDragging ? 6 : 3, y: 1.5)

                    RoundedRectangle(cornerRadius: 0.75)
                        .fill(isDragging ? CobaltypeTheme.editorialCobalt : CobaltypeTheme.signalSky)
                        .frame(width: 1.5, height: isDragging ? 10 : 8)
                }
                .frame(width: capW, height: capH)
                .position(x: centerX, y: geo.size.height / 2)
                .animation(CobaltypeTheme.snapSpring, value: isDragging)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        if !isDragging { isDragging = true }
                        let raw = Double((gesture.location.x - capW / 2) / travel)
                        let clamped = max(0.0, min(1.0, raw))
                        var nextVal = range.lowerBound + clamped * (range.upperBound - range.lowerBound)
                        if let step, step > 0 {
                            nextVal = (nextVal / step).rounded() * step
                            nextVal = max(range.lowerBound, min(range.upperBound, nextVal))
                        }
                        value = nextVal
                    }
                    .onEnded { _ in
                        isDragging = false
                    }
            )
        }
        .frame(height: 28)
    }

    private var normalizedFraction: Double {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0 }
        return max(0, min(1, (value - range.lowerBound) / span))
    }
}

// MARK: - 5. CompactResetButton (Crisp 6pt rounded icon button)

struct CompactResetButton: View {
    let isVisible: Bool
    let helpText: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(CobaltypeTheme.inkSecondary)
                .frame(width: 22, height: 22)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(CobaltypeTheme.controlTray)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(CobaltypeTheme.hairline, lineWidth: 0.75)
                )
        }
        .buttonStyle(.plain)
        .scaleEffect(isVisible ? 1.0 : 0.01)
        .opacity(isVisible ? 1.0 : 0.0)
        .frame(width: isVisible ? 22 : 0, height: 22)
        .clipped()
        .animation(CobaltypeTheme.snapSpring, value: isVisible)
        .help(helpText)
    }
}

// MARK: - 6. FloatingCanvasHUD (ONLY place Capsule is used — Floating Glass Overlay over Canvas)

struct FloatingCanvasHUD<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack(spacing: 8) {
            content()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .frame(height: 38)
        .background {
            Capsule()
                .fill(CobaltypeTheme.hudGlassFill)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(CobaltypeTheme.hairline, lineWidth: 1))
                .shadow(color: CobaltypeTheme.inkPrimary.opacity(0.08), radius: 14, y: 4)
                .shadow(color: CobaltypeTheme.inkPrimary.opacity(0.03), radius: 2, y: 1)
        }
    }
}

/// Compact inner switcher strictly for the Floating Canvas HUD (`对比 | 处理后 | 原图`).
struct FloatingHUDSegmentedControl<Option: Hashable & Identifiable>: View {
    let options: [Option]
    @Binding var selection: Option
    let title: (Option) -> String

    @Namespace private var ns

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options) { opt in
                let active = opt == selection
                Button {
                    withAnimation(CobaltypeTheme.tabSlideSpring) {
                        selection = opt
                    }
                } label: {
                    Text(title(opt))
                        .font(.system(size: 11.5, weight: active ? .semibold : .medium))
                        .foregroundStyle(active ? CobaltypeTheme.editorialCobaltInk : CobaltypeTheme.inkSecondary)
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .background {
                            if active {
                                Capsule()
                                    .fill(CobaltypeTheme.elevatedSurface)
                                    .overlay(Capsule().strokeBorder(CobaltypeTheme.hairline, lineWidth: 0.75))
                                    .shadow(color: CobaltypeTheme.inkPrimary.opacity(0.06), radius: 2, y: 1)
                                    .matchedGeometryEffect(id: "hudSeg", in: ns)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(CobaltypeTheme.controlTray, in: Capsule())
    }
}

/// Crisp 1px sapphire-tinted architectural divider.
struct HairlineDivider: View {
    var body: some View {
        Rectangle()
            .fill(CobaltypeTheme.hairline)
            .frame(height: 1)
    }
}
