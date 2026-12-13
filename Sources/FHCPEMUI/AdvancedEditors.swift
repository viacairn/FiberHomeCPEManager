import SwiftUI
import FHCPECore

struct DDNSDraft {
    var wanID = ""
    var providerChoice = "dyndns"
    var customProvider = ""
    var hostname = ""
    var username = ""
    var password = ""
    var enabled = false

    init(entry: DDNSEntry? = nil, wans: [WANConnectionRef] = []) {
        wanID = entry?.wan.id ?? wans.first?.id ?? ""
        if let entry {
            let known = DDNSInput.providers.contains(entry.provider)
            providerChoice = known ? entry.provider : "Others"
            customProvider = known ? "" : entry.provider
            hostname = entry.hostname; username = entry.username; password = entry.password
            enabled = entry.enabled
        }
    }

    func input(wans: [WANConnectionRef]) -> DDNSInput? {
        guard let wan = wans.first(where: { $0.id == wanID }) else { return nil }
        return DDNSInput(wan: wan, provider: providerChoice == "Others" ? customProvider : providerChoice,
                         hostname: hostname, username: username, password: password, enabled: enabled)
    }

    var validationError: String? {
        let provider = (providerChoice == "Others" ? customProvider : providerChoice)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let host = hostname.trimmingCharacters(in: .whitespacesAndNewlines)
        let user = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let pass = password.trimmingCharacters(in: .whitespacesAndNewlines)
        guard [provider, host, user, pass].allSatisfy({ !$0.isEmpty && $0.count <= 64 }) else {
            return L10n.t("服务商地址、域名、用户名和密码均须为 1–64 个字符。",
                          "Provider, hostname, username, and password must each be 1–64 characters.")
        }
        return nil
    }
}

struct PortMappingDraft {
    var wanID = ""
    var localIP = ""
    var internalPort = ""
    var internalEnd = ""
    var externalPort = ""
    var externalEnd = ""
    var proto: PortMappingProtocol = .tcp
    var enabled = false

    init(wans: [WANConnectionRef] = []) { wanID = wans.first?.id ?? "" }

    init(entry: PortMappingEntry, wans: [WANConnectionRef]) {
        wanID = entry.wan.id; localIP = entry.localIP
        internalPort = String(entry.internalPort); internalEnd = String(entry.internalEnd)
        externalPort = String(entry.externalPort); externalEnd = String(entry.externalEnd)
        proto = entry.proto; enabled = entry.enabled
    }

    mutating func setExternalPort(_ value: String) {
        let previous = externalPort
        if externalEnd.isEmpty || externalEnd == previous { externalEnd = value }
        if internalPort.isEmpty || internalPort == previous { internalPort = value }
        if internalEnd.isEmpty || internalEnd == previous { internalEnd = value }
        externalPort = value
    }

    func input(wans: [WANConnectionRef]) -> PortMappingInput? {
        guard let wan = wans.first(where: { $0.id == wanID }),
              let firstInternal = Int(internalPort.trimmingCharacters(in: .whitespacesAndNewlines)),
              let lastInternal = Int(internalEnd.trimmingCharacters(in: .whitespacesAndNewlines)),
              let firstExternal = Int(externalPort.trimmingCharacters(in: .whitespacesAndNewlines)),
              let lastExternal = Int(externalEnd.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            return nil
        }
        return PortMappingInput(wan: wan,
                                localIP: localIP.trimmingCharacters(in: .whitespacesAndNewlines),
                                internalPort: firstInternal, internalEnd: lastInternal,
                                externalPort: firstExternal, externalEnd: lastExternal,
                                proto: proto, enabled: enabled)
    }
}

@MainActor extension ShellModel {
    var availableDDNSWANs: [WANConnectionRef] {
        wanConnections.filter { wan in ddnsEntries.filter { $0.wan.id == wan.id }.count < 4 }
    }

    var availablePortMappingWANs: [WANConnectionRef] {
        wanConnections.filter { wan in
            portMappings.filter { $0.wan.id == wan.id }.count < PortMappingService.maxEntriesPerWAN
        }
    }

