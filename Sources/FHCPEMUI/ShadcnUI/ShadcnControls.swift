import SwiftUI
import FHCPECore

// MARK: - ShadcnInput

/// Crisp 7pt-rounded shadcn text input with hover border and 2pt focus ring.
public struct ShadcnInput: View {
    @Binding public var text: String
    public let placeholder: String
    public var secure: Bool = false
    public var leadingSymbol: String? = nil
    public var monospaced: Bool = false
    public var height: CGFloat = 30
    public var onSubmit: (() -> Void)? = nil

    @FocusState private var focused: Bool
    @State private var hovering = false
    @Environment(\.isEnabled) private var enabled

    public init(_ placeholder: String, text: Binding<String>, secure: Bool = false,
                leadingSymbol: String? = nil, monospaced: Bool = false,
                height: CGFloat = 30, onSubmit: (() -> Void)? = nil) {
        self.placeholder = placeholder
        self._text = text
        self.secure = secure
        self.leadingSymbol = leadingSymbol
        self.monospaced = monospaced
        self.height = height
        self.onSubmit = onSubmit
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: ShadcnTokens.Radius.control, style: .continuous)
        HStack(spacing: 6) {
            if let leadingSymbol {
                Image(systemName: leadingSymbol)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(ShadcnTokens.mutedForeground)
            }
            Group {
                if secure {
                    SecureField(placeholder, text: $text)
                } else {
                    TextField(placeholder, text: $text)
                }
            }
            .textFieldStyle(.plain)
            .font(monospaced ? .system(size: 11.5).monospacedDigit() : .system(size: 11.5))
            .foregroundStyle(enabled ? ShadcnTokens.foreground : ShadcnTokens.subtleForeground)
            .focused($focused)
            .onSubmit { onSubmit?() }
        }
        .padding(.horizontal, 9)
        .frame(height: height)
        .background(enabled ? ShadcnTokens.inputBackground : ShadcnTokens.muted, in: shape)
        .overlay(
            shape.strokeBorder(
                focused ? ShadcnTokens.accent : (hovering ? ShadcnTokens.borderStrong : ShadcnTokens.border),
                lineWidth: focused ? 1.25 : 1
            )
        )
        .overlay(
            shape.inset(by: -1.5).stroke(focused ? ShadcnTokens.ring : .clear, lineWidth: 2)
        )
        .onHover { hovering = $0 }
    }
}

// MARK: - ShadcnSwitchStyle

/// Custom-drawn deterministic switch toggle that never washes out to flat gray in
/// non-key popovers or offscreen snapshots while preserving native Toggle accessibility.
public struct ShadcnSwitchStyle: ToggleStyle {
    public var accentTrack: Bool

    public init(accentTrack: Bool = true) {
        self.accentTrack = accentTrack
    }

    public func makeBody(configuration: Configuration) -> some View {
        ShadcnSwitchBody(configuration: configuration, accentTrack: accentTrack)
    }

    private struct ShadcnSwitchBody: View {
        let configuration: Configuration
        let accentTrack: Bool
        @Environment(\.isEnabled) private var enabled
        @State private var hovering = false

        private var on: Bool { configuration.isOn }

        var body: some View {
            Button {
                guard enabled else { return }
                withAnimation(.easeOut(duration: 0.14)) {
                    configuration.isOn.toggle()
                }
            } label: {
                ZStack(alignment: on ? .trailing : .leading) {
                    Capsule()
                        .fill(trackColor)
                        .frame(width: 32, height: 18)
                        .overlay(
                            Capsule().strokeBorder(on ? .clear : ShadcnTokens.borderStrong, lineWidth: 0.75)
                        )
                    Circle()
                        .fill(thumbColor)
                        .frame(width: 14, height: 14)
                        .shadow(color: Color.black.opacity(0.18), radius: 1.5, x: 0, y: 0.5)
                        .padding(2)
                }
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .opacity(enabled ? 1.0 : 0.45)
            .onHover { hovering = $0 }
            .accessibilityValue(on ? L10n.t("已开启", "On") : L10n.t("已关闭", "Off"))
            .accessibilityAddTraits(.isButton)
        }

        private var trackColor: Color {
            if on {
                return accentTrack ? ShadcnTokens.accent : ShadcnTokens.primary
            }
            return hovering && enabled ? ShadcnTokens.secondaryHover : ShadcnTokens.secondary
        }

        private var thumbColor: Color {
            if on && !accentTrack {
                return ShadcnTokens.primaryForeground
            }
            return .white
        }
    }
}

// MARK: - ShadcnCheckboxStyle

/// Crisp 4pt-rounded checkbox that stays high-contrast across non-key/offscreen renders.
public struct ShadcnCheckboxStyle: ToggleStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        ShadcnCheckboxBody(configuration: configuration)
    }

    private struct ShadcnCheckboxBody: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            let box = RoundedRectangle(cornerRadius: 4, style: .continuous)
            Button {
                guard enabled else { return }
                configuration.isOn.toggle()
            } label: {
                HStack(spacing: 6) {
                    ZStack {
                        box
                            .fill(configuration.isOn ? ShadcnTokens.primary : ShadcnTokens.inputBackground)
                            .frame(width: 14, height: 14)
                        box
                            .strokeBorder(configuration.isOn ? ShadcnTokens.primary : ShadcnTokens.borderStrong, lineWidth: 1)
                            .frame(width: 14, height: 14)
                        if configuration.isOn {
                            Image(systemName: "checkmark")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(ShadcnTokens.primaryForeground)
                        }
                    }
                    configuration.label
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(enabled ? 1.0 : 0.45)
        }
    }
}

