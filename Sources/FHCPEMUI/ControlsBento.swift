import SwiftUI
import FHCPECore

/// Controls Bento page: mobile network, uplink modes, network services, Wi-Fi broadcast,
/// scheduled reboot with HH:mm validation, and hardware tiles.
public struct ControlsPage: View {
    public let settings: DeviceSettings?
    public let busy: Bool
    public let isLive: Bool
    public let onToggleSSID: (WiFiNetwork, Bool) -> Void
    public let onRenameSSID: (WiFiNetwork, String) -> Void
    public let onRebootDevice: () -> Void
    public let rebooting: Bool
    public let onSaveReboot: (Bool, String, String) -> Void
    public let onSaveLED: (Bool) -> Void
    public let onSaveFan: (FanMode) -> Void
    public let switchingTo: UplinkTarget?
    public let onSwitchUplink: (UplinkTarget) -> Void
    public let mobile: MobileNetworkState?
    public let onSetAirplaneMode: (Bool) -> Void
    public let onSetCellularData: (Bool) -> Void
    public let onSaveAntenna: (Bool, AntennaType) -> Void
    public let ddnsCount: Int?
    public let portMappingCount: Int?
    public let onOpenDDNS: () -> Void
    public let onOpenPortMapping: () -> Void

    public init(settings: DeviceSettings?, busy: Bool, isLive: Bool = true,
                onToggleSSID: @escaping (WiFiNetwork, Bool) -> Void,
                onRenameSSID: @escaping (WiFiNetwork, String) -> Void,
                onSaveReboot: @escaping (Bool, String, String) -> Void,
                onSaveLED: @escaping (Bool) -> Void,
                onSaveFan: @escaping (FanMode) -> Void = { _ in },
                switchingTo: UplinkTarget? = nil,
                onSwitchUplink: @escaping (UplinkTarget) -> Void = { _ in },
                mobile: MobileNetworkState? = nil,
                onSetAirplaneMode: @escaping (Bool) -> Void = { _ in },
                onSetCellularData: @escaping (Bool) -> Void = { _ in },
                onSaveAntenna: @escaping (Bool, AntennaType) -> Void = { _, _ in },
                ddnsCount: Int? = nil, portMappingCount: Int? = nil,
                onOpenDDNS: @escaping () -> Void = {},
                onOpenPortMapping: @escaping () -> Void = {},
                onRebootDevice: @escaping () -> Void = {}, rebooting: Bool = false) {
        self.settings = settings; self.busy = busy; self.isLive = isLive
        self.onRebootDevice = onRebootDevice; self.rebooting = rebooting
        self.onToggleSSID = onToggleSSID; self.onRenameSSID = onRenameSSID
        self.onSaveReboot = onSaveReboot; self.onSaveLED = onSaveLED; self.onSaveFan = onSaveFan
        self.switchingTo = switchingTo; self.onSwitchUplink = onSwitchUplink
        self.mobile = mobile
        self.onSetAirplaneMode = onSetAirplaneMode; self.onSetCellularData = onSetCellularData
        self.onSaveAntenna = onSaveAntenna
        self.ddnsCount = ddnsCount; self.portMappingCount = portMappingCount
        self.onOpenDDNS = onOpenDDNS; self.onOpenPortMapping = onOpenPortMapping
    }

    @State private var showDisabledWiFi = false
    @State private var rebootExpanded = false
    @State private var draftTime = "04:30"
    @State private var draftWeekday = "Everyday"
    @State private var pendingUplink: UplinkTarget?
    @State private var confirmReboot = false

    private enum Section: CaseIterable { case mobile, uplink, services, wifi, reboot, hardware }