    func presentDDNSEditor(_ entry: DDNSEntry?) {
        guard data.isLive, !advancedBusy, !advancedSaving else { return }
        editingDDNS = entry
        let candidateWANs = entry == nil ? (availableDDNSWANs.isEmpty ? wanConnections : availableDDNSWANs) : wanConnections
        ddnsDraft = DDNSDraft(entry: entry, wans: candidateWANs)
        ddnsEditorPresented = true
    }

    func dismissDDNSEditor() {
        ddnsEditorPresented = false; editingDDNS = nil; ddnsDraft = DDNSDraft()
    }

    func presentPortMappingEditor(_ entry: PortMappingEntry?) {
        guard data.isLive, !advancedBusy, !advancedSaving else { return }
        editingPortMapping = entry
        let candidateWANs = entry == nil
            ? (availablePortMappingWANs.isEmpty ? wanConnections : availablePortMappingWANs)
            : wanConnections
        portMappingDraft = entry.map { PortMappingDraft(entry: $0, wans: candidateWANs) }
            ?? PortMappingDraft(wans: candidateWANs)
        portMappingEditorPresented = true
    }

    func dismissPortMappingEditor() {
        portMappingEditorPresented = false; editingPortMapping = nil; portMappingDraft = PortMappingDraft()
    }

    /// The shell owns writes and editor lifetime, including while a poll is stale.
    func performAdvancedMutation(_ action: @escaping @MainActor () async throws -> Void,
                                 onSuccess: @escaping @MainActor () -> Void = {}) {
        guard data.isLive, !advancedBusy, !advancedSaving else { return }
        advancedSaving = true
        advancedTask = Task { [weak self] in
            guard let self else { return }
            defer { if !Task.isCancelled { self.advancedSaving = false; self.advancedTask = nil } }
            do {
                try await action()
                guard !Task.isCancelled else { return }
                onSuccess()
            } catch {
                guard !Task.isCancelled, !(error is CancellationError),
                      error as? CPEError != .authentication else { return }
                self.notices.show(error.localizedDescription, tone: .error)
            }
        }
    }
}


// MARK: - Desktop Sheet Editors & Inline Rows

struct DHCPReservationEditor: View {
    let device: ConnectedDevice
    let existingReservation: DHCPReservation?
    let isLive: Bool
    let onSave: (@MainActor (ConnectedDevice, String) async throws -> Void)?
    @Environment(\.dismiss) private var dismiss
    @State private var ip: String
    @State private var saving = false
    @State private var saveError: String?

    init(device: ConnectedDevice, existingReservation: DHCPReservation?, isLive: Bool,
         onSave: (@MainActor (ConnectedDevice, String) async throws -> Void)?) {
        self.device = device
        self.existingReservation = existingReservation
        self.isLive = isLive
        self.onSave = onSave
        self._ip = State(initialValue: existingReservation?.ip ?? device.ip)
    }

