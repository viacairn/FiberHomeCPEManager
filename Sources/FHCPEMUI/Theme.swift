import SwiftUI
import AppKit
import FHCPECore

/// Shared visual tokens and core display components backed by the shadcn/ui-inspired
/// Zinc Light & Dark palette (`ShadcnTokens`).
public enum Theme {
    // MARK: Geometry

    /// Constant popover dimensions: +26pt wider than legacy 350pt for clean bilingual layouts.
    public static let compactWidth: CGFloat = 376
    public static let compactHeight: CGFloat = 616
    public static let contentPadding: CGFloat = 16
    public static let tabBarHeight: CGFloat = 48
    public static let inlineControlRowHeight: CGFloat = 22
    public static let topInset: CGFloat = 12
    public static let globalTitleHeight: CGFloat = 22
    public static let globalTitleGap: CGFloat = 8
    public static let tabBarGap: CGFloat = 10
    public static let tabBarBottomInset: CGFloat = 14

    public static var canvasHeight: CGFloat {
        compactHeight - topInset - tabBarGap - tabBarHeight - tabBarBottomInset
    }
    public static let tabBarRadius: CGFloat = ShadcnTokens.Radius.card

    /// Corner radii aligned with the shadcn/ui crisp-corner geometry scale.
    public enum Radius {
        public static let window: CGFloat = 14
        public static let panel: CGFloat = ShadcnTokens.Radius.card
        public static let panelInset: CGFloat = 4
        public static let row: CGFloat = ShadcnTokens.Radius.control
        public static let control: CGFloat = ShadcnTokens.Radius.control
        public static var button: CGFloat { ShadcnTokens.Radius.control }
        public static let buttonHeight: CGFloat = 32
        public static let chip: CGFloat = ShadcnTokens.Radius.chip
        public static let badge: CGFloat = ShadcnTokens.Radius.badge
    }

    /// Spacing scale (4 / 8 / 12 / 16 pt grid).
    public enum Space {
        public static let xxs: CGFloat = 2
        public static let xs: CGFloat = 4
        public static let s: CGFloat = 8
        public static let m: CGFloat = 12
        public static let l: CGFloat = 16
        public static let xl: CGFloat = 22
        public static let xxl: CGFloat = 28
    }

    // MARK: Surfaces & Borders (Bridged to ShadcnTokens)

    public static let canvasBackdrop = ShadcnTokens.background
    public static let chromeBackdrop = ShadcnTokens.backgroundOpaque
    public static let surface = ShadcnTokens.inputBackground
    public static let panelFill = ShadcnTokens.card
    public static let surfaceHover = ShadcnTokens.cardHover
    public static let surfaceSelected = ShadcnTokens.accentFill
    public static let hairline = ShadcnTokens.border
    public static let hairlineStrong = ShadcnTokens.borderStrong
    public static let panelShadow = ShadcnTokens.shadow

    // MARK: High-Contrast Inks & Semantic Colors

    public static let inkPrimary = ShadcnTokens.foreground
    public static let inkSecondary = ShadcnTokens.mutedForeground
    public static let inkMuted = ShadcnTokens.subtleForeground
    public static let accent = ShadcnTokens.accentInk
    public static let positive = ShadcnTokens.positiveInk
    public static let negative = ShadcnTokens.destructiveInk
    public static let warning = ShadcnTokens.warningInk

    // MARK: Type Scale

    public static let metricValue = Font.system(size: 21, weight: .bold).monospacedDigit()
    public static let metricUnit = Font.system(size: 10, weight: .semibold)
    public static let metricCaption = Font.system(size: 10.5, weight: .medium)
    public static let pageTitle = Font.system(size: 13, weight: .semibold)
    public static let sectionTitle = Font.system(size: 11, weight: .semibold)
    public static let body = Font.system(size: 12.5, weight: .medium)
    public static let footnote = Font.system(size: 10, weight: .medium)
    public static let nav = Font.system(size: 11.5, weight: .semibold)
    public static let value = Font.system(size: 13, weight: .semibold).monospacedDigit()
    public static let valueSmall = Font.system(size: 11.5, weight: .semibold).monospacedDigit()
    public static let label = Font.system(size: 11, weight: .medium)
    public static let rowTitle = Font.system(size: 12.5, weight: .semibold)
    public static let rowSubtitle = Font.system(size: 10.5, weight: .regular)

