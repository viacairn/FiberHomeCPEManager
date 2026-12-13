import SwiftUI
import AppKit
import FHCPECore

/// Shared visual tokens and core display components backed by the macOS 27 Liquid Glass
/// Optical Telemetry Prism system (`LiquidTokens`).
public enum Theme {
    // MARK: Geometry

    /// Compact popover dimensions tuned for high-density bilingual telemetry.
    public static let compactWidth: CGFloat = 384
    public static let compactHeight: CGFloat = 620
    /// Ultra-compact menu-bar popover (live speed + data usage only).
    public static let quickPopoverWidth: CGFloat = 304
    public static let quickPopoverHeight: CGFloat = 224
    public static let contentPadding: CGFloat = 14
    public static let tabBarHeight: CGFloat = 50
    public static let inlineControlRowHeight: CGFloat = 24
    public static let topInset: CGFloat = 12
    public static let globalTitleHeight: CGFloat = 26
    public static let globalTitleGap: CGFloat = 8
    public static let tabBarGap: CGFloat = 10
    public static let tabBarBottomInset: CGFloat = 14

    /// Formal Desktop macOS window dimensions (tightly fitted so Home & Cellular both fit flat without scrolling).
    public static let desktopDefaultWidth: CGFloat = 1056
    public static let desktopDefaultHeight: CGFloat = 624
    public static let desktopMinWidth: CGFloat = 860
    public static let desktopMinHeight: CGFloat = 560
    public static let desktopSidebarWidth: CGFloat = 204

    public static var canvasHeight: CGFloat {
        compactHeight - topInset - tabBarGap - tabBarHeight - tabBarBottomInset
    }
    public static let tabBarRadius: CGFloat = LiquidTokens.Radius.capsule

    /// Concentric corner radius scale for macOS 27 Liquid Glass.
    public enum Radius {
        public static let window: CGFloat = LiquidTokens.Radius.window
        public static let panel: CGFloat = LiquidTokens.Radius.card
        public static let panelInset: CGFloat = 4
        public static let row: CGFloat = LiquidTokens.Radius.control
        public static let control: CGFloat = LiquidTokens.Radius.control
        public static var button: CGFloat { LiquidTokens.Radius.capsule }
        public static let buttonHeight: CGFloat = 33
        public static let chip: CGFloat = LiquidTokens.Radius.chip
        public static let badge: CGFloat = LiquidTokens.Radius.capsule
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

    // MARK: Surfaces & Borders (live-reactive to active AppThemePreset)

    public static var canvasBackdrop: Color { LiquidTokens.canvas }
    public static var chromeBackdrop: Color { LiquidTokens.canvasOpaque }
    public static var surface: Color { LiquidTokens.inputBackground }
    public static var panelFill: Color { LiquidTokens.card }
    public static var surfaceHover: Color { LiquidTokens.cardHover }
    public static var surfaceSelected: Color { LiquidTokens.signalFill }
    public static var hairline: Color { LiquidTokens.border }
    public static var hairlineStrong: Color { LiquidTokens.borderStrong }
    public static var panelShadow: Color { LiquidTokens.shadow }

    // MARK: High-Contrast Inks & Semantic Colors

    public static var inkPrimary: Color { LiquidTokens.ink }
    public static var inkSecondary: Color { LiquidTokens.inkSecondary }
    public static var inkMuted: Color { LiquidTokens.inkTertiary }
    public static var accent: Color { LiquidTokens.signalInk }
    public static var positive: Color { LiquidTokens.jadeInk }
    public static var negative: Color { LiquidTokens.vermilionInk }
    public static var warning: Color { LiquidTokens.ochreInk }

    // MARK: Type Scale

    public static let metricValue = Font.system(size: 21, weight: .bold).monospacedDigit()
    public static let metricUnit = Font.system(size: 10, weight: .semibold)
    public static let metricCaption = Font.system(size: 10.5, weight: .medium)
    public static let pageTitle = Font.system(size: 13.5, weight: .semibold)
    public static let sectionTitle = Font.system(size: 11.5, weight: .semibold)
    public static let body = Font.system(size: 12.5, weight: .medium)
    public static let footnote = Font.system(size: 10.5, weight: .regular)
    public static let nav = Font.system(size: 11.5, weight: .semibold)
    public static let value = Font.system(size: 13, weight: .semibold).monospacedDigit()
    public static let valueSmall = Font.system(size: 11.5, weight: .semibold).monospacedDigit()
    public static let label = Font.system(size: 11, weight: .medium)
    public static let rowTitle = Font.system(size: 12.5, weight: .semibold)
    public static let rowSubtitle = Font.system(size: 10.5, weight: .regular)

