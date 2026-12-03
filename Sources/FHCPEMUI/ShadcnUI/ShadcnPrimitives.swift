import SwiftUI
import AppKit
import FHCPECore

// MARK: - ShadcnCard

/// Flat-elevated shadcn/ui card with crisp 1pt border and subtle elevation shadow.
public struct ShadcnCard<Content: View>: View {
    public var padding: CGFloat
    public var spacing: CGFloat
    public var radius: CGFloat
    @ViewBuilder public let content: () -> Content

    public init(padding: CGFloat = 12, spacing: CGFloat = 10,
                radius: CGFloat = ShadcnTokens.Radius.card,
                @ViewBuilder content: @escaping () -> Content) {
        self.padding = padding
        self.spacing = spacing
        self.radius = radius
        self.content = content
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        VStack(alignment: .leading, spacing: spacing) {
            content()
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ShadcnTokens.card, in: shape)
        .overlay(shape.strokeBorder(ShadcnTokens.border, lineWidth: 1))
        .shadow(color: ShadcnTokens.shadow, radius: 3, x: 0, y: 1)
    }
}

// MARK: - ShadcnSeparator

/// Crisp hairline divider using `ShadcnTokens.border`.
public struct ShadcnSeparator: View {
    public var leadingInset: CGFloat
    public var trailingInset: CGFloat

    public init(leadingInset: CGFloat = 0, trailingInset: CGFloat = 0) {
        self.leadingInset = leadingInset
        self.trailingInset = trailingInset
    }

    public var body: some View {
        Rectangle()
            .fill(ShadcnTokens.border)
            .frame(height: 1)
            .padding(.leading, leadingInset)
            .padding(.trailing, trailingInset)
    }
}

// MARK: - ShadcnButtonStyle

public enum ShadcnButtonVariant: Sendable {
    case primary
    case accent
    case secondary
    case outline
    case ghost
    case destructive
    case destructiveOutline
}

public enum ShadcnButtonSize: Sendable {
    case md
    case sm
    case xs
    case icon
    case iconSm
}

/// Shadcn button style. Never applies `.buttonStyle` internally so macOS AXButton tree remains intact.
public struct ShadcnButtonStyle: ButtonStyle {
    public let variant: ShadcnButtonVariant
    public let size: ShadcnButtonSize
    public let fullWidth: Bool
    public let pill: Bool

    public init(_ variant: ShadcnButtonVariant = .primary,
                size: ShadcnButtonSize = .md,
                fullWidth: Bool = false,
                pill: Bool = false) {
        self.variant = variant
        self.size = size
        self.fullWidth = fullWidth
        self.pill = pill
    }

    public func makeBody(configuration: Configuration) -> some View {
        ShadcnButtonBody(configuration: configuration, variant: variant, size: size,
                         fullWidth: fullWidth, pill: pill)
    }

    private struct ShadcnButtonBody: View {
        let configuration: Configuration
        let variant: ShadcnButtonVariant
        let size: ShadcnButtonSize
        let fullWidth: Bool
        let pill: Bool

        @Environment(\.isEnabled) private var enabled
        @State private var hovering = false

        private var pressed: Bool { configuration.isPressed }
        private var shape: RoundedRectangle {
            RoundedRectangle(
                cornerRadius: pill ? height / 2 : ShadcnTokens.Radius.control,
                style: pill ? .circular : .continuous
            )
        }

        private var height: CGFloat {
            switch size {
            case .md: 32
            case .sm: 26
            case .xs: 22
            case .icon: 28
            case .iconSm: 24
            }
        }

        private var horizontalPadding: CGFloat {
            switch size {
            case .md: 12
            case .sm: 10
            case .xs: 8
            case .icon, .iconSm: 0
            }
        }

        private var font: Font {
            switch size {
            case .md: .system(size: 12, weight: .semibold)
            case .sm: .system(size: 11, weight: .semibold)
            case .xs: .system(size: 10, weight: .semibold)
            case .icon: .system(size: 12, weight: .semibold)
            case .iconSm: .system(size: 10.5, weight: .semibold)
            }
        }

        private var isIcon: Bool { size == .icon || size == .iconSm }