    private var validationError: String? {
        do {
            _ = try DHCPReservation(mac: device.mac ?? "", ip: ip)
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(existingReservation == nil
                 ? L10n.t("设置固定 IP", "Assign Static IP")
                 : L10n.t("修改固定 IP", "Edit Static IP"))
                .font(.system(size: 14.5, weight: .semibold))
                .foregroundStyle(LiquidTokens.ink)

            LiquidCard(padding: 10, spacing: 3) {
                Text(device.name)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(LiquidTokens.ink)
                    .lineLimit(1)
                Text(device.mac ?? "—")
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(LiquidTokens.inkSecondary)
                    .textSelection(.enabled)
            }

            VStack(alignment: .leading, spacing: 5) {
                Text(L10n.t("IPv4 地址", "IPv4 Address"))
                    .font(Theme.label)
                    .foregroundStyle(LiquidTokens.inkSecondary)
                LiquidInput("192.168.8.120", text: $ip, monospaced: true, height: 31, onSubmit: save)
                    .disabled(saving)
                    .accessibilityLabel(L10n.t("固定 IPv4 地址", "Static IPv4 Address"))
                Text(L10n.t("在路由器中为此设备保留 IP，续租或重新连接后生效。",
                            "Reserves this IP on the router; takes effect on DHCP renewal or reconnect."))
                    .font(Theme.footnote)
                    .foregroundStyle(LiquidTokens.inkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let displayedError = saveError ?? validationError {
                LiquidAlert(.destructive, message: displayedError)
            }

            HStack(spacing: 8) {
                Spacer(minLength: 0)
                Button(L10n.t("取消", "Cancel")) { dismiss() }
                    .buttonStyle(LiquidButtonStyle(.glass, size: .sm, pill: true))
                    .keyboardShortcut(.cancelAction)
                    .disabled(saving)
                if saving {
                    ProgressView().controlSize(.mini)
                }
                Button(action: save) {
                    Text(saving ? L10n.t("正在保存…", "Saving…") : L10n.t("保存固定 IP", "Save Static IP"))
                }
                .buttonStyle(LiquidButtonStyle(.primary, size: .sm, pill: true))
                .keyboardShortcut(.defaultAction)
                .disabled(!isLive || saving || onSave == nil || validationError != nil)
            }
            .padding(.top, 2)
        }
        .padding(Theme.contentPadding)
        .frame(width: 360)
        .background(LiquidTokens.cardProminent)
        .interactiveDismissDisabled(saving)
        .onChange(of: ip) { _, _ in saveError = nil }
        .appNoticeOverlay(top: 36)
    }

    private func save() {
        guard isLive, !saving, validationError == nil, let onSave else { return }
        saving = true
        saveError = nil
        Task { @MainActor in
            defer { saving = false }
            do {
                try await onSave(device, ip.trimmingCharacters(in: .whitespacesAndNewlines))
                dismiss()
            } catch {
                guard !(error is CancellationError), error as? CPEError != .authentication else { return }
                saveError = error.localizedDescription
            }
        }
    }
}

struct DDNSForm: View {
    @Binding var draft: DDNSDraft
    let wans: [WANConnectionRef]
    let editing: Bool
    let locked: Bool
    let saving: Bool
    let error: String?
    let canSave: Bool
    let onCancel: () -> Void
    let onSave: () -> Void

    private var providerOptions: [LiquidSelect<String>.Option] {
        [
            .init(id: "dyndns", title: "DynDNS"),
            .init(id: "tzo", title: "TZO"),
            .init(id: "ORAY", title: "oray.com"),
            .init(id: "No-IP.com", title: "No-IP.com"),
            .init(id: "Others", title: L10n.t("其他", "Other"))
        ]
    }

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 11) {
                Text(editing ? L10n.t("编辑 DDNS", "Edit DDNS") : L10n.t("添加 DDNS", "Add DDNS"))
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(LiquidTokens.ink)

                field("WAN") {
                    LiquidSelect(
                        options: wans.map { .init(id: $0.id, title: $0.title) },
                        selection: $draft.wanID,
                        fullWidth: true,
                        popoverWidth: 260,
                        height: 31
                    )
                    .disabled(editing || locked)
                }

                field(L10n.t("服务商", "Provider")) {
                    LiquidSelect(
                        options: providerOptions,
                        selection: $draft.providerChoice,
                        fullWidth: true,
                        popoverWidth: 200,
                        height: 31
                    )
                    .disabled(locked)
                }

                if draft.providerChoice == "Others" {
                    field(L10n.t("服务商地址", "Custom Provider")) {
                        PanelTextField(text: $draft.customProvider,
                                       placeholder: L10n.t("服务商地址", "Provider address"))
                            .disabled(locked)
                    }
                }

                field(L10n.t("域名 / 主机名", "Hostname")) {
                    PanelTextField(text: $draft.hostname, placeholder: "home.example.com", monospaced: true)
                        .disabled(locked)
                }

                field(L10n.t("用户名", "Username")) {
                    PanelTextField(text: $draft.username, placeholder: L10n.t("DDNS 用户名", "DDNS username"))
                        .disabled(locked)
                }

                field(L10n.t("密码", "Password")) {
                    PanelTextField(text: $draft.password, placeholder: L10n.t("DDNS 密码", "DDNS password"), secure: true)
                        .disabled(locked)
                }

                Toggle(isOn: $draft.enabled) {
                    Text(L10n.t("启用此条 DDNS", "Enable this DDNS rule"))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(LiquidTokens.ink)
                }
                .toggleStyle(LiquidCheckboxStyle())
                .disabled(locked)

                if let error {
                    LiquidAlert(.destructive, message: error)
                }

                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    Button(L10n.t("取消", "Cancel"), action: onCancel)
                        .buttonStyle(LiquidButtonStyle(.glass, size: .sm, pill: true))
                        .keyboardShortcut(.cancelAction)
                        .disabled(saving)
                    if saving { ProgressView().controlSize(.mini) }
                    Button(saving ? L10n.t("正在保存…", "Saving…") : L10n.t("保存", "Save"), action: onSave)
                        .buttonStyle(LiquidButtonStyle(.primary, size: .sm, pill: true))
                        .keyboardShortcut(.defaultAction)
                        .disabled(!canSave)
                }
                .padding(.top, 2)
            }
            .padding(Theme.contentPadding)
        }
        .scrollIndicators(.automatic)
        .frame(width: 360)
        .frame(maxHeight: 520)
        .background(LiquidTokens.cardProminent)
        .interactiveDismissDisabled(saving)
        .appNoticeOverlay(top: 36)
    }

    @ViewBuilder private func field<Content: View>(_ label: String,
                                                   @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(Theme.label)
                .foregroundStyle(LiquidTokens.inkSecondary)
            content()
        }
    }
}

