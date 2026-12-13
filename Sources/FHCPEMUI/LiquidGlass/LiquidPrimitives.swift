import SwiftUI
import AppKit
import FHCPECore

// MARK: - Atmospheric Backdrop

/// Layered macOS 27 Liquid Glass atmospheric backdrop: system behind-window translucency
/// fused with a serene dual-lobe optical teal/sapphire light field so floating glass chrome
/// refracts tangible depth in both Light and Dark appearances.
public struct LiquidCanvasBackdrop: View {
    public var material: NSVisualEffectView.Material
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    public init(material: NSVisualEffectView.Material = .underWindowBackground) {
        self.material = material
    }

    public var body: some View {
        ZStack {
            if !reduceTransparency {
                VisualEffectBackground(material: material)
            }
            (reduceTransparency ? LiquidTokens.canvasOpaque : LiquidTokens.canvas)

            // Dual-lobe optical ambient glow — subtle enough for dense data legibility,
            // luminous enough to give Liquid Glass surfaces depth and sheen.
            GeometryReader { geo in
                ZStack {
                    RadialGradient(
                        colors: [LiquidTokens.ambientTeal, .clear],
                        center: .init(x: 0.16, y: 0.08),
                        startRadius: 10,
                        endRadius: max(geo.size.width, geo.size.height) * 0.72
                    )
                    RadialGradient(
                        colors: [LiquidTokens.ambientSapphire, .clear],
                        center: .init(x: 0.88, y: 0.92),
                        startRadius: 10,
                        endRadius: max(geo.size.width, geo.size.height) * 0.68
                    )
                }
            }
            .allowsHitTesting(false)
        }
        .ignoresSafeArea()
    }
}

// MARK: - Specular Edge Gradient

private extension LiquidTokens {
    static var specularRimGradient: LinearGradient {
        LinearGradient(
            colors: [specularTop, border, specularBottom],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

// MARK: - Native Liquid Glass Surface Modifier

/// Applies native macOS 26/27 `.glassEffect` when hardware Liquid Glass is active,
/// and a calibrated specular frosted glass rendering when reduced transparency or
/// offscreen bitmap rendering is enabled.
public struct LiquidGlassModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let tint: Color?
    let interactive: Bool
    let fallbackFill: Color
    let shadowRadius: CGFloat

    @Environment(\.fhcpemGlassEnabled) private var glassEnabled
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    public func body(content: Content) -> some View {
        if #available(macOS 26.0, *), glassEnabled, !reduceTransparency {
            let baseGlass: Glass = {
                var g = Glass.regular
                if let tint { g = g.tint(tint) }
                if interactive { g = g.interactive() }
                return g
            }()
            content
                .glassEffect(baseGlass, in: shape)
                .overlay(
                    shape.inset(by: 0.5)
                        .strokeBorder(LiquidTokens.specularRimGradient, lineWidth: 0.75)
                        .allowsHitTesting(false)
                )
        } else {
            content
                .background {
                    ZStack {
                        shape.fill(fallbackFill)
                        if let tint {
                            shape.fill(tint)
                        }
                    }
                }
                .overlay(
                    shape.inset(by: 0.5)
                        .strokeBorder(LiquidTokens.specularRimGradient, lineWidth: 0.85)
                        .allowsHitTesting(false)
                )
                .overlay(
                    shape.strokeBorder(LiquidTokens.border, lineWidth: 0.75)
                        .allowsHitTesting(false)
                )
                .shadow(color: shadowRadius > 0 ? LiquidTokens.shadow : .clear,
                        radius: shadowRadius, x: 0, y: shadowRadius > 0 ? 2 : 0)
        }
    }
}

public extension View {
    func liquidGlass<S: InsettableShape>(
        in shape: S,
        tint: Color? = nil,
        interactive: Bool = false,
        fallbackFill: Color = LiquidTokens.glassChrome,
        shadowRadius: CGFloat = 8
    ) -> some View {
        modifier(LiquidGlassModifier(
            shape: shape,
            tint: tint,
            interactive: interactive,
            fallbackFill: fallbackFill,
            shadowRadius: shadowRadius
        ))
    }
}

// MARK: - LiquidCard

/// High-density translucent content surface with specular top catchlight and concentric corners.
public struct LiquidCard<Content: View>: View {
    public var padding: CGFloat
    public var spacing: CGFloat
    public var radius: CGFloat
    public var tint: Color?
    public var fillHeight: Bool
    @ViewBuilder public let content: () -> Content