    // MARK: Motion

    public static let snap = Animation.spring(response: 0.26, dampingFraction: 0.88)
    public static let quick = Animation.easeOut(duration: 0.12)
    public static let page = Animation.spring(response: 0.30, dampingFraction: 0.90)
}

// MARK: - Shared Components

/// Concentric rounded rectangle shape retained for compatibility.
public struct CapsulePanelShape: InsettableShape {
    public var maxRadius: CGFloat
    public var insetAmount: CGFloat = 0
    public init(maxRadius: CGFloat = Theme.Radius.panel) { self.maxRadius = maxRadius }

    public func inset(by amount: CGFloat) -> CapsulePanelShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    public func path(in rect: CGRect) -> Path {
        let rect = rect.insetBy(dx: insetAmount, dy: insetAmount)
        guard rect.width > 0, rect.height > 0 else { return Path() }
        let halfMinor = min(rect.width, rect.height) / 2
        return Path(roundedRect: rect,
                    cornerRadius: min(halfMinor, maxRadius),
                    style: maxRadius >= halfMinor ? .circular : .continuous)
    }
}

/// Flat-elevated shadcn card container (`10pt` radius, solid `card` fill, crisp `1pt` border).
public struct Panel<Content: View>: View {
    public var padding: CGFloat
    public var spacing: CGFloat
    @ViewBuilder public let content: () -> Content

    public init(padding: CGFloat = Theme.Space.m, spacing: CGFloat = Theme.Space.m,
                @ViewBuilder content: @escaping () -> Content) {
        self.padding = padding
        self.spacing = spacing
        self.content = content
    }

    public var body: some View {
        ShadcnCard(padding: padding, spacing: spacing, content: content)
    }
}

/// Section heading used above a card. Only expands with a Spacer when `trailing != nil`
/// so inline badges placed beside `PanelHeading` stay naturally attached.
public struct PanelHeading: View {
    public let title: String
    public var trailing: String?
    public init(_ title: String, trailing: String? = nil) {
        self.title = title
        self.trailing = trailing
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.xs) {
            Text(title)
                .font(Theme.sectionTitle)
                .foregroundStyle(ShadcnTokens.foreground)
                .lineLimit(1)
            if let trailing {
                Spacer(minLength: Theme.Space.xs)
                Text(trailing)
                    .font(Theme.footnote)
                    .foregroundStyle(ShadcnTokens.mutedForeground)
                    .lineLimit(1)
            }
        }
    }
}

/// Status dot paired with text so meaning never relies on color alone.
public struct StatusDot: View {
    public enum Tone { case positive, negative, warning, neutral, accent }
    public let tone: Tone
    public var size: CGFloat = 7
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate

    public init(_ tone: Tone, size: CGFloat = 7) { self.tone = tone; self.size = size }

    public var body: some View {
        marker
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }

    @ViewBuilder private var marker: some View {
        if differentiate, tone == .negative || tone == .warning {
            DiamondShape().fill(color)
        } else {
            Circle().fill(color)
        }
    }

    private var color: Color {
        switch tone {
        case .positive: ShadcnTokens.positiveInk
        case .negative: ShadcnTokens.destructiveInk
        case .warning: ShadcnTokens.warningInk
        case .neutral: ShadcnTokens.subtleForeground
        case .accent: ShadcnTokens.accentInk
        }
    }
}

/// Diamond marker for non-colour status signalling.
public struct DiamondShape: Shape {
    public init() {}
    public func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        path.closeSubpath()
        return path
    }
}