struct PortMappingForm: View {
    @Binding var draft: PortMappingDraft
    let wans: [WANConnectionRef]
    let devices: [ConnectedDevice]
    let editing: Bool
    let locked: Bool
    let saving: Bool
    let error: String?
    let canSave: Bool
    let onCancel: () -> Void
    let onSave: () -> Void

    private var onlineDevices: [ConnectedDevice] {
        devices.filter { !$0.ip.isEmpty && $0.ip != "—" }
    }

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 11) {
                Text(editing ? L10n.t("编辑端口映射", "Edit Port Rule") : L10n.t("添加端口映射", "Add Port Rule"))
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(LiquidTokens.ink)

                field("WAN") {
                    LiquidSelect(
                        options: wans.map { .init(id: $0.id, title: $0.title) },
                        selection: $draft.wanID,
                        fullWidth: true,
                        popoverWidth: 260,
                        height: 31
                    )
                    .disabled(locked || editing)
                }

                field(L10n.t("内网 IP", "Local IP")) {
                    HStack(spacing: 6) {
                        PanelTextField(text: $draft.localIP, placeholder: "192.168.8.120", monospaced: true)
                            .disabled(locked)
                        Menu {
                            ForEach(onlineDevices) { device in
                                Button("\(device.name) · \(device.ip)") { draft.localIP = device.ip }
                            }
                        } label: {
                            Image(systemName: "desktopcomputer")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(LiquidTokens.ink)
                                .frame(width: 29, height: 29)
                                .background(LiquidTokens.inputBackground, in: RoundedRectangle(cornerRadius: LiquidTokens.Radius.control, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: LiquidTokens.Radius.control, style: .continuous)
                                    .strokeBorder(LiquidTokens.border, lineWidth: 0.85))
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                        .disabled(locked || onlineDevices.isEmpty)
                        .help(L10n.t("从在线设备选择 IP", "Pick IP from connected devices"))
                    }
                }

                HStack(spacing: 8) {
                    field(L10n.t("内部起始端口", "Internal Start")) {
                        PanelTextField(text: $draft.internalPort, placeholder: "8080", monospaced: true)
                            .disabled(locked)
                    }
                    field(L10n.t("结束端口", "End")) {
                        PanelTextField(text: $draft.internalEnd, placeholder: "8080", monospaced: true)
                            .disabled(locked)
                    }
                }

                HStack(spacing: 8) {
                    field(L10n.t("外部起始端口", "External Start")) {
                        PanelTextField(text: Binding(get: { draft.externalPort }, set: { draft.setExternalPort($0) }),
                                       placeholder: "18080", monospaced: true)
                            .disabled(locked)
                    }
                    field(L10n.t("结束端口", "End")) {
                        PanelTextField(text: $draft.externalEnd, placeholder: "18080", monospaced: true)
                            .disabled(locked)
                    }
                }

                field(L10n.t("协议", "Protocol")) {
                    LiquidSegmentedControl(
                        items: PortMappingProtocol.allCases.map { .init(id: $0, title: $0.title) },
                        selection: $draft.proto
                    )
                    .disabled(locked)
                }

                Toggle(isOn: $draft.enabled) {
                    Text(L10n.t("启用此条规则", "Enable this rule"))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(LiquidTokens.ink)
                }
                .toggleStyle(LiquidCheckboxStyle())
                .disabled(locked)

                if let error {
                    LiquidAlert(.destructive, message: error)
                }

                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    Button(L10n.t("取消", "Cancel"), action: onCancel)
                        .buttonStyle(LiquidButtonStyle(.glass, size: .sm, pill: true))
                        .keyboardShortcut(.cancelAction)
                        .disabled(saving)
                    if saving { ProgressView().controlSize(.mini) }
                    Button(saving ? L10n.t("正在保存…", "Saving…") : L10n.t("保存", "Save"), action: onSave)
                        .buttonStyle(LiquidButtonStyle(.primary, size: .sm, pill: true))
                        .keyboardShortcut(.defaultAction)
                        .disabled(!canSave)
                }
                .padding(.top, 2)
            }
            .padding(Theme.contentPadding)
        }
        .scrollIndicators(.automatic)
        .frame(width: 360)
        .frame(maxHeight: 520)
        .background(LiquidTokens.cardProminent)
        .interactiveDismissDisabled(saving)
        .appNoticeOverlay(top: 36)
    }

    @ViewBuilder private func field<Content: View>(_ label: String,
                                                   @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(Theme.label)
                .foregroundStyle(LiquidTokens.inkSecondary)
            content()
        }
    }
}