        private var foreground: Color {
            guard enabled else { return ShadcnTokens.subtleForeground }
            switch variant {
            case .primary: return ShadcnTokens.primaryForeground
            case .accent: return .white
            case .secondary: return ShadcnTokens.foreground
            case .outline: return ShadcnTokens.foreground
            case .ghost: return hovering ? ShadcnTokens.foreground : ShadcnTokens.mutedForeground
            case .destructive: return .white
            case .destructiveOutline: return ShadcnTokens.destructiveInk
            }
        }

        private var background: Color {
            guard enabled else {
                return variant == .ghost ? .clear : ShadcnTokens.muted
            }
            switch variant {
            case .primary: return hovering ? ShadcnTokens.primaryHover : ShadcnTokens.primary
            case .accent: return hovering ? ShadcnTokens.accentHover : ShadcnTokens.accent
            case .secondary: return hovering ? ShadcnTokens.secondaryHover : ShadcnTokens.secondary
            case .outline: return hovering ? ShadcnTokens.cardHover : ShadcnTokens.card
            case .ghost: return hovering ? ShadcnTokens.muted : .clear
            case .destructive: return hovering ? ShadcnTokens.destructiveHover : ShadcnTokens.destructive
            case .destructiveOutline: return hovering ? ShadcnTokens.destructiveFill.opacity(0.95) : ShadcnTokens.destructiveFill
            }
        }

        private var borderColor: Color {
            guard enabled else {
                return variant == .ghost ? .clear : ShadcnTokens.border
            }
            switch variant {
            case .outline: return hovering ? ShadcnTokens.borderStrong : ShadcnTokens.borderStrong
            case .destructiveOutline: return ShadcnTokens.destructiveBorder
            case .secondary: return ShadcnTokens.border
            default: return .clear
            }
        }

        var body: some View {
            configuration.label
                .font(font)
                .foregroundStyle(foreground)
                .padding(.horizontal, horizontalPadding)
                .frame(width: isIcon ? height : nil, height: height)
                .frame(maxWidth: fullWidth ? .infinity : nil)
                .background(background, in: shape)
                .overlay(shape.strokeBorder(borderColor, lineWidth: borderColor == .clear ? 0 : 1))
                .contentShape(shape)
                .scaleEffect(pressed && enabled ? 0.985 : 1.0)
                .opacity(pressed && enabled ? 0.90 : 1.0)
                .animation(.easeOut(duration: 0.12), value: hovering)
                .animation(.easeOut(duration: 0.10), value: pressed)
                .onHover { hovering = $0 }
        }
    }
}

// MARK: - ShadcnBadge

public enum ShadcnBadgeVariant: Sendable {
    case `default`
    case secondary
    case outline
    case accent
    case success
    case warning
    case destructive
    case wired
}

/// High-contrast compact pill badge with paired semantic ink, fill, and border.
public struct ShadcnBadge: View {
    public let text: String
    public let variant: ShadcnBadgeVariant
    public let symbol: String?
    public let dotTone: StatusDot.Tone?
    public let compact: Bool

    public init(_ text: String, variant: ShadcnBadgeVariant = .secondary,
                symbol: String? = nil, dot: StatusDot.Tone? = nil, compact: Bool = false) {
        self.text = text
        self.variant = variant
        self.symbol = symbol
        self.dotTone = dot
        self.compact = compact
    }

    private var colors: (fg: Color, bg: Color, border: Color) {
        switch variant {
        case .default:
            return (ShadcnTokens.primaryForeground, ShadcnTokens.primary, .clear)
        case .secondary:
            return (ShadcnTokens.mutedForeground, ShadcnTokens.muted, ShadcnTokens.border)
        case .outline:
            return (ShadcnTokens.mutedForeground, ShadcnTokens.card, ShadcnTokens.borderStrong)
        case .accent:
            return (ShadcnTokens.accentInk, ShadcnTokens.accentFill, ShadcnTokens.accentBorder)
        case .success:
            return (ShadcnTokens.positiveInk, ShadcnTokens.positiveFill, ShadcnTokens.positiveBorder)
        case .warning:
            return (ShadcnTokens.warningInk, ShadcnTokens.warningFill, ShadcnTokens.warningBorder)
        case .destructive:
            return (ShadcnTokens.destructiveInk, ShadcnTokens.destructiveFill, ShadcnTokens.destructiveBorder)
        case .wired:
            return (ShadcnTokens.wiredInk, ShadcnTokens.wiredFill, ShadcnTokens.wiredBorder)
        }
    }

