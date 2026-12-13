import SwiftUI
import FHCPECore

// MARK: - LiquidInput

public struct LiquidInput: View {
    @Binding public var text: String
    public let placeholder: String
    public var secure: Bool = false
    public var leadingSymbol: String? = nil
    public var monospaced: Bool = false
    public var height: CGFloat = 31
    public var pill: Bool = false
    public var clearable: Bool = false
    public var onSubmit: (() -> Void)? = nil

    @FocusState private var focused: Bool
    @State private var hovering = false
    @Environment(\.isEnabled) private var enabled

    public init(
        _ placeholder: String,
        text: Binding<String>,
        secure: Bool = false,
        leadingSymbol: String? = nil,
        monospaced: Bool = false,
        height: CGFloat = 31,
        pill: Bool = false,
        clearable: Bool = false,
        onSubmit: (() -> Void)? = nil
    ) {
        self.placeholder = placeholder
        self._text = text
        self.secure = secure
        self.leadingSymbol = leadingSymbol
        self.monospaced = monospaced
        self.height = height
        self.pill = pill
        self.clearable = clearable
        self.onSubmit = onSubmit
    }

    public var body: some View {
        let shape = RoundedRectangle(
            cornerRadius: pill ? height / 2 : LiquidTokens.Radius.control,
            style: pill ? .circular : .continuous
        )
        HStack(spacing: 6) {
            if let leadingSymbol {
                Image(systemName: leadingSymbol)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(focused ? LiquidTokens.signalInk : LiquidTokens.inkSecondary)
            }
            Group {
                if secure {
                    SecureField(placeholder, text: $text)
                } else {
                    TextField(placeholder, text: $text)
                }
            }
            .textFieldStyle(.plain)
            .font(monospaced ? .system(size: 11.5, design: .monospaced) : .system(size: 12))
            .foregroundStyle(enabled ? LiquidTokens.ink : LiquidTokens.inkTertiary)
            .focused($focused)
            .onSubmit { onSubmit?() }
            if clearable, enabled, !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11.5))
                        .foregroundStyle(LiquidTokens.inkTertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.t("清除", "Clear"))
            }
        }
        .padding(.horizontal, pill ? 12 : 10)
        .frame(height: height)
        .background(enabled ? LiquidTokens.inputBackground : LiquidTokens.well, in: shape)
        .overlay(
            shape.strokeBorder(
                focused ? LiquidTokens.signal
                    : (hovering ? LiquidTokens.borderStrong : LiquidTokens.border),
                lineWidth: focused ? 1.25 : 0.85
            )
        )
        .overlay(
            shape.inset(by: -1.5).stroke(focused ? LiquidTokens.focusRing : .clear, lineWidth: 2)
        )
        .onHover { hovering = $0 }
    }
}

// MARK: - LiquidSwitchStyle

public struct LiquidSwitchStyle: ToggleStyle {
    public var accentTrack: Bool

    public init(accentTrack: Bool = true) {
        self.accentTrack = accentTrack
    }

    public func makeBody(configuration: Configuration) -> some View {
        LiquidSwitchBody(configuration: configuration, accentTrack: accentTrack)
    }

    private struct LiquidSwitchBody: View {
        let configuration: Configuration
        let accentTrack: Bool
        @Environment(\.isEnabled) private var enabled
        @State private var hovering = false

        private var on: Bool { configuration.isOn }

        var body: some View {
            Button {
                guard enabled else { return }
                withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                    configuration.isOn.toggle()
                }
            } label: {
                ZStack(alignment: on ? .trailing : .leading) {
                    Capsule()
                        .fill(trackColor)
                        .frame(width: 34, height: 19)
                        .overlay(
                            Capsule().strokeBorder(
                                on ? LiquidTokens.specularTop.opacity(0.30) : LiquidTokens.borderStrong,
                                lineWidth: 0.75
                            )
                        )
                    Circle()
                        .fill(on ? LiquidTokens.signalForeground : Color.white)
                        .frame(width: 15, height: 15)
                        .shadow(color: Color.black.opacity(0.20), radius: 1.5, x: 0, y: 0.5)
                        .padding(2)
                }
                .animation(.spring(response: 0.22, dampingFraction: 0.84), value: on)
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
                return accentTrack ? LiquidTokens.signal : LiquidTokens.wavelength
            }
            return hovering && enabled ? LiquidTokens.controlHover : LiquidTokens.controlFill
        }
    }
}

// MARK: - LiquidCheckboxStyle

