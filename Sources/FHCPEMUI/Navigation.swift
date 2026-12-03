import SwiftUI
import FHCPECore

private struct GlassEnabledKey: EnvironmentKey {
    static let defaultValue = true
}

private struct AppLanguageKey: EnvironmentKey {
    static let defaultValue: AppLanguage = .system
}

public extension EnvironmentValues {
    var fhcpemGlassEnabled: Bool {
        get { self[GlassEnabledKey.self] }
        set { self[GlassEnabledKey.self] = newValue }
    }

    var fhcpemLanguage: AppLanguage {
        get { self[AppLanguageKey.self] }
        set { self[AppLanguageKey.self] = newValue }
    }
}

/// Capsule segmented control used by secondary pages such as `CellularDetailPage`.
/// Uses native macOS 26 Liquid Glass when enabled and falls back to a Zinc capsule bar.
public struct WideTabBar: View {
    public struct Item: Identifiable, Hashable {
        public let id: Int
        public let title: String
        public init(id: Int, title: String) { self.id = id; self.title = title }
    }

    public let items: [Item]
    @Binding public var selection: Int
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.fhcpemGlassEnabled) private var glassEnabled

    public init(items: [Item], selection: Binding<Int>) {
        self.items = items; self._selection = selection
    }

    public var body: some View {
        if #available(macOS 26.0, *), glassEnabled, !reduceTransparency {
            HStack(spacing: 3) {
                ForEach(items) { item in
                    let selected = item.id == selection
                    Button {
                        withAnimation(.easeOut(duration: 0.14)) {
                            selection = item.id
                        }
                    } label: {
                        Text(item.title)
                            .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                            .foregroundStyle(selected ? ShadcnTokens.accentInk : ShadcnTokens.mutedForeground)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .frame(maxWidth: .infinity)
                            .frame(height: 24)
                            .background {
                                if selected {
                                    Capsule(style: .circular)
                                        .fill(.clear)
                                        .glassEffect(.regular.interactive().tint(ShadcnTokens.accent.opacity(0.16)), in: .capsule)
                                }
                            }
                            .contentShape(Capsule(style: .circular))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(item.title)
                    .accessibilityValue(selected ? L10n.t("已选中", "Selected") : "")
                    .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
                }
            }
            .padding(3)
            .frame(height: 30)
            .background {
                GlassEffectContainer(spacing: 8) {
                    Color.clear.glassEffect(.regular, in: .capsule)
                }
                .overlay(Capsule(style: .circular).inset(by: 0.5).strokeBorder(ShadcnTokens.capsuleHighlight, lineWidth: 0.75))
            }
        } else {
            ShadcnTabs(
                items: items.map { ShadcnTabs.Item(id: $0.id, title: $0.title) },
                selection: $selection,
                height: 30,
                pill: true
            )
        }
    }
}