    public init(
        padding: CGFloat = 12,
        spacing: CGFloat = 10,
        radius: CGFloat = LiquidTokens.Radius.card,
        tint: Color? = nil,
        fillHeight: Bool = false,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.padding = padding
        self.spacing = spacing
        self.radius = radius
        self.tint = tint
        self.fillHeight = fillHeight
        self.content = content
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        VStack(alignment: .leading, spacing: spacing) {
            content()
        }
        .padding(padding)
        .frame(maxWidth: .infinity, maxHeight: fillHeight ? .infinity : nil, alignment: .topLeading)
        .background {
            ZStack {
                shape
                    .fill(LiquidTokens.card)
                    .shadow(color: LiquidTokens.shadow, radius: 5, x: 0, y: 2)
                if let tint {
                    shape.fill(tint)
                }
            }
        }
        .overlay(
            shape.inset(by: 0.5)
                .strokeBorder(LiquidTokens.specularRimGradient, lineWidth: 0.85)
                .allowsHitTesting(false)
        )
        .overlay(
            shape.strokeBorder(LiquidTokens.border, lineWidth: 0.75)
                .allowsHitTesting(false)
        )
    }
}

// MARK: - LiquidHeroPrism

/// Signature optical prism hero surface used for the primary carrier & live signal banner.
/// Combines a directional specular glass sheen with an optical teal-to-sapphire rim.
public struct LiquidHeroPrism<Content: View>: View {
    public var padding: CGFloat
    public var spacing: CGFloat
    public var radius: CGFloat
    public var isLive: Bool
    public var fillHeight: Bool
    @ViewBuilder public let content: () -> Content