    // MARK: Motion

    public static let snap = Animation.spring(response: 0.26, dampingFraction: 0.86)
    public static let quick = Animation.easeOut(duration: 0.12)
    public static let page = Animation.spring(response: 0.30, dampingFraction: 0.88)
}

// MARK: - Brand App Logo

/// Displays the bundled macOS 27 Liquid Glass app icon (`AppLogo.png`) clipped to a
/// continuous squircle with a crisp specular glass rim.
public struct AppBrandLogo: View {
    public var size: CGFloat

    public init(size: CGFloat = 56) {
        self.size = size
    }

    private static let cachedImage: NSImage? = {
        guard let url = Bundle.module.url(forResource: "AppLogo", withExtension: "png") else { return nil }
        return NSImage(contentsOf: url)
    }()

    public var body: some View {
        let radius = size * 0.225
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        Group {
            if let nsImage = Self.cachedImage {
                Image(nsImage: nsImage)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size, height: size)
                    .clipShape(shape)
            } else {
                ZStack {
                    shape.fill(LiquidTokens.signalFill)
                    Image(systemName: "wifi.router.fill")
                        .font(.system(size: size * 0.44, weight: .semibold))
                        .foregroundStyle(LiquidTokens.signalInk)
                }
                .frame(width: size, height: size)
            }
        }
        .overlay(
            shape.strokeBorder(
                LinearGradient(
                    colors: [Color.white.opacity(0.85), Color.white.opacity(0.20)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1
            )
            .padding(0.5)
        )
        .overlay(shape.strokeBorder(LiquidTokens.borderStrong.opacity(0.75), lineWidth: 0.75))
        .shadow(color: LiquidTokens.shadow, radius: size * 0.14, x: 0, y: max(1, size * 0.05))
    }
}

// MARK: - Shared Components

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
        LiquidCard(padding: padding, spacing: spacing, content: content)
    }
}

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
                .foregroundStyle(LiquidTokens.ink)
                .lineLimit(1)
            if let trailing {
                Spacer(minLength: Theme.Space.xs)
                Text(trailing)
                    .font(Theme.footnote)
                    .foregroundStyle(LiquidTokens.inkSecondary)
                    .lineLimit(1)
            }
        }
    }
}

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
        case .positive: LiquidTokens.statusPositiveDot
        case .negative: LiquidTokens.vermilionInk
        case .warning: LiquidTokens.ochreInk
        case .neutral: LiquidTokens.inkTertiary
        case .accent: LiquidTokens.signalInk
        }
    }
}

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
    public var activeColor: Color = LiquidTokens.signalInk
    public var inactiveColor: Color = LiquidTokens.borderStrong
    public var barWidth: CGFloat = 3.5
    public var gap: CGFloat = 2.5
    public var unit: CGFloat = 2.6

    public init(level: Int?, activeColor: Color = LiquidTokens.signalInk,
                inactiveColor: Color = LiquidTokens.borderStrong,
                barWidth: CGFloat = 3.5, gap: CGFloat = 2.5, unit: CGFloat = 2.6) {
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

public struct MetricCell: View {
    public let value: String?
    public let unit: String?
    public let caption: String
    public var symbol: String? = nil
    public var accentColor: Color? = nil
    public var valueFont: Font = Theme.metricValue
    public var accessibilityValue: String?

    public init(value: String?, unit: String?, caption: String,
                symbol: String? = nil, accentColor: Color? = nil,
                valueFont: Font = Theme.metricValue, accessibilityValue: String? = nil) {
        self.value = value; self.unit = unit; self.caption = caption; self.symbol = symbol
        self.accentColor = accentColor
        self.valueFont = valueFont; self.accessibilityValue = accessibilityValue
    }

    public var body: some View {
        VStack(spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value ?? "—")
                    .font(valueFont)
                    .foregroundStyle(value == nil ? LiquidTokens.inkTertiary : LiquidTokens.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                    .contentTransition(.numericText())
                if let unit, value != nil {
                    Text(unit)
                        .font(Theme.metricUnit)
                        .foregroundStyle(accentColor ?? LiquidTokens.inkSecondary)
                        .fixedSize()
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity)

            HStack(spacing: 4) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(accentColor ?? LiquidTokens.inkTertiary)
                        .accessibilityHidden(true)
                }
                Text(caption)
                    .font(Theme.metricCaption)
                    .foregroundStyle(LiquidTokens.inkSecondary)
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
                        .foregroundStyle(LiquidTokens.inkTertiary)
                        .accessibilityHidden(true)
                }
                Text(label)
                    .font(Theme.label)
                    .foregroundStyle(LiquidTokens.inkSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            Text(value ?? "—")
                .font(valueFont)
                .foregroundStyle(value == nil ? LiquidTokens.inkTertiary : LiquidTokens.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .center))
    }
}