    public var body: some View {
        let palette = colors
        HStack(spacing: compact ? 3 : 4) {
            if let dotTone {
                StatusDot(dotTone, size: compact ? 5 : 6)
            }
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: compact ? 8.5 : 9.5, weight: .semibold))
            }
            Text(text)
                .font(.system(size: compact ? 9 : 9.5, weight: .semibold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .foregroundStyle(palette.fg)
        .padding(.horizontal, compact ? 5.5 : 7)
        .padding(.vertical, compact ? 2 : 2.5)
        .background(palette.bg, in: Capsule())
        .overlay(Capsule().strokeBorder(palette.border, lineWidth: palette.border == .clear ? 0 : 0.75))
        .fixedSize(horizontal: true, vertical: false)
    }
}

// MARK: - ShadcnAlert

public enum ShadcnAlertTone: Sendable {
    case info
    case success
    case warning
    case destructive
}

/// Inline shadcn alert banner with icon, selectable wrapped text, and optional trailing actions.
public struct ShadcnAlert<Trailing: View>: View {
    public let tone: ShadcnAlertTone
    public let message: String
    public let allowCopy: Bool
    @ViewBuilder public let trailing: () -> Trailing

    public init(_ tone: ShadcnAlertTone, message: String, allowCopy: Bool = false,
                @ViewBuilder trailing: @escaping () -> Trailing) {
        self.tone = tone
        self.message = message
        self.allowCopy = allowCopy
        self.trailing = trailing
    }

    private var style: (fg: Color, bg: Color, border: Color, symbol: String) {
        switch tone {
        case .info:
            return (ShadcnTokens.accentInk, ShadcnTokens.accentFill, ShadcnTokens.accentBorder, "info.circle.fill")
        case .success:
            return (ShadcnTokens.positiveInk, ShadcnTokens.positiveFill, ShadcnTokens.positiveBorder, "checkmark.circle.fill")
        case .warning:
            return (ShadcnTokens.warningInk, ShadcnTokens.warningFill, ShadcnTokens.warningBorder, "exclamationmark.triangle.fill")
        case .destructive:
            return (ShadcnTokens.destructiveInk, ShadcnTokens.destructiveFill, ShadcnTokens.destructiveBorder, "exclamationmark.octagon.fill")
        }
    }

    public var body: some View {
        let s = style
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: s.symbol)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(s.fg)
                .padding(.top, 1)
                .accessibilityHidden(true)

            Text(message)
                .font(.system(size: 10.5, weight: .medium))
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
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(L10n.t("复制内容", "Copy message"))
                .accessibilityLabel(L10n.t("复制提示内容", "Copy alert message"))
            }

            trailing()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(s.bg, in: shape)
        .overlay(shape.strokeBorder(s.border, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

public extension ShadcnAlert where Trailing == EmptyView {
    init(_ tone: ShadcnAlertTone, message: String, allowCopy: Bool = false) {
        self.init(tone, message: message, allowCopy: allowCopy) { EmptyView() }
    }
}

// MARK: - ShadcnEmptyState

/// Centered empty/offline state with muted rounded icon badge, title, subtitle, and optional CTA.
public struct ShadcnEmptyState: View {
    public let symbol: String
    public let title: String
    public let subtitle: String?
    public let actionTitle: String?
    public let onAction: (() -> Void)?

    public init(symbol: String, title: String, subtitle: String? = nil,
                actionTitle: String? = nil, onAction: (() -> Void)? = nil) {
        self.symbol = symbol
        self.title = title
        self.subtitle = subtitle
        self.actionTitle = actionTitle
        self.onAction = onAction
    }

    public var body: some View {
        VStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: ShadcnTokens.Radius.card, style: .continuous)
                    .fill(ShadcnTokens.muted)
                    .frame(width: 40, height: 40)
                RoundedRectangle(cornerRadius: ShadcnTokens.Radius.card, style: .continuous)
                    .strokeBorder(ShadcnTokens.border, lineWidth: 1)
                    .frame(width: 40, height: 40)
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(ShadcnTokens.mutedForeground)
            }
            .accessibilityHidden(true)

            Text(title)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(ShadcnTokens.foreground)
                .multilineTextAlignment(.center)

            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(ShadcnTokens.mutedForeground)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12)
            }

            if let actionTitle, let onAction {
                Button(actionTitle, action: onAction)
                    .buttonStyle(ShadcnButtonStyle(.outline, size: .sm))
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
    }
}