    public init(
        padding: CGFloat = 14,
        spacing: CGFloat = 10,
        radius: CGFloat = LiquidTokens.Radius.card + 2,
        isLive: Bool = true,
        fillHeight: Bool = false,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.padding = padding
        self.spacing = spacing
        self.radius = radius
        self.isLive = isLive
        self.fillHeight = fillHeight
        self.content = content
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        VStack(alignment: .leading, spacing: spacing) {
            content()
        }
        .padding(padding)
        .frame(maxWidth: .infinity, maxHeight: fillHeight ? .infinity : nil, alignment: .topLeading)
        .background {
            ZStack {
                shape
                    .fill(LiquidTokens.cardProminent)
                    .shadow(color: LiquidTokens.shadow, radius: 6, x: 0, y: 2)
                LinearGradient(
                    colors: [
                        LiquidTokens.specularTop.opacity(0.18),
                        Color.clear
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .clipShape(shape)
            }
        }
        .overlay(
            shape.inset(by: 0.5)
                .strokeBorder(
                    LinearGradient(
                        colors: [LiquidTokens.specularTop, LiquidTokens.borderStrong, LiquidTokens.border],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.85
                )
                .allowsHitTesting(false)
        )
    }
}

// MARK: - LiquidSeparator

public struct LiquidSeparator: View {
    public var leadingInset: CGFloat
    public var trailingInset: CGFloat

    public init(leadingInset: CGFloat = 0, trailingInset: CGFloat = 0) {
        self.leadingInset = leadingInset
        self.trailingInset = trailingInset
    }

    public var body: some View {
        Rectangle()
            .fill(LiquidTokens.border)
            .frame(height: 0.75)
            .padding(.leading, leadingInset)
            .padding(.trailing, trailingInset)
    }
}

// MARK: - LiquidButtonStyle

public enum LiquidButtonVariant: Sendable {
    case primary
    case wavelength
    case glass
    case secondary
    case ghost
    case destructive
    case destructiveGlass
}

public enum LiquidButtonSize: Sendable {
    case md
    case sm
    case xs
    case icon
    case iconSm
}

public struct LiquidButtonStyle: ButtonStyle {
    public let variant: LiquidButtonVariant
    public let size: LiquidButtonSize
    public let fullWidth: Bool
    public let pill: Bool

    public init(
        _ variant: LiquidButtonVariant = .primary,
        size: LiquidButtonSize = .md,
        fullWidth: Bool = false,
        pill: Bool = true
    ) {
        self.variant = variant
        self.size = size
        self.fullWidth = fullWidth
        self.pill = pill
    }

    public func makeBody(configuration: Configuration) -> some View {
        LiquidButtonBody(
            configuration: configuration,
            variant: variant,
            size: size,
            fullWidth: fullWidth,
            pill: pill
        )
    }

    private struct LiquidButtonBody: View {
        let configuration: Configuration
        let variant: LiquidButtonVariant
        let size: LiquidButtonSize
        let fullWidth: Bool
        let pill: Bool

        @Environment(\.isEnabled) private var enabled
        @Environment(\.fhcpemGlassEnabled) private var glassEnabled
        @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
        @State private var hovering = false

        private var pressed: Bool { configuration.isPressed }
        private var height: CGFloat {
            switch size {
            case .md: 33
            case .sm: 27
            case .xs: 23
            case .icon: 29
            case .iconSm: 25
            }
        }
        private var horizontalPadding: CGFloat {
            switch size {
            case .md: 14
            case .sm: 11
            case .xs: 9
            case .icon, .iconSm: 0
            }
        }
        private var font: Font {
            switch size {
            case .md: .system(size: 12.5, weight: .semibold)
            case .sm: .system(size: 11.5, weight: .semibold)
            case .xs: .system(size: 10.5, weight: .semibold)
            case .icon: .system(size: 12, weight: .semibold)
            case .iconSm: .system(size: 10.5, weight: .semibold)
            }
        }
        private var isIcon: Bool { size == .icon || size == .iconSm }
        private var shape: RoundedRectangle {
            RoundedRectangle(
                cornerRadius: pill ? height / 2 : LiquidTokens.Radius.control,
                style: pill ? .circular : .continuous
            )
        }

        private var foreground: Color {
            guard enabled else { return LiquidTokens.inkTertiary }
            switch variant {
            case .primary: return LiquidTokens.signalForeground
            case .wavelength: return LiquidTokens.signalForeground
            case .glass: return LiquidTokens.ink
            case .secondary: return LiquidTokens.ink
            case .ghost: return hovering ? LiquidTokens.ink : LiquidTokens.inkSecondary
            case .destructive: return LiquidTokens.signalForeground
            case .destructiveGlass: return LiquidTokens.vermilionInk
            }
        }

        private var backgroundFill: Color {
            guard enabled else {
                return variant == .ghost ? .clear : LiquidTokens.well
            }
            switch variant {
            case .primary: return hovering ? LiquidTokens.signalHover : LiquidTokens.signal
            case .wavelength: return hovering ? LiquidTokens.wavelengthHover : LiquidTokens.wavelength
            case .glass: return hovering ? LiquidTokens.cardHover : LiquidTokens.glassCapsule
            case .secondary: return hovering ? LiquidTokens.controlHover : LiquidTokens.controlFill
            case .ghost: return hovering ? LiquidTokens.well : .clear
            case .destructive: return hovering ? LiquidTokens.vermilionHover : LiquidTokens.vermilion
            case .destructiveGlass: return hovering ? LiquidTokens.vermilion.opacity(0.24) : LiquidTokens.vermilionFill
            }
        }

        private var borderColor: Color {
            guard enabled else {
                return variant == .ghost ? .clear : LiquidTokens.border
            }
            switch variant {
            case .glass: return hovering ? LiquidTokens.borderStrong : LiquidTokens.border
            case .secondary: return LiquidTokens.border
            case .destructiveGlass: return LiquidTokens.vermilionBorder
            case .primary: return LiquidTokens.specularTop.opacity(0.35)
            default: return .clear
            }
        }

        var body: some View {
            styledBody
                .scaleEffect(pressed && enabled ? 0.975 : 1.0)
                .opacity(pressed && enabled ? 0.90 : 1.0)
                .animation(.easeOut(duration: 0.09), value: pressed)
                .onHover { hovering = $0 }
        }

        @ViewBuilder private var styledBody: some View {
            let label = configuration.label
                .font(font)
                .foregroundStyle(foreground)
                .padding(.horizontal, horizontalPadding)
                .frame(width: isIcon ? height : nil, height: height)
                .frame(maxWidth: fullWidth ? .infinity : nil)
                .contentShape(shape)

            if #available(macOS 26.0, *), glassEnabled, !reduceTransparency,
               variant == .glass || variant == .destructiveGlass {
                label
                    .glassEffect(
                        variant == .destructiveGlass
                            ? .regular.tint(LiquidTokens.vermilion.opacity(0.16)).interactive(enabled)
                            : .regular.interactive(enabled),
                        in: shape
                    )
                    .overlay(
                        shape.strokeBorder(borderColor, lineWidth: 0.75)
                            .allowsHitTesting(false)
                    )
                    .opacity(enabled ? 1.0 : 0.48)
            } else {
                label
                    .background {
                        shape
                            .fill(backgroundFill)
                            .overlay(
                                shape.inset(by: 0.5)
                                    .strokeBorder(
                                        variant == .glass
                                            ? LiquidTokens.specularRimGradient
                                            : LinearGradient(colors: [borderColor], startPoint: .top, endPoint: .bottom),
                                        lineWidth: borderColor == .clear ? 0 : 0.85
                                    )
                            )
                    }
            }
        }
    }
}

// MARK: - LiquidBadge

public enum LiquidBadgeTone: Sendable {
    case signal
    case wavelength
    case jade
    case ochre
    case vermilion
    case neutral
    case glass
}

public struct LiquidBadge: View {
    public let text: String
    public let tone: LiquidBadgeTone
    public let symbol: String?
    public let dotTone: StatusDot.Tone?
    public let compact: Bool

    public init(
        _ text: String,
        tone: LiquidBadgeTone = .neutral,
        symbol: String? = nil,
        dot: StatusDot.Tone? = nil,
        compact: Bool = false
    ) {
        self.text = text
        self.tone = tone
        self.symbol = symbol
        self.dotTone = dot
        self.compact = compact
    }

    private var colors: (fg: Color, bg: Color, border: Color) {
        switch tone {
        case .signal:
            return (LiquidTokens.signalInk, LiquidTokens.signalFill, LiquidTokens.signalBorder)
        case .wavelength:
            return (LiquidTokens.wavelengthInk, LiquidTokens.wavelengthFill, LiquidTokens.wavelengthBorder)
        case .jade:
            return (LiquidTokens.jadeInk, LiquidTokens.jadeFill, LiquidTokens.jadeBorder)
        case .ochre:
            return (LiquidTokens.ochreInk, LiquidTokens.ochreFill, LiquidTokens.ochreBorder)
        case .vermilion:
            return (LiquidTokens.vermilionInk, LiquidTokens.vermilionFill, LiquidTokens.vermilionBorder)
        case .neutral:
            return (LiquidTokens.inkSecondary, LiquidTokens.well, LiquidTokens.border)
        case .glass:
            return (LiquidTokens.ink, LiquidTokens.glassCapsule, LiquidTokens.borderStrong)
        }
    }

    public var body: some View {
        let p = colors
        HStack(spacing: compact ? 3.5 : 4.5) {
            if let dotTone {
                StatusDot(dotTone, size: compact ? 5 : 6)
            }
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: compact ? 8.5 : 9.5, weight: .semibold))
            }
            Text(text)
                .font(.system(size: compact ? 9.5 : 10, weight: .semibold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .foregroundStyle(p.fg)
        .padding(.horizontal, compact ? 6 : 7.5)
        .padding(.vertical, compact ? 2 : 2.5)
        .background(p.bg, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(p.border, lineWidth: 0.75))
        .fixedSize(horizontal: true, vertical: false)
    }
}

// MARK: - LiquidAlert

public enum LiquidAlertTone: Sendable {
    case info
    case success
    case warning
    case destructive
}

public struct LiquidAlert<Trailing: View>: View {
    public let tone: LiquidAlertTone
    public let message: String
    public let allowCopy: Bool
    @ViewBuilder public let trailing: () -> Trailing

    public init(
        _ tone: LiquidAlertTone,
        message: String,
        allowCopy: Bool = false,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.tone = tone
        self.message = message
        self.allowCopy = allowCopy
        self.trailing = trailing
    }

    private var style: (fg: Color, bg: Color, border: Color, symbol: String) {
        switch tone {
        case .info:
            return (LiquidTokens.signalInk, LiquidTokens.signalFill, LiquidTokens.signalBorder, "info.circle.fill")
        case .success:
            return (LiquidTokens.jadeInk, LiquidTokens.jadeFill, LiquidTokens.jadeBorder, "checkmark.circle.fill")
        case .warning:
            return (LiquidTokens.ochreInk, LiquidTokens.ochreFill, LiquidTokens.ochreBorder, "exclamationmark.triangle.fill")
        case .destructive:
            return (LiquidTokens.vermilionInk, LiquidTokens.vermilionFill, LiquidTokens.vermilionBorder, "exclamationmark.octagon.fill")
        }
    }

    public var body: some View {
        let s = style
        let shape = RoundedRectangle(cornerRadius: LiquidTokens.Radius.insetCard, style: .continuous)
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: s.symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(s.fg)
                .padding(.top, 1)
                .accessibilityHidden(true)

            Text(message)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(s.fg)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)

            if allowCopy {
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(message, forType: .string)
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(s.fg)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(L10n.t("复制内容", "Copy message"))
                .accessibilityLabel(L10n.t("复制提示内容", "Copy alert message"))
            }

            trailing()
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(s.bg, in: shape)
        .overlay(shape.strokeBorder(s.border, lineWidth: 0.85))
        .accessibilityElement(children: .combine)
    }
}

public extension LiquidAlert where Trailing == EmptyView {
    init(_ tone: LiquidAlertTone, message: String, allowCopy: Bool = false) {
        self.init(tone, message: message, allowCopy: allowCopy) { EmptyView() }
    }
}

// MARK: - LiquidEmptyState

public struct LiquidEmptyState: View {
    public let symbol: String
    public let title: String
    public let subtitle: String?
    public let actionTitle: String?
    public let onAction: (() -> Void)?

    public init(
        symbol: String,
        title: String,
        subtitle: String? = nil,
        actionTitle: String? = nil,
        onAction: (() -> Void)? = nil
    ) {
        self.symbol = symbol
        self.title = title
        self.subtitle = subtitle
        self.actionTitle = actionTitle
        self.onAction = onAction
    }

    public var body: some View {
        VStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(LiquidTokens.well)
                    .frame(width: 44, height: 44)
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(LiquidTokens.specularRimGradient, lineWidth: 0.85)
                    .frame(width: 44, height: 44)
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(LiquidTokens.inkSecondary)
            }
            .accessibilityHidden(true)

            Text(title)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(LiquidTokens.ink)
                .multilineTextAlignment(.center)

            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundStyle(LiquidTokens.inkSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 320)
            }

            if let actionTitle, let onAction {
                Button(actionTitle, action: onAction)
                    .buttonStyle(LiquidButtonStyle(.glass, size: .sm, pill: true))
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
    }
}