/// One SSID row with inline rename and Liquid switch.
struct WiFiRow: View {
    let network: WiFiNetwork
    let busy: Bool
    let onToggle: (Bool) -> Void
    let onRename: (String) -> Void

    @State private var name = ""
    @State private var editing = false
    @State private var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: LiquidTokens.Radius.control, style: .continuous)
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
                            .foregroundStyle(network.enabled ? LiquidTokens.ink : LiquidTokens.inkSecondary)
                            .lineLimit(1)
                        if hovering && !busy {
                            Image(systemName: "pencil")
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(LiquidTokens.inkTertiary)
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
                    LiquidBadge(network.band, tone: network.band.contains("5") ? .signal : .jade, compact: true)
                }

                Toggle("", isOn: Binding(get: { network.enabled }, set: { onToggle($0) }))
                    .labelsHidden()
                    .toggleStyle(LiquidSwitchStyle())
                    .disabled(busy)
                    .accessibilityLabel(L10n.t("\(network.ssid) 启用", "Enable \(network.ssid)"))
            }

            if editing {
                HStack(spacing: 6) {
                    LiquidInput(L10n.t("Wi-Fi 名称", "SSID Name"), text: $name, height: 27) {
                        commit()
                    }
                    .disabled(busy)
                    Button(L10n.t("保存", "Save")) { commit() }
                        .buttonStyle(LiquidButtonStyle(.primary, size: .xs, pill: true))
                        .disabled(busy || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Button(L10n.t("取消", "Cancel")) { editing = false }
                        .buttonStyle(LiquidButtonStyle(.ghost, size: .xs, pill: true))
                        .disabled(busy)
                }
                .onExitCommand { editing = false }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(hovering ? LiquidTokens.cardHover : .clear, in: shape)
        .onHover { hovering = $0 }
    }

    private func commit() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !busy else { return }
        guard trimmed != network.ssid else {
            editing = false
            return
        }
        onRename(trimmed)
        editing = false
    }
}


