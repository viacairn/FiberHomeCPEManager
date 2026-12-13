import SwiftUI
import AppKit
import FHCPECore

/// Formal Desktop macOS 27 Liquid Glass application shell.
/// Features a collapsible flat split sidebar with top-left navigation and a unified
/// lower device status card, plus high-density multi-column workspaces.
public struct DesktopShellView: View {
    @Bindable public var model: ShellModel
    @State private var activeLanguage: AppLanguage = L10n.overrideLanguage ?? L10n.current
    @State private var activeTheme: AppThemePreset = LiquidTokens.currentTheme
    @State private var languageTick = 0

    public init(model: ShellModel, sidebarVisible: Bool? = nil) {
        self.model = model
        if let sidebarVisible {
            model.sidebarVisible = sidebarVisible
        }
    }

    public func makeWindow(size: NSSize = NSSize(width: Theme.desktopDefaultWidth, height: Theme.desktopDefaultHeight)) -> NSWindow {
        let controller = NSHostingController(rootView: self)
        controller.sizingOptions = [.minSize]
        controller.safeAreaRegions = []
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "FiberHome CPE Manager"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.collectionBehavior.insert(.fullScreenPrimary)
        window.isReleasedWhenClosed = false
        window.contentViewController = controller
        let minSize = NSSize(width: Theme.desktopMinWidth, height: Theme.desktopMinHeight)
        window.contentMinSize = minSize
        window.minSize = minSize
        window.setContentSize(size)
        return window
    }