// MARK: - ShadcnTabs

/// Crisp shadcn segmented tabs (`muted` track with elevated `card` active pill).
public struct ShadcnTabs<ID: Hashable>: View {
    public struct Item: Identifiable {
        public let id: ID
        public let title: String
        public init(id: ID, title: String) {
            self.id = id
            self.title = title
        }
    }

    public let items: [Item]
    @Binding public var selection: ID
    public var height: CGFloat
    public var pill: Bool

    @Environment(\.isEnabled) private var enabled

    public init(items: [Item], selection: Binding<ID>, height: CGFloat = 28, pill: Bool = false) {
        self.items = items
        self._selection = selection
        self.height = height
        self.pill = pill
    }

    public var body: some View {
        let track = RoundedRectangle(cornerRadius: pill ? height / 2 : 8, style: pill ? .circular : .continuous)
        let activeShape = RoundedRectangle(cornerRadius: pill ? max(4, (height - 6) / 2) : ShadcnTokens.Radius.chip, style: pill ? .circular : .continuous)
        HStack(spacing: 2) {
            ForEach(items) { item in
                let selected = item.id == selection
                Button {
                    guard enabled else { return }
                    withAnimation(.easeOut(duration: 0.14)) {
                        selection = item.id
                    }
                } label: {
                    Text(item.title)
                        .font(.system(size: 11, weight: selected ? .semibold : .medium))
                        .foregroundStyle(selected ? ShadcnTokens.foreground : ShadcnTokens.mutedForeground)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity)
                        .frame(height: height - 6)
                        .background {
                            if selected {
                                activeShape
                                    .fill(ShadcnTokens.card)
                                    .overlay(activeShape.strokeBorder(ShadcnTokens.border, lineWidth: 0.75))
                                    .shadow(color: ShadcnTokens.shadow, radius: 2, x: 0, y: 1)
                            }
                        }
                        .contentShape(activeShape)
                }
                .buttonStyle(.plain)
                .disabled(!enabled)
                .accessibilityLabel(item.title)
                .accessibilityValue(selected ? L10n.t("已选中", "Selected") : "")
                .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
            }
        }
        .padding(3)
        .frame(height: height)
        .background(ShadcnTokens.muted, in: track)
        .overlay(track.strokeBorder(ShadcnTokens.border, lineWidth: 0.75))
        .opacity(enabled ? 1 : 0.55)
    }
}

// MARK: - ShadcnSelect

/// Crisp shadcn dropdown trigger + popover menu with hover highlight and checkmark.
public struct ShadcnSelect<ID: Hashable>: View {
    public struct Option: Identifiable {
        public let id: ID
        public let title: String
        public let detail: String?

        public init(id: ID, title: String, detail: String? = nil) {
            self.id = id
            self.title = title
            self.detail = detail
        }
    }

    public let options: [Option]
    @Binding public var selection: ID
    public var placeholder: String
    public var fullWidth: Bool
    public var minWidth: CGFloat?
    public var popoverWidth: CGFloat
    public var height: CGFloat
    public var arrowEdge: Edge
    public var highlightActive: Bool
    public var pill: Bool
    public var onSelect: ((ID) -> Void)?

    @State private var open = false
    @State private var hovering = false
    @Environment(\.isEnabled) private var enabled

