import SwiftUI
import AppKit
import FHCPECore

// MARK: - Sub-page bar

/// Crisp shadcn subpage header bar: outline Back button, centered title, optional outline icon action,
/// and 1pt bottom separator.
public struct SubpageBar: View {
    public let title: String
    public let actionSymbol: String?
    public let actionLabel: String?
    public let onAction: (() -> Void)?
    public let onBack: () -> Void

    public init(title: String, actionSymbol: String? = nil, actionLabel: String? = nil,
                onAction: (() -> Void)? = nil, onBack: @escaping () -> Void) {
        self.title = title
        self.actionSymbol = actionSymbol
        self.actionLabel = actionLabel
        self.onAction = onAction
        self.onBack = onBack
    }

    public var body: some View {
        ZStack {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(ShadcnTokens.foreground)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .padding(.horizontal, 80)

            HStack(spacing: 0) {
                Button(action: onBack) {
                    HStack(spacing: 3) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 10, weight: .semibold))
                        Text(L10n.t("返回", "Back"))
                            .font(.system(size: 11, weight: .medium))
                    }
                }
                .buttonStyle(ShadcnButtonStyle(.outline, size: .sm, pill: true))
                .accessibilityLabel(L10n.t("返回上一级", "Go back"))

                Spacer(minLength: 0)

                if let symbol = actionSymbol, let action = onAction {
                    Button(action: action) {
                        Image(systemName: symbol)
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    .buttonStyle(ShadcnButtonStyle(.outline, size: .iconSm, pill: true))
                    .accessibilityLabel(actionLabel ?? title)
                }
            }
        }
        .padding(.horizontal, Theme.contentPadding)
        .frame(height: 38)
        .overlay(alignment: .bottom) {
            ShadcnSeparator()
        }
    }
}

// MARK: - Bottom tab bar

/// Floating capsule dock tab bar: uses native macOS 26 Liquid Glass when available and
/// falls back to a calibrated Zinc frosted capsule with crisp border and soft elevation.
public struct BottomGlassTabBar: View {
    public struct Item: Identifiable {
        public let id: Int
        public let title: String
        public let symbol: String
        public init(id: Int, title: String, symbol: String) {
            self.id = id; self.title = title; self.symbol = symbol
        }
    }

    public let items: [Item]
    @Binding public var selection: Int
    public let deviceCount: Int?
    public let unread: Int?

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.fhcpemGlassEnabled) private var glassEnabled

    public init(items: [Item], selection: Binding<Int>, deviceCount: Int?, unread: Int?) {
        self.items = items; self._selection = selection
        self.deviceCount = deviceCount; self.unread = unread
    }

    public var body: some View {
        HStack(spacing: 3) {
            ForEach(items) { item in
                tab(item)
            }
        }
        .padding(4)
        .background { dockBackground }
        .contentShape(Capsule(style: .circular))
        .padding(.horizontal, Theme.contentPadding)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L10n.t("页面导航", "Page navigation"))
    }

    @ViewBuilder private var dockBackground: some View {
        let capsule = Capsule(style: .circular)
        if #available(macOS 26.0, *), glassEnabled, !reduceTransparency {
            GlassEffectContainer(spacing: 8) {
                Color.clear.glassEffect(.regular, in: .capsule)
            }
            .overlay(capsule.inset(by: 0.5).strokeBorder(ShadcnTokens.capsuleHighlight, lineWidth: 0.75))
            .shadow(color: ShadcnTokens.shadow, radius: 7, x: 0, y: 3)
        } else {
            capsule
                .fill(ShadcnTokens.capsuleSurface)
                .overlay(capsule.inset(by: 0.5).strokeBorder(ShadcnTokens.capsuleHighlight, lineWidth: 0.75))
                .overlay(capsule.strokeBorder(ShadcnTokens.border, lineWidth: 1))
                .shadow(color: ShadcnTokens.shadow, radius: 7, x: 0, y: 3)
        }
    }

    private func tab(_ item: Item) -> some View {
        let selected = item.id == selection
        return Button {
            selection = item.id
        } label: {
            VStack(spacing: 2) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: item.symbol)
                        .font(.system(size: 13.5, weight: selected ? .semibold : .medium))
                        .frame(width: 22, height: 15)
                    if let badge = badge(for: item) {
                        Text("\(badge.count)")
                            .font(.system(size: 8.5, weight: .bold).monospacedDigit())
                            .foregroundStyle(badge.highlight ? Color.white : ShadcnTokens.foreground)
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 1)
                            .background(
                                Capsule().fill(badge.highlight ? ShadcnTokens.accent : ShadcnTokens.secondary)
                            )
                            .overlay(
                                Capsule().strokeBorder(badge.highlight ? .clear : ShadcnTokens.borderStrong, lineWidth: 0.5)
                            )
                            .offset(x: 10, y: -5)
                    }
                }
                Text(item.title)
                    .font(.system(size: 9.5, weight: selected ? .semibold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .foregroundStyle(selected ? ShadcnTokens.accentInk : ShadcnTokens.mutedForeground)
            .frame(maxWidth: .infinity)
            .frame(height: Theme.tabBarHeight - 8)
            .background {
                if selected {
                    selectedTabBackground
                }
            }
            .contentShape(Capsule(style: .circular))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.title)
        .accessibilityValue(selected ? L10n.t("已选中", "Selected") : "")
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
    }

    @ViewBuilder private var selectedTabBackground: some View {
        let capsule = Capsule(style: .circular)
        if #available(macOS 26.0, *), glassEnabled, !reduceTransparency {
            capsule
                .fill(.clear)
                .glassEffect(.regular.interactive().tint(ShadcnTokens.accent.opacity(0.16)), in: .capsule)
        } else {
            capsule
                .fill(ShadcnTokens.accentFill)
                .overlay(capsule.strokeBorder(ShadcnTokens.accentBorder, lineWidth: 0.75))
        }
    }

    private func badge(for item: Item) -> (count: Int, highlight: Bool)? {
        switch item.id {
        case 1: return deviceCount.map { ($0, false) }
        case 3: return (unread ?? 0) > 0 ? (unread!, true) : nil
        default: return nil
        }
    }
}