public struct SignalBars: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    public let level: Int?
    public var activeColor: Color = ShadcnTokens.accentInk
    public var inactiveColor: Color = ShadcnTokens.borderStrong
    public var barWidth: CGFloat = 3
    public var gap: CGFloat = 2.5
    public var unit: CGFloat = 1.6

    public init(level: Int?, activeColor: Color = ShadcnTokens.accentInk,
                inactiveColor: Color = ShadcnTokens.borderStrong,
                barWidth: CGFloat = 3, gap: CGFloat = 2.5, unit: CGFloat = 1.6) {
        self.level = level; self.activeColor = activeColor; self.inactiveColor = inactiveColor
        self.barWidth = barWidth; self.gap = gap; self.unit = unit
    }

    public var body: some View {
        HStack(alignment: .bottom, spacing: gap) {
            ForEach(0..<4, id: \.self) { index in
                barView(index)
            }
        }
        .frame(height: unit * 4 + barWidth, alignment: .bottom)
        .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.78), value: level)
        .accessibilityElement()
        .accessibilityLabel(L10n.t("信号强度", "Signal strength"))
        .accessibilityValue(accessibilityText)
    }

    @ViewBuilder private func barView(_ index: Int) -> some View {
        let active = isActive(index)
        let height = unit * CGFloat(index + 1) + barWidth
        let shape = RoundedRectangle(cornerRadius: barWidth / 2, style: .continuous)
        if level == nil {
            shape
                .strokeBorder(inactiveColor, lineWidth: 1)
                .frame(width: barWidth, height: height)
        } else {
            shape
                .fill(active ? activeColor : inactiveColor)
                .frame(width: barWidth, height: height)
                .scaleEffect(x: 1.0, y: active ? 1.0 : 0.92, anchor: .bottom)
        }
    }

    private func isActive(_ index: Int) -> Bool {
        guard let level else { return false }
        return index < max(0, min(4, level))
    }

    private var accessibilityText: String {
        guard let level else { return L10n.t("未知", "Unknown") }
        return level == 0
            ? L10n.t("无信号", "No signal")
            : L10n.format("%d / 4 格", "%d of 4 bars", level)
    }
}

/// Value + unit + caption underneath, center-aligned.
public struct MetricCell: View {
    public let value: String?
    public let unit: String?
    public let caption: String
    public var symbol: String? = nil
    public var valueFont: Font = Theme.metricValue
    public var accessibilityValue: String?

    public init(value: String?, unit: String?, caption: String,
                symbol: String? = nil,
                valueFont: Font = Theme.metricValue, accessibilityValue: String? = nil) {
        self.value = value; self.unit = unit; self.caption = caption; self.symbol = symbol
        self.valueFont = valueFont; self.accessibilityValue = accessibilityValue
    }

    public var body: some View {
        VStack(spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value ?? "—")
                    .font(valueFont)
                    .foregroundStyle(value == nil ? ShadcnTokens.subtleForeground : ShadcnTokens.foreground)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                    .contentTransition(.numericText())
                if let unit, value != nil {
                    Text(unit)
                        .font(Theme.metricUnit)
                        .foregroundStyle(ShadcnTokens.mutedForeground)
                        .fixedSize()
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity)

            HStack(spacing: 4) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(ShadcnTokens.subtleForeground)
                        .accessibilityHidden(true)
                }
                Text(caption)
                    .font(Theme.metricCaption)
                    .foregroundStyle(ShadcnTokens.mutedForeground)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(caption)
        .accessibilityValue(accessibilityValue ?? [value, unit].compactMap { $0 }.joined(separator: " "))
    }
}

/// Small label/value stack used by stats and cellular grids.
public struct StatCell: View {
    public let label: String
    public let value: String?
    public var symbol: String? = nil
    public var valueFont: Font = Theme.value
    public var alignment: HorizontalAlignment = .center

    public init(label: String, value: String?, symbol: String? = nil,
                valueFont: Font = Theme.value, alignment: HorizontalAlignment = .center) {
        self.label = label; self.value = value; self.symbol = symbol
        self.valueFont = valueFont; self.alignment = alignment
    }

    public var body: some View {
        VStack(alignment: alignment, spacing: 3) {
            HStack(spacing: 3.5) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(ShadcnTokens.subtleForeground)
                        .accessibilityHidden(true)
                }
                Text(label)
                    .font(Theme.label)
                    .foregroundStyle(ShadcnTokens.mutedForeground)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            Text(value ?? "—")
                .font(valueFont)
                .foregroundStyle(value == nil ? ShadcnTokens.subtleForeground : ShadcnTokens.foreground)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .center))
    }
}