    public init(options: [Option], selection: Binding<ID>,
                placeholder: String = "—",
                fullWidth: Bool = false,
                minWidth: CGFloat? = nil,
                popoverWidth: CGFloat = 156,
                height: CGFloat = 28,
                arrowEdge: Edge = .bottom,
                highlightActive: Bool = false,
                pill: Bool = false,
                onSelect: ((ID) -> Void)? = nil) {
        self.options = options
        self._selection = selection
        self.placeholder = placeholder
        self.fullWidth = fullWidth
        self.minWidth = minWidth
        self.popoverWidth = popoverWidth
        self.height = height
        self.arrowEdge = arrowEdge
        self.highlightActive = highlightActive
        self.pill = pill
        self.onSelect = onSelect
    }

    private var currentTitle: String {
        options.first { $0.id == selection }?.title ?? placeholder
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: pill ? height / 2 : ShadcnTokens.Radius.control, style: pill ? .circular : .continuous)
        Button {
            guard enabled, !options.isEmpty else { return }
            open.toggle()
        } label: {
            HStack(spacing: 6) {
                Text(currentTitle)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(
                        !enabled
                            ? ShadcnTokens.subtleForeground
                            : (highlightActive ? ShadcnTokens.accentInk : ShadcnTokens.foreground)
                    )
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                if fullWidth || minWidth != nil {
                    Spacer(minLength: 2)
                }
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(ShadcnTokens.mutedForeground)
            }
            .padding(.horizontal, 9)
            .frame(minWidth: minWidth, maxWidth: fullWidth ? .infinity : nil)
            .frame(height: height)
            .background(enabled ? ShadcnTokens.inputBackground : ShadcnTokens.muted, in: shape)
            .overlay(
                shape.strokeBorder(
                    open ? ShadcnTokens.accent
                        : (hovering && enabled ? ShadcnTokens.borderStrong : ShadcnTokens.border),
                    lineWidth: open ? 1.25 : 1
                )
            )
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .onHover { hovering = $0 }
        .onChange(of: enabled) { _, isEnabled in
            if !isEnabled { open = false }
        }
        .popover(isPresented: $open, arrowEdge: arrowEdge) {
            VStack(spacing: 2) {
                ForEach(options) { option in
                    ShadcnSelectRow(
                        title: option.title,
                        detail: option.detail,
                        selected: option.id == selection,
                        width: popoverWidth
                    ) {
                        open = false
                        if let onSelect {
                            onSelect(option.id)
                        } else {
                            selection = option.id
                        }
                    }
                }
            }
            .padding(5)
            .background(ShadcnTokens.card)
        }
    }
}

private struct ShadcnSelectRow: View {
    let title: String
    let detail: String?
    let selected: Bool
    let width: CGFloat
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 11.5, weight: selected ? .semibold : .regular))
                    .foregroundStyle(ShadcnTokens.foreground)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if let detail {
                    Text(detail)
                        .font(.system(size: 10, weight: .medium).monospacedDigit())
                        .foregroundStyle(ShadcnTokens.mutedForeground)
                }
                Image(systemName: "checkmark")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(ShadcnTokens.accentInk)
                    .opacity(selected ? 1 : 0)
                    .frame(width: 12)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 8)
            .frame(minWidth: width, idealWidth: width)
            .frame(height: 26)
            .background(hovering ? ShadcnTokens.muted : .clear, in: shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(detail.map { "\(title), \($0)" } ?? title)
        .accessibilityValue(selected ? L10n.t("已选择", "Selected") : "")
    }
}

// MARK: - LanguageSwitcher

/// Reusable bilingual language selector (`System / 中文 / EN`) backed by `Preferences`.
public struct LanguageSwitcher: View {
    public var compact: Bool
    @State private var selected: AppLanguage = L10n.current

    public init(compact: Bool = false) {
        self.compact = compact
    }

    public var body: some View {
        let items: [ShadcnTabs<AppLanguage>.Item] = [
            .init(id: .system, title: compact ? L10n.t("自动", "Auto") : L10n.t("跟随系统", "System")),
            .init(id: .zhHans, title: compact ? "中文" : "简体中文"),
            .init(id: .en, title: compact ? "EN" : "English")
        ]
        ShadcnTabs(items: items, selection: Binding(
            get: { selected },
            set: { next in
                selected = next
                let prefs = Preferences()
                prefs.language = next
            }
        ), height: compact ? 24 : 28, pill: true)
        .onReceive(NotificationCenter.default.publisher(for: .appLanguageDidChange).receive(on: RunLoop.main)) { _ in
            selected = L10n.current
        }
        .onAppear {
            selected = L10n.overrideLanguage ?? L10n.current
        }
        .accessibilityLabel(L10n.t("显示语言", "Display Language"))
    }
}