enum ControlsPage {
    static func normalizedSchedule(from settings: DeviceSettings?) -> (time: String, weekday: String) {
        let rawTime = settings?.rebootTime.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let rawDay = settings?.rebootWeekday.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return (rawTime.isEmpty ? "04:30" : rawTime, rawDay.isEmpty ? "Everyday" : rawDay)
    }

    static func isValidRebootTime(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[0].count == 2, parts[1].count == 2,
              let hour = Int(parts[0]), let minute = Int(parts[1]) else { return false }
        return (0...23).contains(hour) && (0...59).contains(minute)
    }

    static var weekdayOptions: [LiquidSelect<String>.Option] {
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
}

struct DDNSRow: View {
    let entry: DDNSEntry
    let canInteract: Bool
    let onEdit: () -> Void
    let onToggle: (Bool) -> Void
    let onDelete: () -> Void
    @State private var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: LiquidTokens.Radius.control, style: .continuous)
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(entry.hostname)
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(entry.enabled ? LiquidTokens.ink : LiquidTokens.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    LiquidBadge(entry.providerTitle, tone: .neutral, compact: true)
                }
                Text("\(entry.wan.title) · \(entry.username)")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(LiquidTokens.inkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            Toggle("", isOn: Binding(get: { entry.enabled }, set: { onToggle($0) }))
                .labelsHidden()
                .toggleStyle(LiquidSwitchStyle())
                .disabled(!canInteract)
            Button(action: onEdit) {
                Image(systemName: "pencil")
                    .font(.system(size: 10.5, weight: .semibold))
            }
            .buttonStyle(LiquidButtonStyle(.ghost, size: .iconSm, pill: true))
            .disabled(!canInteract)
            Button(action: onDelete) {
                Image(systemName: "trash")
                    .font(.system(size: 10.5, weight: .medium))
            }
            .buttonStyle(LiquidButtonStyle(.ghost, size: .iconSm, pill: true))
            .disabled(!canInteract)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 7)
        .background(hovering ? LiquidTokens.cardHover : .clear, in: shape)
        .onHover { hovering = $0 }
    }
}

struct PortMappingRow: View {
    let entry: PortMappingEntry
    let canInteract: Bool
    let onEdit: () -> Void
    let onToggle: (Bool) -> Void
    let onDelete: () -> Void
    @State private var hovering = false

    private var externalRange: String {
        entry.externalPort == entry.externalEnd
            ? "\(entry.externalPort)"
            : "\(entry.externalPort)–\(entry.externalEnd)"
    }

    private var internalRange: String {
        entry.internalPort == entry.internalEnd
            ? "\(entry.internalPort)"
            : "\(entry.internalPort)–\(entry.internalEnd)"
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: LiquidTokens.Radius.control, style: .continuous)
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(":\(externalRange) → \(entry.localIP):\(internalRange)")
                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(entry.enabled ? LiquidTokens.ink : LiquidTokens.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    LiquidBadge(entry.proto.title, tone: .signal, compact: true)
                }
                Text(entry.wan.title)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(LiquidTokens.inkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            Toggle("", isOn: Binding(get: { entry.enabled }, set: { onToggle($0) }))
                .labelsHidden()
                .toggleStyle(LiquidSwitchStyle())
                .disabled(!canInteract)
            Button(action: onEdit) {
                Image(systemName: "pencil")
                    .font(.system(size: 10.5, weight: .semibold))
            }
            .buttonStyle(LiquidButtonStyle(.ghost, size: .iconSm, pill: true))
            .disabled(!canInteract)
            Button(action: onDelete) {
                Image(systemName: "trash")
                    .font(.system(size: 10.5, weight: .medium))
            }
            .buttonStyle(LiquidButtonStyle(.ghost, size: .iconSm, pill: true))
            .disabled(!canInteract)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 7)
        .background(hovering ? LiquidTokens.cardHover : .clear, in: shape)
        .onHover { hovering = $0 }
    }
}