    public var body: some View {
        VStack(spacing: 0) {
            if isLive {
                ScrollView(.vertical) {
                    LazyVStack(alignment: .leading, spacing: Theme.Space.m) {
                        ForEach(Section.allCases, id: \.self) { section in
                            switch section {
                            case .mobile:
                                MobileNetworkSection(state: mobile, busy: busy,
                                                     onSetAirplane: onSetAirplaneMode,
                                                     onSetCellular: onSetCellularData,
                                                     onSaveAntenna: onSaveAntenna)
                            case .uplink: uplinkSection
                            case .services:
                                NetworkServicesSection(ddnsCount: ddnsCount, portCount: portMappingCount,
                                                       onOpenDDNS: onOpenDDNS, onOpenPorts: onOpenPortMapping)
                            case .wifi: wifiSection
                            case .reboot: rebootSection
                            case .hardware: hardwareSection
                            }
                        }
                    }
                    .padding(.horizontal, Theme.contentPadding)
                    .padding(.top, 10)
                    .padding(.bottom, Theme.contentPadding)
                }
                .scrollIndicators(.automatic)
                .scrollBounceBehavior(.basedOnSize)
            } else if rebooting {
                VStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text(L10n.t("正在重启路由器，等待重新连接…", "Rebooting router, waiting to reconnect…"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(ShadcnTokens.mutedForeground)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                disconnectedState
            }
        }
        .confirmationDialog(
            L10n.t("立即重启路由器？", "Reboot Router Now?"),
            isPresented: $confirmReboot,
            titleVisibility: .visible
        ) {
            Button(L10n.t("立即重启", "Reboot Now"), role: .destructive) { onRebootDevice() }
            Button(L10n.t("取消", "Cancel"), role: .cancel) {}
        } message: {
            Text(L10n.t("重启期间网络会暂时中断，设备恢复后将自动重新连接。",
                        "Network connectivity will briefly drop while the router restarts and reconnects automatically."))
        }
        .onChange(of: settings) { _, value in
            guard isLive, let value else {
                clearPendingControls()
                return
            }
            if !rebootExpanded {
                syncDraftSchedule(from: value)
            }
        }
        .onChange(of: isLive) { _, live in
            if !live { clearPendingControls() }
        }
        .onAppear {
            if isLive, let settings {
                syncDraftSchedule(from: settings)
            }
        }
    }

    private var disconnectedState: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            ShadcnEmptyState(
                symbol: "wifi.slash",
                title: L10n.t("设备已断开连接", "Device Disconnected"),
                subtitle: L10n.t("连接设备后可读取和调整路由器设置。", "Connect to your CPE to view and change settings.")
            )
            .padding(.horizontal, Theme.contentPadding)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func clearPendingControls() {
        rebootExpanded = false
        draftTime = "04:30"
        draftWeekday = "Everyday"
        pendingUplink = nil
        confirmReboot = false
    }

    private static func normalizedSchedule(from settings: DeviceSettings?) -> (time: String, weekday: String) {
        let rawTime = settings?.rebootTime.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let rawDay = settings?.rebootWeekday.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return (rawTime.isEmpty ? "04:30" : rawTime, rawDay.isEmpty ? "Everyday" : rawDay)
    }

    private func syncDraftSchedule(from settings: DeviceSettings?) {
        let normalized = Self.normalizedSchedule(from: settings)
        draftTime = normalized.time
        draftWeekday = normalized.weekday
    }

    static func isValidRebootTime(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[0].count == 2, parts[1].count == 2,
              let hour = Int(parts[0]), let minute = Int(parts[1]) else { return false }
        return (0...23).contains(hour) && (0...59).contains(minute)
    }

    private var fanTitle: String {
        guard let settings else { return "—" }
        return settings.fan?.title ?? (settings.fanMode.isEmpty ? "—" : L10n.t("模式 \(settings.fanMode)", "Mode \(settings.fanMode)"))
    }

    // MARK: - Uplink Modes

    private var uplinkSection: some View {
        let active = settings?.activeUplink
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                PanelHeading(L10n.t("上网运行模式", "Uplink Mode"))
                Spacer(minLength: 0)
                if settings == nil {
                    ProgressView().controlSize(.mini)
                }
            }
            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    ForEach(UplinkTarget.allCases.filter(\.isSupported), id: \.self) { target in
                        modeCard(target, active: active == target)
                    }
                }
                HStack(spacing: 6) {
                    ForEach(UplinkTarget.allCases.filter { !$0.isSupported }, id: \.self) { target in
                        pendingModeCard(target)
                    }
                }
            }
            if let pendingUplink {
                ShadcnAlert(
                    .warning,
                    message: L10n.t("切换到「\(pendingUplink.title)」会短暂断网。",
                                    "Switching to \"\(pendingUplink.title)\" will briefly disconnect.")
                ) {
                    HStack(spacing: 4) {
                        Button(L10n.t("取消", "Cancel")) { self.pendingUplink = nil }
                            .buttonStyle(ShadcnButtonStyle(.ghost, size: .xs))
                        Button(L10n.t("确认", "Switch")) {
                            let target = pendingUplink
                            self.pendingUplink = nil
                            onSwitchUplink(target)
                        }
                        .buttonStyle(ShadcnButtonStyle(.primary, size: .xs))
                        .accessibilityLabel(L10n.t("确认切换到\(pendingUplink.title)", "Confirm switch to \(pendingUplink.title)"))
                    }
                }
            }
        }
    }

    private func pendingModeCard(_ target: UplinkTarget) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return HStack(spacing: 5) {
            Image(systemName: target.symbol)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(ShadcnTokens.subtleForeground)
            Text(target.title)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(ShadcnTokens.subtleForeground)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 2)
            ShadcnBadge(L10n.t("待适配", "Soon"), variant: .outline, compact: true)
        }
        .padding(.horizontal, 9)
        .frame(maxWidth: .infinity)
        .frame(height: 30)
        .background(ShadcnTokens.muted.opacity(0.6), in: shape)
        .overlay(shape.strokeBorder(ShadcnTokens.border, lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L10n.t("\(target.title)，待适配", "\(target.title), coming soon"))
    }

    private func modeCard(_ target: UplinkTarget, active: Bool) -> some View {
        let switching = switchingTo == target
        let interactive = target.isSupported && !busy && settings != nil
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return Button {
            guard !active, interactive else { return }
            pendingUplink = target
        } label: {
            VStack(spacing: 5) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(active ? ShadcnTokens.accent.opacity(0.16) : ShadcnTokens.muted)
                        .frame(width: 26, height: 26)
                    if switching {
                        ProgressView().controlSize(.mini)
                    } else {
                        Image(systemName: target.symbol)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(active ? ShadcnTokens.accentInk : ShadcnTokens.mutedForeground)
                    }
                }

                Text(target.title)
                    .font(.system(size: 10.5, weight: active ? .semibold : .medium))
                    .foregroundStyle(active ? ShadcnTokens.accentInk : ShadcnTokens.foreground)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                HStack(spacing: 3) {
                    if active {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(ShadcnTokens.accentInk)
                        Text(L10n.t("当前", "Active"))
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(ShadcnTokens.accentInk)
                    } else {
                        Text(L10n.t("可切换", "Available"))
                            .font(.system(size: 8.5, weight: .medium))
                            .foregroundStyle(ShadcnTokens.subtleForeground)
                    }
                }
                .frame(height: 12)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(active ? ShadcnTokens.accentFill : ShadcnTokens.card, in: shape)
            .overlay(
                shape.strokeBorder(
                    active ? ShadcnTokens.accent : ShadcnTokens.border,
                    lineWidth: active ? 1.5 : 1
                )
            )
            .shadow(color: ShadcnTokens.shadow, radius: 2, x: 0, y: 1)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .disabled(!interactive)
        .opacity(settings == nil ? 0.6 : 1)
        .accessibilityLabel(L10n.t("\(target.title)\(active ? "，当前模式" : "")",
                                   "\(target.title)\(active ? ", active" : "")"))
        .accessibilityHint(L10n.t("点按后需要确认", "Confirmation required before switching"))
    }

    // MARK: - Wi-Fi

    private var wifiSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                PanelHeading(L10n.t("Wi-Fi 广播", "Wi-Fi"))
                Spacer(minLength: 0)
                if let settings, settings.wifi.count > enabledWiFi.count {
                    let disabledCount = settings.wifi.count - enabledWiFi.count
                    Button {
                        withAnimation(Theme.snap) { showDisabledWiFi.toggle() }
                    } label: {
                        HStack(spacing: 3) {
                            Text(L10n.t("已停用 Wi-Fi (\(disabledCount))", "Disabled (\(disabledCount))"))
                            Image(systemName: showDisabledWiFi ? "chevron.up" : "chevron.down")
                                .font(.system(size: 8, weight: .semibold))
                        }
                    }
                    .buttonStyle(ShadcnButtonStyle(.ghost, size: .xs))
                    .accessibilityLabel(L10n.t(
                        "已停用 Wi-Fi，\(showDisabledWiFi ? "已展开" : "已折叠")",
                        "Disabled Wi-Fi, \(showDisabledWiFi ? "expanded" : "collapsed")"
                    ))
                }
            }

            ShadcnCard(padding: 4, spacing: 0) {
                if let settings {
                    let rows = showDisabledWiFi ? settings.wifi : enabledWiFi
                    if rows.isEmpty {
                        HStack(spacing: 6) {
                            Image(systemName: "wifi.slash")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(ShadcnTokens.subtleForeground)
                            Text(L10n.t("所有 Wi-Fi 广播已停用，展开上方列表可重新启用。",
                                        "All Wi-Fi networks are disabled. Expand above to re-enable."))
                                .font(Theme.footnote)
                                .foregroundStyle(ShadcnTokens.mutedForeground)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(8)
                    } else {
                        ForEach(rows) { network in
                            WiFiRow(network: network, busy: busy,
                                    onToggle: { onToggleSSID(network, $0) },
                                    onRename: { onRenameSSID(network, $0) })
                            if network.id != rows.last?.id {
                                ShadcnSeparator(leadingInset: 8, trailingInset: 8)
                            }
                        }
                    }
                } else {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text(L10n.t("正在读取设置…", "Loading settings…"))
                            .font(.system(size: 11))
                            .foregroundStyle(ShadcnTokens.mutedForeground)
                    }
                    .padding(8)
                }
            }
        }
    }

    private var enabledWiFi: [WiFiNetwork] {
        (settings?.wifi ?? []).filter(\.enabled)
    }

    // MARK: - Scheduled Reboot

    private var rebootSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                PanelHeading(L10n.t("重启管理", "Reboot"))
                Spacer(minLength: 0)
                Button { confirmReboot = true } label: {
                    HStack(spacing: 4) {
                        if rebooting { ProgressView().controlSize(.mini) }
                        else { Image(systemName: "arrow.clockwise") }
                        Text(rebooting ? L10n.t("正在重启…", "Rebooting…") : L10n.t("立即重启", "Reboot Now"))
                    }
                }
                .buttonStyle(ShadcnButtonStyle(.destructiveOutline, size: .xs))
                .disabled(busy || rebooting || settings == nil)
                .accessibilityLabel(L10n.t("立即重启路由器，需要确认", "Reboot router now, confirmation required"))
            }

            ShadcnCard(padding: 10, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(ShadcnTokens.mutedForeground)
                        .frame(width: 16)
                    Button {
                        withAnimation(Theme.snap) { rebootExpanded.toggle() }
                    } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(L10n.t("定时重启", "Scheduled Reboot"))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(ShadcnTokens.foreground)
                                .fixedSize()
                            Text(rebootSummary)
                                .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                                .foregroundStyle(ShadcnTokens.mutedForeground)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                            Image(systemName: rebootExpanded ? "chevron.up" : "chevron.down")
                                .font(.system(size: 8.5, weight: .semibold))
                                .foregroundStyle(ShadcnTokens.subtleForeground)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(settings == nil)
                    .accessibilityLabel(L10n.t(
                        "定时重启，\(rebootSummary)，点击\(rebootExpanded ? "收起" : "展开")",
                        "Scheduled reboot, \(rebootSummary), click to \(rebootExpanded ? "collapse" : "expand")"
                    ))

                    Toggle("", isOn: Binding(
                        get: { settings?.rebootEnabled ?? false },
                        set: { enabled in
                            let schedule = Self.normalizedSchedule(from: settings)
                            onSaveReboot(enabled, schedule.time, schedule.weekday)
                        }
                    ))
                    .labelsHidden()
                    .toggleStyle(ShadcnSwitchStyle())
                    .disabled(busy || settings == nil)
                    .accessibilityLabel(L10n.t("启用定时重启", "Enable scheduled reboot"))
                }

                if rebootExpanded, settings != nil {
                    ShadcnSeparator()

                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Text(L10n.t("时间", "Time"))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(ShadcnTokens.mutedForeground)
                            ShadcnInput("04:30", text: $draftTime, monospaced: true, height: 26)
                                .frame(width: 78)
                                .accessibilityLabel(L10n.t("重启时间", "Reboot time"))
                            Spacer(minLength: 4)
                            Text(L10n.t("频率", "Day"))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(ShadcnTokens.mutedForeground)
                            ShadcnSelect(
                                options: Self.weekdayOptions,
                                selection: $draftWeekday,
                                minWidth: 102,
                                popoverWidth: 136,
                                height: 26,
                                arrowEdge: .bottom
                            )
                            .accessibilityLabel(L10n.t("重复周期", "Repeat weekday"))
                        }

                        if !Self.isValidRebootTime(draftTime) {
                            ShadcnAlert(
                                .destructive,
                                message: L10n.t("请输入有效的 24 小时制时间（HH:mm，例如 04:30）。",
                                                "Enter a valid 24-hour time (HH:mm, e.g. 04:30).")
                            )
                        } else {
                            Text(L10n.t("到达设定时间后设备将自动重启，期间网络会短暂中断。",
                                        "Router restarts automatically at the scheduled time with a brief outage."))
                                .font(Theme.footnote)
                                .foregroundStyle(ShadcnTokens.subtleForeground)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        if rebootDirty {
                            HStack(spacing: 6) {
                                Spacer(minLength: 0)
                                Button(L10n.t("取消", "Cancel")) {
                                    withAnimation(Theme.snap) { cancelRebootEdit() }
                                }
                                .buttonStyle(ShadcnButtonStyle(.ghost, size: .xs))
                                Button(L10n.t("保存修改", "Save")) {
                                    let trimmed = draftTime.trimmingCharacters(in: .whitespacesAndNewlines)
                                    guard Self.isValidRebootTime(trimmed) else { return }
                                    onSaveReboot(settings?.rebootEnabled ?? false, trimmed, draftWeekday)
                                    withAnimation(Theme.snap) { rebootExpanded = false }
                                }
                                .buttonStyle(ShadcnButtonStyle(.primary, size: .xs))
                                .disabled(busy || !Self.isValidRebootTime(draftTime))
                                .accessibilityLabel(L10n.t("保存定时重启修改", "Save scheduled reboot"))
                            }
                        }
                    }
                }
            }
        }
    }

    private var rebootSummary: String {
        guard let settings else { return "—" }
        guard settings.rebootEnabled else { return L10n.t("已关闭", "Off") }
        let schedule = Self.normalizedSchedule(from: settings)
        let day = schedule.weekday.isEmpty ? "" : " · \(Self.weekdayLabel(schedule.weekday))"
        return "\(schedule.time)\(day)"
    }

    private var rebootDirty: Bool {
        guard let settings else { return false }
        let normalized = Self.normalizedSchedule(from: settings)
        return draftTime.trimmingCharacters(in: .whitespacesAndNewlines) != normalized.time
            || draftWeekday != normalized.weekday
    }

    private func cancelRebootEdit() {
        syncDraftSchedule(from: settings)
        rebootExpanded = false
    }

    private static var weekdayOptions: [ShadcnSelect<String>.Option] {
        [
            .init(id: "Everyday", title: L10n.t("每天", "Every day")),
            .init(id: "Monday", title: L10n.t("周一", "Monday")),
            .init(id: "Tuesday", title: L10n.t("周二", "Tuesday")),
            .init(id: "Wednesday", title: L10n.t("周三", "Wednesday")),
            .init(id: "Thursday", title: L10n.t("周四", "Thursday")),
            .init(id: "Friday", title: L10n.t("周五", "Friday")),
            .init(id: "Saturday", title: L10n.t("周六", "Saturday")),
            .init(id: "Sunday", title: L10n.t("周日", "Sunday"))
        ]
    }

    private static func weekdayLabel(_ value: String) -> String {
        weekdayOptions.first { $0.id == value }?.title ?? value
    }

    // MARK: - Hardware Tiles

    private var hardwareSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            PanelHeading(L10n.t("硬件控制与状态", "Hardware"))
            HStack(spacing: 8) {
                ShadcnCard(padding: 10, spacing: 0) {
                    HStack(spacing: 6) {
                        Image(systemName: "lightbulb")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(ShadcnTokens.mutedForeground)
                        Text(L10n.t("机身指示灯", "Status LED"))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(ShadcnTokens.foreground)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                        Spacer(minLength: 4)
                        Toggle("", isOn: Binding(
                            get: { settings?.ledOn ?? false },
                            set: { onSaveLED($0) }
                        ))
                        .labelsHidden()
                        .toggleStyle(ShadcnSwitchStyle())
                        .disabled(busy || settings == nil)
                        .accessibilityLabel(L10n.t("机身指示灯", "Status LED"))
                    }
                    .frame(height: 26)
                }

                ShadcnCard(padding: 10, spacing: 0) {
                    HStack(spacing: 5) {
                        Image(systemName: "fanblades")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(ShadcnTokens.mutedForeground)
                        Text(L10n.t("风扇", "Fan"))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(ShadcnTokens.foreground)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: 4)
                        let fanOptions = FanMode.allCases.map {
                            ShadcnSelect<FanMode?>.Option(id: $0, title: $0.title)
                        }
                        ShadcnSelect(
                            options: fanOptions,
                            selection: .constant(settings?.fan),
                            placeholder: fanTitle,
                            popoverWidth: 144,
                            height: 26,
                            arrowEdge: .bottom
                        ) { mode in
                            guard let mode, isLive, settings != nil, !busy, mode != settings?.fan else { return }
                            onSaveFan(mode)
                        }
                        .disabled(!isLive || busy || settings == nil)
                        .accessibilityLabel(L10n.t("风扇模式：\(fanTitle)", "Fan mode: \(fanTitle)"))
                    }
                    .frame(height: 26)
                }
            }

            ShadcnCard(padding: 10, spacing: 0) {
                HStack(spacing: 9) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(ShadcnTokens.muted)
                            .frame(width: 28, height: 28)
                        Image(systemName: "rectangle.stack")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(ShadcnTokens.mutedForeground)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("MLO 多链路聚合", "Wi-Fi 7 MLO"))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(ShadcnTokens.foreground)
                        Text(L10n.t("多频段协同连接", "Multi-Link Operation"))
                            .font(Theme.footnote)
                            .foregroundStyle(ShadcnTokens.mutedForeground)
                    }
                    Spacer(minLength: 4)
                    if let settings {
                        if settings.supportsMLO {
                            ShadcnBadge(
                                L10n.t("\(settings.mloGroups) 个链路组", "\(settings.mloGroups) Groups"),
                                variant: .accent,
                                compact: true
                            )
                        } else {
                            ShadcnBadge(L10n.t("暂不支持", "Not Supported"), variant: .secondary, compact: true)
                        }
                    } else {
                        ShadcnBadge("—", variant: .secondary, compact: true)
                    }
                }
            }
        }
    }
}