public struct LiquidCheckboxStyle: ToggleStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        LiquidCheckboxBody(configuration: configuration)
    }

    private struct LiquidCheckboxBody: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            let box = RoundedRectangle(cornerRadius: 4.5, style: .continuous)
            Button {
                guard enabled else { return }
                configuration.isOn.toggle()
            } label: {
                HStack(spacing: 6) {
                    ZStack {
                        box
                            .fill(configuration.isOn ? LiquidTokens.signal : LiquidTokens.inputBackground)
                            .frame(width: 15, height: 15)
                        box
                            .strokeBorder(configuration.isOn ? LiquidTokens.signal : LiquidTokens.borderStrong, lineWidth: 1)
                            .frame(width: 15, height: 15)
                        if configuration.isOn {
                            Image(systemName: "checkmark")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(LiquidTokens.signalForeground)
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

// MARK: - LiquidSegmentedControl

public struct LiquidSegmentedControl<ID: Hashable>: View {
    public struct Item: Identifiable {
        public let id: ID
        public let title: String
        public let symbol: String?
        public init(id: ID, title: String, symbol: String? = nil) {
            self.id = id
            self.title = title
            self.symbol = symbol
        }
    }

    public let items: [Item]
    @Binding public var selection: ID
    public var height: CGFloat
    public var animated: Bool

    @Environment(\.isEnabled) private var enabled
    @Environment(\.fhcpemGlassEnabled) private var glassEnabled
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    public init(items: [Item], selection: Binding<ID>, height: CGFloat = 28, animated: Bool = true) {
        self.items = items
        self._selection = selection
        self.height = height
        self.animated = animated
    }

    public var body: some View {
        let track = Capsule(style: .circular)
        HStack(spacing: 2) {
            ForEach(items) { item in
                let selected = item.id == selection
                Button {
                    guard enabled, item.id != selection else { return }
                    if animated {
                        withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                            selection = item.id
                        }
                    } else {
                        selection = item.id
                    }
                } label: {
                    HStack(spacing: 4) {
                        if let symbol = item.symbol {
                            Image(systemName: symbol)
                                .font(.system(size: 10, weight: .semibold))
                        }
                        Text(item.title)
                            .font(.system(size: 11, weight: selected ? .semibold : .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .foregroundStyle(selected ? LiquidTokens.signalInk : LiquidTokens.inkSecondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: height - 6)
                    .background {
                        if selected {
                            selectedIndicator
                        }
                    }
                    .contentShape(Capsule())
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
        .background { trackBackground(track) }
        .opacity(enabled ? 1 : 0.55)
    }

    @ViewBuilder private var selectedIndicator: some View {
        Capsule(style: .circular)
            .fill(LiquidTokens.cardProminent)
            .overlay(Capsule().strokeBorder(LiquidTokens.signalBorder, lineWidth: 0.75))
            .shadow(color: LiquidTokens.shadow, radius: 2, x: 0, y: 1)
    }

    @ViewBuilder private func trackBackground(_ track: Capsule) -> some View {
        track
            .fill(LiquidTokens.well)
            .overlay(track.strokeBorder(LiquidTokens.border, lineWidth: 0.75))
    }
}

// MARK: - LiquidSelect

public struct LiquidSelect<ID: Hashable>: View {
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

    public init(
        options: [Option],
        selection: Binding<ID>,
        placeholder: String = "—",
        fullWidth: Bool = false,
        minWidth: CGFloat? = nil,
        popoverWidth: CGFloat = 160,
        height: CGFloat = 28,
        arrowEdge: Edge = .bottom,
        highlightActive: Bool = false,
        pill: Bool = true,
        onSelect: ((ID) -> Void)? = nil
    ) {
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
        let shape = RoundedRectangle(
            cornerRadius: pill ? height / 2 : LiquidTokens.Radius.control,
            style: pill ? .circular : .continuous
        )
        Button {
            guard enabled, !options.isEmpty else { return }
            open.toggle()
        } label: {
            HStack(spacing: 6) {
                Text(currentTitle)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(
                        !enabled
                            ? LiquidTokens.inkTertiary
                            : (highlightActive ? LiquidTokens.signalInk : LiquidTokens.ink)
                    )
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                if fullWidth || minWidth != nil {
                    Spacer(minLength: 2)
                }
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(LiquidTokens.inkSecondary)
            }
            .padding(.horizontal, 10)
            .frame(minWidth: minWidth, maxWidth: fullWidth ? .infinity : nil)
            .frame(height: height)
            .background(enabled ? LiquidTokens.inputBackground : LiquidTokens.well, in: shape)
            .overlay(
                shape.strokeBorder(
                    open ? LiquidTokens.signal
                        : (hovering && enabled ? LiquidTokens.borderStrong : LiquidTokens.border),
                    lineWidth: open ? 1.25 : 0.85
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
                    LiquidSelectRow(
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
            .background(LiquidTokens.cardProminent)
        }
    }
}

private struct LiquidSelectRow: View {
    let title: String
    let detail: String?
    let selected: Bool
    let width: CGFloat
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 11.5, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? LiquidTokens.signalInk : LiquidTokens.ink)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if let detail {
                    Text(detail)
                        .font(.system(size: 10, weight: .medium).monospacedDigit())
                        .foregroundStyle(LiquidTokens.inkSecondary)
                }
                Image(systemName: "checkmark")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(LiquidTokens.signalInk)
                    .opacity(selected ? 1 : 0)
                    .frame(width: 12)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 9)
            .frame(minWidth: width, idealWidth: width)
            .frame(height: 27)
            .background(hovering ? LiquidTokens.well : .clear, in: shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(detail.map { "\(title), \($0)" } ?? title)
        .accessibilityValue(selected ? L10n.t("已选择", "Selected") : "")
    }
}

// MARK: - LanguageSwitcher

public struct LanguageSwitcher: View {
    public var compact: Bool
    @State private var selected: AppLanguage = L10n.overrideLanguage ?? L10n.current

    public init(compact: Bool = false) {
        self.compact = compact
    }

    public var body: some View {
        let items: [LiquidSegmentedControl<AppLanguage>.Item] = [
            .init(id: .system, title: compact ? L10n.t("自动", "Auto") : L10n.t("跟随系统", "System")),
            .init(id: .zhHans, title: compact ? "中文" : "简体中文"),
            .init(id: .en, title: compact ? "EN" : "English")
        ]
        LiquidSegmentedControl(
            items: items,
            selection: Binding(
                get: { selected },
                set: { next in
                    selected = next
                    let prefs = Preferences()
                    prefs.language = next
                }
            ),
            height: compact ? 26 : 30,
            animated: false
        )
        .onReceive(NotificationCenter.default.publisher(for: .appLanguageDidChange).receive(on: RunLoop.main)) { _ in
            selected = L10n.overrideLanguage ?? L10n.current
        }
        .onAppear {
            selected = L10n.overrideLanguage ?? L10n.current
        }
        .accessibilityLabel(L10n.t("显示语言", "Display Language"))
    }
}