/// Compact warning badge for adapting features.
public struct AdaptingBadge: View {
    public var text: String?
    public init(_ text: String? = nil) { self.text = text }
    public var body: some View {
        ShadcnBadge(text ?? L10n.t("适配中", "Adapting"), variant: .warning, compact: true)
            .accessibilityLabel(L10n.t("功能适配中", "Feature adapting"))
    }
}

/// Quiet secondary footnote used for capability explanations.
public struct QuietNote: View {
    public let text: String
    public init(_ text: String) { self.text = text }
    public var body: some View {
        Text(text)
            .font(Theme.footnote)
            .foregroundStyle(ShadcnTokens.mutedForeground)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Signal Quality

/// Five-segment meter used for RSRP / RSRQ / SINR / RSSI.
public struct LevelMeter: View {
    public let level: Int
    public let tint: Color
    public init(level: Int, tint: Color) {
        self.level = level; self.tint = tint
    }

    public var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<5, id: \.self) { index in
                RoundedRectangle(cornerRadius: 1, style: .continuous)
                    .fill(index < level ? tint : ShadcnTokens.borderStrong)
                    .frame(width: 4.5, height: 5.5)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Relative RF display levels; these never determine connection availability.
public enum SignalQuality {
    public static func rssi(_ value: Double?) -> (level: Int, tint: Color) {
        guard let value, value.isFinite else { return (0, ShadcnTokens.subtleForeground) }
        if value > -65 { return (5, ShadcnTokens.positiveInk) }
        if value > -75 { return (4, ShadcnTokens.positiveInk) }
        if value > -85 { return (3, ShadcnTokens.warningInk) }
        if value > -95 { return (2, ShadcnTokens.warningInk) }
        return (1, ShadcnTokens.destructiveInk)
    }

    public static func rsrp(_ value: Double?) -> (level: Int, tint: Color) {
        guard let value else { return (0, ShadcnTokens.subtleForeground) }
        if value >= -80 { return (5, ShadcnTokens.positiveInk) }
        if value >= -90 { return (4, ShadcnTokens.positiveInk) }
        if value >= -100 { return (3, ShadcnTokens.warningInk) }
        if value >= -110 { return (2, ShadcnTokens.warningInk) }
        return (1, ShadcnTokens.destructiveInk)
    }

    public static func rsrq(_ value: Double?) -> (level: Int, tint: Color) {
        guard let value else { return (0, ShadcnTokens.subtleForeground) }
        if value >= -10 { return (5, ShadcnTokens.positiveInk) }
        if value >= -15 { return (4, ShadcnTokens.warningInk) }
        if value >= -20 { return (2, ShadcnTokens.destructiveInk) }
        return (1, ShadcnTokens.destructiveInk)
    }

    public static func sinr(_ value: Double?) -> (level: Int, tint: Color) {
        guard let value else { return (0, ShadcnTokens.subtleForeground) }
        if value >= 20 { return (5, ShadcnTokens.positiveInk) }
        if value >= 13 { return (4, ShadcnTokens.positiveInk) }
        if value >= 7 { return (3, ShadcnTokens.warningInk) }
        if value >= 0 { return (2, ShadcnTokens.warningInk) }
        return (1, ShadcnTokens.destructiveInk)
    }
}

// MARK: - Status Banner

/// Firmware error or confirmation banner backed by `ShadcnAlert`.
public struct StatusBanner: View {
    public enum Tone { case error, success, info }

    public let text: String
    public let tone: Tone

    public init(text: String, tone: Tone) {
        self.text = text; self.tone = tone
    }

    private var alertTone: ShadcnAlertTone {
        switch tone {
        case .error: .destructive
        case .success: .success
        case .info: .info
        }
    }

    public var body: some View {
        ShadcnAlert(alertTone, message: text, allowCopy: true)
    }
}

// MARK: - Native Material

public struct VisualEffectBackground: NSViewRepresentable {
    public var material: NSVisualEffectView.Material
    public init(material: NSVisualEffectView.Material = .menu) { self.material = material }

    public func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = .behindWindow
        view.state = .active
        view.isEmphasized = false
        return view
    }

    public func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = material
        view.state = .active
    }
}