/// One SSID row with click-to-rename pencil affordance, inline shadcn rename controls,
/// and deterministic switch.
private struct WiFiRow: View {
    let network: WiFiNetwork
    let busy: Bool
    let onToggle: (Bool) -> Void
    let onRename: (String) -> Void

    @State private var name = ""
    @State private var editing = false
    @State private var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: ShadcnTokens.Radius.control, style: .continuous)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Button {
                    guard !busy else { return }
                    name = network.ssid
                    editing = true
                } label: {
                    HStack(spacing: 5) {
                        Text(network.ssid)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(network.enabled ? ShadcnTokens.foreground : ShadcnTokens.mutedForeground)
                            .lineLimit(1)
                        if hovering && !busy {
                            Image(systemName: "pencil")
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(ShadcnTokens.subtleForeground)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(busy)
                .help(L10n.t("点击修改 Wi-Fi 名称", "Click to rename Wi-Fi"))
                .accessibilityLabel(L10n.t("\(network.ssid)，点击改名", "\(network.ssid), click to rename"))

                Spacer(minLength: 4)

                if !network.band.isEmpty {
                    ShadcnBadge(network.band, variant: .secondary, compact: true)
                }

                Toggle("", isOn: Binding(get: { network.enabled }, set: { onToggle($0) }))
                    .labelsHidden()
                    .toggleStyle(ShadcnSwitchStyle())
                    .disabled(busy)
                    .accessibilityLabel(L10n.t("\(network.ssid) 启用", "Enable \(network.ssid)"))
            }

            if editing {
                HStack(spacing: 6) {
                    ShadcnInput(L10n.t("Wi-Fi 名称", "SSID Name"), text: $name, height: 26) {
                        commit()
                    }
                    .disabled(busy)
                    Button(L10n.t("保存", "Save")) { commit() }
                        .buttonStyle(ShadcnButtonStyle(.primary, size: .xs))
                        .disabled(busy || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Button(L10n.t("取消", "Cancel")) { editing = false }
                        .buttonStyle(ShadcnButtonStyle(.ghost, size: .xs))
                        .disabled(busy)
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(hovering ? ShadcnTokens.cardHover : .clear, in: shape)
        .onHover { hovering = $0 }
    }

    private func commit() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !busy else { return }
        onRename(trimmed)
        editing = false
    }
}