public struct AdaptingBadge: View {
    public var text: String?
    public init(_ text: String? = nil) { self.text = text }
    public var body: some View {
        LiquidBadge(text ?? L10n.t("适配中", "Adapting"), tone: .ochre, compact: true)
            .accessibilityLabel(L10n.t("功能适配中", "Feature adapting"))
    }
}

public struct QuietNote: View {
    public let text: String
    public init(_ text: String) { self.text = text }
    public var body: some View {
        Text(text)
            .font(Theme.footnote)
            .foregroundStyle(LiquidTokens.inkSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Signal Quality

public struct LevelMeter: View {
    public let level: Int
    public let tint: Color
    public init(level: Int, tint: Color) {
        self.level = level; self.tint = tint
    }

    public var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<5, id: \.self) { index in
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(index < level ? tint : LiquidTokens.well)
                    .frame(width: 5, height: 5)
            }
        }
        .accessibilityHidden(true)
    }
}

public enum SignalQuality {
    public static func rssi(_ value: Double?) -> (level: Int, tint: Color) {
        guard let value, value.isFinite else { return (0, LiquidTokens.inkTertiary) }
        if value > -65 { return (5, LiquidTokens.jadeInk) }
        if value > -75 { return (4, LiquidTokens.signalInk) }
        if value > -85 { return (3, LiquidTokens.ochreInk) }
        if value > -95 { return (2, LiquidTokens.ochreInk) }
        return (1, LiquidTokens.vermilionInk)
    }

    public static func rsrp(_ value: Double?) -> (level: Int, tint: Color) {
        guard let value else { return (0, LiquidTokens.inkTertiary) }
        if value >= -80 { return (5, LiquidTokens.jadeInk) }
        if value >= -90 { return (4, LiquidTokens.signalInk) }
        if value >= -100 { return (3, LiquidTokens.ochreInk) }
        if value >= -110 { return (2, LiquidTokens.ochreInk) }
        return (1, LiquidTokens.vermilionInk)
    }

    public static func rsrq(_ value: Double?) -> (level: Int, tint: Color) {
        guard let value else { return (0, LiquidTokens.inkTertiary) }
        if value >= -10 { return (5, LiquidTokens.jadeInk) }
        if value >= -15 { return (4, LiquidTokens.ochreInk) }
        if value >= -20 { return (2, LiquidTokens.vermilionInk) }
        return (1, LiquidTokens.vermilionInk)
    }

    public static func sinr(_ value: Double?) -> (level: Int, tint: Color) {
        guard let value else { return (0, LiquidTokens.inkTertiary) }
        if value >= 20 { return (5, LiquidTokens.jadeInk) }
        if value >= 13 { return (4, LiquidTokens.signalInk) }
        if value >= 7 { return (3, LiquidTokens.ochreInk) }
        if value >= 0 { return (2, LiquidTokens.ochreInk) }
        return (1, LiquidTokens.vermilionInk)
    }
}

// MARK: - Status Banner

public struct StatusBanner: View {
    public enum Tone { case error, success, info }

    public let text: String
    public let tone: Tone

    public init(text: String, tone: Tone) {
        self.text = text; self.tone = tone
    }

    private var alertTone: LiquidAlertTone {
        switch tone {
        case .error: .destructive
        case .success: .success
        case .info: .info
        }
    }

    public var body: some View {
        LiquidAlert(alertTone, message: text, allowCopy: true)
    }
}

// MARK: - Native Material

public struct VisualEffectBackground: NSViewRepresentable {
    public var material: NSVisualEffectView.Material
    public init(material: NSVisualEffectView.Material = .underWindowBackground) { self.material = material }

    public func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = .behindWindow
        view.state = .active
        view.isEmphasized = false
        return view
    }

    public func updateNSView(_ view: NSVisualEffectView, context: Context) {
        if view.material != material { view.material = material }
        if view.state != .active { view.state = .active }
    }
}