    public var body: some View {
        let _ = languageTick
        Group {
            if #available(macOS 26.0, *) {
                rootLayout
                    .containerBackground(.clear, for: .window)
            } else {
                rootLayout
            }
        }
        .frame(minWidth: Theme.desktopMinWidth, maxWidth: .infinity, minHeight: Theme.desktopMinHeight, maxHeight: .infinity)
        .ignoresSafeArea(.container, edges: .top)
        .background(LiquidCanvasBackdrop(material: .underWindowBackground))
        .overlay(alignment: .topTrailing) {
            AppNoticeStack(center: model.notices)
                .frame(maxWidth: 360)
                .padding(.top, 52)
                .padding(.trailing, 12)
        }
        .environment(\.appNotices, model.notices)
        .environment(\.fhcpemLanguage, activeLanguage)
        .environment(\.fhcpemTheme, activeTheme)
        .environment(\.locale, Locale(identifier: L10n.isChinese ? "zh_Hans" : "en_US"))
        .onReceive(NotificationCenter.default.publisher(for: .firmwareRowsSkipped).receive(on: RunLoop.main)) { notification in
            if let message = notification.userInfo?["message"] as? String {
                model.notices.show(message, tone: .info)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .appLanguageDidChange).receive(on: RunLoop.main)) { _ in
            activeLanguage = L10n.overrideLanguage ?? L10n.current
            languageTick &+= 1
        }
        .onReceive(NotificationCenter.default.publisher(for: .appThemePresetDidChange).receive(on: RunLoop.main)) { note in
            activeTheme = (note.object as? AppThemePreset) ?? LiquidTokens.currentTheme
        }
        .onChange(of: model.desktopSection) { _, section in
            clearAutoFocus()
            triggerSectionLoads(for: section)
        }
        .onChange(of: model.route) { oldRoute, newRoute in
            if oldRoute == .connect && newRoute != .connect {
                clearAutoFocus()
                triggerSectionLoads(for: model.desktopSection)
            }
        }
        .onAppear {
            if model.route != .connect {
                clearAutoFocus()
            }
        }
        .sheet(isPresented: $model.desktopSettingsPresented) {
            DesktopSettingsSheet(model: model)
                .environment(\.appNotices, model.notices)
                .environment(\.fhcpemLanguage, activeLanguage)
                .environment(\.fhcpemTheme, activeTheme)
                .environment(\.locale, Locale(identifier: L10n.isChinese ? "zh_Hans" : "en_US"))
        }
    }

    /// Prevents AppKit from auto-focusing search or schedule fields when a workspace mounts.
    private func clearAutoFocus() {
        DispatchQueue.main.async {
            if let window = NSApp.keyWindow, window.firstResponder is NSTextView {
                window.makeFirstResponder(nil)
            }
        }
    }

    private func triggerSectionLoads(for section: DesktopSection) {
        switch section {
        case .cellular: model.onRadioSelected()
        case .devices: model.onDevicesSelected()
        case .router:
            model.onControlsSelected()
        case .sms: model.onSMSSelected()
        case .overview: break
        }
    }

    @ViewBuilder private var rootLayout: some View {
        if model.route == .connect {
            desktopConnectStage
        } else {
            HStack(spacing: 0) {
                if model.sidebarVisible {
                    flatSidebar
                        .transition(.move(edge: .leading).combined(with: .opacity))
                    Rectangle()
                        .fill(LiquidTokens.border)
                        .frame(width: 0.75)
                        .frame(maxHeight: .infinity)
                        .transition(.opacity)
                }

                VStack(spacing: 0) {
                    unifiedTopBar
                    workspaceCanvas
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .animation(.spring(response: 0.28, dampingFraction: 0.88), value: model.sidebarVisible)
        }
    }

    // MARK: - Flat Native Split Sidebar

    private var sidebarToggleButton: some View {
        Button {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                model.sidebarVisible.toggle()
            }
        } label: {
            Image(systemName: "sidebar.left")
                .font(.system(size: 12.5, weight: .semibold))
        }
        .buttonStyle(LiquidButtonStyle(.glass, size: .icon, pill: true))
        .help(model.sidebarVisible
              ? L10n.t("隐藏侧边栏 (⌘⌃S)", "Hide Sidebar (⌘⌃S)")
              : L10n.t("显示侧边栏 (⌘⌃S)", "Show Sidebar (⌘⌃S)"))
        .accessibilityLabel(model.sidebarVisible
                            ? L10n.t("隐藏侧边栏", "Hide Sidebar")
                            : L10n.t("显示侧边栏", "Show Sidebar"))
    }

    private var flatSidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Aligned 50pt top header band: 12pt top inset + 28pt capsule + 10pt gap below
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                sidebarToggleButton
            }
            .padding(.top, 12)
            .padding(.bottom, 10)
            .padding(.horizontal, 12)
            .frame(height: 50)

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 12) {
                    SidebarNavGroup(
                        sections: [.overview, .sms, .cellular, .devices, .router],
                        model: model
                    )
                }
                .padding(.horizontal, 12)
            }
            .scrollIndicators(.hidden)

            Spacer(minLength: 8)

            SidebarSpecsCard(model: model)
                .padding(.horizontal, 12)
                .padding(.bottom, 8)

            SidebarModelCard(model: model)
                .padding(.horizontal, 12)
                .padding(.bottom, 8)

            sidebarFooter
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
        }
        .frame(width: Theme.desktopSidebarWidth)
        .frame(maxHeight: .infinity)
        .background(LiquidTokens.glassChrome)
    }

    private var sidebarFooter: some View {
        let shape = Capsule(style: .continuous)
        return Button {
            model.desktopSettingsPresented = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(LiquidTokens.ink)
                Text(L10n.t("设置", "Settings"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(LiquidTokens.ink)
                Spacer(minLength: 4)
                Text("⌘,")
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(LiquidTokens.inkTertiary)
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity)
            .frame(height: 38)
            .liquidGlass(in: shape, interactive: true, fallbackFill: LiquidTokens.glassCapsule, shadowRadius: 6)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .help(L10n.t("打开设置与关于 (⌘,)", "Open Settings & About (⌘,)"))
    }

    // MARK: - Unified Liquid Glass Top Toolbar

    private var unifiedTopBar: some View {
        HStack(spacing: 10) {
            if !model.sidebarVisible {
                Spacer().frame(width: 70) // Clear native traffic lights when sidebar is hidden
                sidebarToggleButton
            }

            HStack(spacing: 8) {
                Text(model.desktopSection.title)
                    .font(.system(size: 16.5, weight: .bold))
                    .foregroundStyle(LiquidTokens.ink)
                    .lineLimit(1)
                if model.rebooting {
                    LiquidBadge(L10n.t("重启中…", "Rebooting…"), tone: .ochre, compact: true)
                }
            }
            .padding(.leading, model.sidebarVisible ? 8 : 2)

            Spacer(minLength: 8)

            // Floating Liquid Glass action cluster: exact 12pt top & 12pt right inset (concentric with macOS window corner)
            toolbarGlassCluster
        }
        .padding(.top, 12)
        .padding(.bottom, 10)
        .padding(.horizontal, 12)
        .frame(height: 50)
    }

    @ViewBuilder private var toolbarGlassCluster: some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: 6) {
                toolbarActionItems
            }
        } else {
            toolbarActionItems
        }
    }

    private var toolbarActionItems: some View {
        HStack(spacing: 6) {
            if model.desktopSection != .overview {
                ToolbarThroughputPill(model: model)
            }

            Button(action: model.refreshNow) {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(L10n.t("刷新", "Refresh"))
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .buttonStyle(LiquidButtonStyle(.glass, size: .sm, pill: true))
            .fixedSize()
            .disabled(model.busy || model.rebooting)
            .help(L10n.t("立即刷新路由器遥测数据 (⌘R)", "Refresh router telemetry now (⌘R)"))

            Button(action: model.reloginAction) {
                Image(systemName: "person.badge.key")
                    .font(.system(size: 11.5, weight: .semibold))
            }
            .buttonStyle(LiquidButtonStyle(.glass, size: .icon, pill: true))
            .disabled(model.busy)
            .help(L10n.t("切换路由器或重新登录", "Switch router or sign in again"))
            .accessibilityLabel(L10n.t("切换路由器或重新登录", "Switch router or sign in again"))
        }
    }

    // MARK: - Workspace Router

    @ViewBuilder private var workspaceCanvas: some View {
        switch model.desktopSection {
        case .overview:
            DesktopOverviewView(
                model: model,
                onOpenCellular: { model.desktopSection = .cellular },
                onOpenDevices: { model.desktopSection = .devices },
                onOpenSMS: { model.desktopSection = .sms }
            )
        case .cellular:
            DesktopCellularView(model: model)
        case .devices:
            DesktopDevicesView(model: model)
        case .router:
            DesktopRouterNetworkView(model: model)
        case .sms:
            DesktopSMSView(model: model)
        }
    }

    // MARK: - Desktop Connect Stage

    private var desktopConnectStage: some View {
        ZStack {
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    LanguageSwitcher(compact: true)
                        .frame(width: 174)
                        .padding(.top, 12)
                        .padding(.trailing, 12)
                }
                Spacer()
            }

            HStack(spacing: 32) {
                VStack(alignment: .leading, spacing: 14) {
                    AppBrandLogo(size: 66)

                    Text("FiberHome CPE Manager")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(LiquidTokens.ink)

                    VStack(alignment: .leading, spacing: 9) {
                        connectFeatureRow("antenna.radiowaves.left.and.right",
                                          L10n.t("实时 5G NR / LTE 射频指标、载波聚合与锁频锁小区",
                                                 "Live 5G NR / LTE RF telemetry, carrier aggregation & cell/band lock"))
                        connectFeatureRow("laptopcomputer.and.iphone",
                                          L10n.t("局域网终端设备管理与静态 DHCP IP 绑定",
                                                 "LAN client inventory and static DHCP IP reservation"))
                        connectFeatureRow("paintpalette.fill",
                                          L10n.t("多套液态玻璃主题预设与全色板手动自定义",
                                                 "Liquid Glass theme presets with full manual color customization"))
                    }
                    .padding(.top, 2)
                }
                .frame(maxWidth: 336, alignment: .leading)

                ConnectPage(
                    address: $model.draftAddress,
                    username: $model.draftUsername,
                    password: $model.draftPassword,
                    savePassword: $model.savePassword,
                    busy: model.busy,
                    error: model.connectError ?? model.statusMessage,
                    onConnect: model.connect,
                    onDetectGateway: model.detectGateway,
                    embeddedInDesktop: true
                )
                .frame(width: 380)
            }
            .padding(32)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func connectFeatureRow(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(LiquidTokens.signalInk)
                .frame(width: 18, height: 18)
            Text(text)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(LiquidTokens.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct DesktopSidebarRow: View {
    let section: DesktopSection
    let selected: Bool
    let badge: (text: String, highlight: Bool)?
    let action: () -> Void
    @State private var hovering = false

    @Environment(\.fhcpemGlassEnabled) private var glassEnabled
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        Button(action: action) {
            rowBody(shape)
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
    }

    @ViewBuilder private func rowBody(_ shape: RoundedRectangle) -> some View {
        let content = HStack(spacing: 8) {
            Image(systemName: section.symbol)
                .font(.system(size: 12.5, weight: selected ? .semibold : .medium))
                .foregroundStyle(selected ? LiquidTokens.signalInk : LiquidTokens.inkSecondary)
                .frame(width: 18)
            Text(section.title)
                .font(.system(size: 12.5, weight: selected ? .semibold : .medium))
                .foregroundStyle(selected ? LiquidTokens.ink : LiquidTokens.inkSecondary)
                .lineLimit(1)
            Spacer(minLength: 4)
            if let badge {
                Text(badge.text)
                    .font(.system(size: 9.5, weight: .bold).monospacedDigit())
                    .foregroundStyle(badge.highlight ? LiquidTokens.signalForeground : LiquidTokens.inkSecondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        Capsule().fill(badge.highlight ? LiquidTokens.signal : LiquidTokens.well)
                    )
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 32)

        if selected {
            if #available(macOS 26.0, *), glassEnabled, !reduceTransparency {
                content
                    .glassEffect(.regular.tint(LiquidTokens.signal.opacity(0.18)).interactive(), in: shape)
                    .overlay(shape.strokeBorder(LiquidTokens.signalBorder, lineWidth: 0.75).allowsHitTesting(false))
            } else {
                content
                    .background(
                        shape
                            .fill(LiquidTokens.signalFill)
                            .overlay(shape.strokeBorder(LiquidTokens.signalBorder, lineWidth: 0.75))
                    )
            }
        } else {
            content
                .background(shape.fill(hovering ? LiquidTokens.well.opacity(0.65) : .clear))
        }
    }
}

private struct SidebarNavGroup: View {
    let sections: [DesktopSection]
    let model: ShellModel
    @Environment(\.fhcpemLanguage) private var language

    private var unreadSMS: Int {
        model.data.isLive ? model.threads.reduce(0) { $0 + $1.unreadCount } : 0
    }

    private var networkRuleCount: Int? {
        guard model.data.isLive, model.ddnsLoaded || model.portMappingsLoaded else { return nil }
        return model.ddnsEntries.count + model.portMappings.count
    }

    private func badge(for section: DesktopSection) -> (text: String, highlight: Bool)? {
        switch section {
        case .devices:
            guard model.data.isLive else { return nil }
            return ("\(model.devices.count)", false)
        case .router:
            guard let count = networkRuleCount, count > 0 else { return nil }
            return ("\(count)", false)
        case .sms:
            return unreadSMS > 0 ? ("\(unreadSMS)", true) : nil
        default:
            return nil
        }
    }

    var body: some View {
        let _ = language
        VStack(alignment: .leading, spacing: 3) {
            ForEach(sections) { section in
                DesktopSidebarRow(
                    section: section,
                    selected: model.desktopSection == section,
                    badge: badge(for: section)
                ) {
                    model.desktopSection = section
                }
            }
        }
    }
}

/// Lower-sidebar telemetry card grouping firmware/lock, temperature/uptime, and dual-WAN IPs
/// into three clearly divided sections inside one unified container.
private struct SidebarSpecsCard: View {
    let model: ShellModel
    @Environment(\.fhcpemLanguage) private var language

    var body: some View {
        let _ = language
        let data = model.data
        let shape = RoundedRectangle(cornerRadius: LiquidTokens.Radius.insetCard, style: .continuous)
        let lockTitle = model.radioLocks?.mode.title ?? model.lockMode.title
        let cellularWANText = data.wanAddress ?? (data.isLive
            ? (data.hasCellularSignal ? L10n.t("未连接", "Offline") : L10n.t("未插卡", "No SIM"))
            : "—")
        let ethernetWANText = data.ethernetAddress ?? (data.isLive
            ? (data.ethernetConnected ? L10n.t("已连接", "Connected") : L10n.t("未接入", "Unplugged"))
            : "—")

        VStack(spacing: 4.5) {
            // Group 1: Firmware & Lock Mode
            row(L10n.t("固件", "Firmware"),
                data.isLive ? (data.snapshot?.firmware ?? "—") : "—",
                mono: true, muted: !data.isLive)
            LiquidSeparator()
            row(L10n.t("选网", "Lock"),
                data.isLive ? lockTitle : "—",
                mono: false, muted: !data.isLive)

            groupDivider

            // Group 2: Temperature & Uptime
            row(L10n.t("温度", "Temp"),
                data.isLive ? (data.snapshot?.temperature.map { "\($0) °C" } ?? "—") : "—",
                mono: true, muted: !data.isLive || data.snapshot?.temperature == nil)
            LiquidSeparator()
            row(L10n.t("运行时间", "Uptime"),
                data.uptimeText ?? "—",
                mono: false, muted: data.uptimeText == nil)

            groupDivider

            // Group 3: Cellular & Ethernet WAN IPs
            row(L10n.t("蜂窝上行", "Cell WAN"), cellularWANText,
                mono: data.wanAddress != nil, muted: data.wanAddress == nil, selectable: data.wanAddress != nil)
            LiquidSeparator()
            row(L10n.t("以太网上行", "Eth WAN"), ethernetWANText,
                mono: data.ethernetAddress != nil, muted: data.ethernetAddress == nil, selectable: data.ethernetAddress != nil)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LiquidTokens.card, in: shape)
        .overlay(shape.strokeBorder(LiquidTokens.border, lineWidth: 0.75))
    }

    private var groupDivider: some View {
        Rectangle()
            .fill(LiquidTokens.borderStrong)
            .frame(height: 1.75)
            .padding(.vertical, 2)
    }

    @ViewBuilder
    private func row(_ label: String, _ value: String, mono: Bool, muted: Bool, selectable: Bool = false) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(LiquidTokens.inkTertiary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: 4)
            let valueView = Text(value)
                .font(mono ? .system(size: 10, weight: .semibold, design: .monospaced)
                           : .system(size: 10, weight: .semibold).monospacedDigit())
                .foregroundStyle(muted || value == "—" ? LiquidTokens.inkTertiary : LiquidTokens.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if selectable {
                valueView.textSelection(.enabled)
            } else {
                valueView
            }
        }
    }
}

/// Standalone lower-sidebar device identity card matching the width of `SidebarSpecsCard`.
private struct SidebarModelCard: View {
    let model: ShellModel
    @Environment(\.fhcpemLanguage) private var language

    var body: some View {
        let _ = language
        let data = model.data
        let shape = RoundedRectangle(cornerRadius: LiquidTokens.Radius.insetCard, style: .continuous)
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(data.isLive ? data.model : "FiberHome CPE")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(LiquidTokens.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 4)
                HStack(spacing: 4.5) {
                    StatusDot(data.isLive ? .positive : (data.connected ? .warning : .negative), size: 5.5)
                    Text(data.statusText)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(data.isLive ? LiquidTokens.inkSecondary : LiquidTokens.inkTertiary)
                        .lineLimit(1)
                }
                .fixedSize()
            }

            HStack(spacing: 6) {
                Text(model.lanAddress.isEmpty ? model.draftAddress : model.lanAddress)
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(LiquidTokens.inkSecondary)
                    .lineLimit(1)
                    .textSelection(.enabled)
                Spacer(minLength: 4)
                if data.isLive, data.hasCellularSignal {
                    Text(data.bandText == "—" ? data.network : "\(data.network) · \(data.bandText)")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(LiquidTokens.signalInk)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8.5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LiquidTokens.card, in: shape)
        .overlay(shape.strokeBorder(LiquidTokens.border, lineWidth: 0.75))
    }
}

private struct ToolbarThroughputPill: View {
    let model: ShellModel
    @Environment(\.fhcpemLanguage) private var language

    var body: some View {
        let _ = language
        if model.data.isLive,
           let dl = MetricFormatter.bitRate(model.data.snapshot?.downloadBps),
           let ul = MetricFormatter.bitRate(model.data.snapshot?.uploadBps) {
            HStack(spacing: 8) {
                HStack(spacing: 3) {
                    Image(systemName: "arrow.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(LiquidTokens.trafficDownload)
                    Text("\(dl.value) \(dl.unit)")
                        .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                        .foregroundStyle(LiquidTokens.ink)
                        .lineLimit(1)
                        .fixedSize()
                }
                Rectangle().fill(LiquidTokens.border).frame(width: 0.75, height: 11)
                HStack(spacing: 3) {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(LiquidTokens.trafficUpload)
                    Text("\(ul.value) \(ul.unit)")
                        .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                        .foregroundStyle(LiquidTokens.ink)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .fixedSize()
            .padding(.horizontal, 10)
            .frame(height: 28)
            .liquidGlass(in: Capsule(style: .circular), fallbackFill: LiquidTokens.glassCapsule, shadowRadius: 5)
        }
    }
}
