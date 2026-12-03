import SwiftUI
import FHCPECore

/// Online devices list with shadcn search input, access filter select, semantic badges,
/// inline DHCP reservation sheet, and proper offline empty state.
public struct DevicesPage: View {
    public let devices: [ConnectedDevice]
    public let isLive: Bool
    @Binding public var query: String
    @Binding public var filter: AccessFilter
    public let onReload: () -> Void
    public let onReserveIP: (@MainActor (ConnectedDevice, String) async throws -> Void)?
    public let onRemoveReservation: (@MainActor (ConnectedDevice) async throws -> Void)?
    public let reservations: [DHCPReservation]
    @Environment(\.appNotices) private var notices
    @State private var removingReservation = false
    @State private var glyphs = DeviceGlyphStore()
    @State private var glyphEntries: [String: DeviceGlyph] = [:]
    @State private var editingDevice: ConnectedDevice?
    @FocusState private var searchFocused: Bool
    @State private var searchHovering = false

    public init(devices: [ConnectedDevice], isLive: Bool,
                query: Binding<String>, filter: Binding<AccessFilter>,
                onReload: @escaping () -> Void = {},
                onReserveIP: (@MainActor (ConnectedDevice, String) async throws -> Void)? = nil,
                onRemoveReservation: (@MainActor (ConnectedDevice) async throws -> Void)? = nil,
                reservations: [DHCPReservation] = []) {
        self.devices = devices; self.isLive = isLive
        self._query = query; self._filter = filter
        self.onReload = onReload
        self.onReserveIP = onReserveIP
        self.onRemoveReservation = onRemoveReservation
        self.reservations = reservations
    }

    public enum AccessFilter: String, CaseIterable, Identifiable, Sendable {
        case all, wifi24G, wifi5G, wired
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .all: L10n.t("全部", "All")
            case .wifi24G: "2.4 GHz"
            case .wifi5G: "5 GHz"
            case .wired: L10n.t("以太网", "Ethernet")
            }
        }
        func matches(_ device: ConnectedDevice) -> Bool {
            switch self {
            case .all: true
            case .wifi24G: device.access == .wifi24G
            case .wifi5G: device.access == .wifi5G
            case .wired: device.access == .wired
            }
        }
    }

    public var filtered: [ConnectedDevice] {
        guard isLive else { return [] }
        let q = query.trimmingCharacters(in: .whitespaces)
        return devices.filter { device in
            guard filter.matches(device) else { return false }
            guard !q.isEmpty else { return true }
            return device.name.localizedCaseInsensitiveContains(q)
                || device.ip.localizedCaseInsensitiveContains(q)
                || (device.hostname?.localizedCaseInsensitiveContains(q) ?? false)
        }
    }

    public var body: some View {
        let shown = filtered
        VStack(spacing: 10) {
            toolbar(shownCount: shown.count)
                .padding(.horizontal, Theme.contentPadding)
                .padding(.top, 10)
            list(shown)
        }
        .sheet(item: $editingDevice) { device in
            DHCPReservationEditor(
                device: device,
                existingReservation: reservation(for: device),
                isLive: isLive,
                onSave: onReserveIP
            )
        }
        .onChange(of: isLive) { _, live in
            if !live { editingDevice = nil }
        }
    }

    private func toolbar(shownCount: Int) -> some View {
        HStack(spacing: 8) {
            searchField(summary: summary(shownCount: shownCount))
            accessFilterSelect
        }
    }

    private func searchField(summary: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: ShadcnTokens.Radius.control, style: .continuous)
        return HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(ShadcnTokens.mutedForeground)
            TextField(L10n.t("搜索名称或 IP", "Search name or IP"), text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: 11.5))
                .foregroundStyle(ShadcnTokens.foreground)
                .focused($searchFocused)
                .accessibilityIdentifier("device-search")
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(ShadcnTokens.subtleForeground)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.t("清除搜索", "Clear search"))
            }
            Text(summary)
                .font(.system(size: 10, weight: .medium).monospacedDigit())
                .foregroundStyle(ShadcnTokens.mutedForeground)
                .padding(.horizontal, 5.5)
                .padding(.vertical, 2)
                .background(ShadcnTokens.muted, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                .fixedSize()
        }
        .padding(.leading, 9)
        .padding(.trailing, 6)
        .frame(height: 30)
        .background(ShadcnTokens.inputBackground, in: shape)
        .overlay(
            shape.strokeBorder(
                searchFocused ? ShadcnTokens.accent
                    : (searchHovering ? ShadcnTokens.borderStrong : ShadcnTokens.border),
                lineWidth: searchFocused ? 1.25 : 1
            )
        )
        .overlay(
            shape.inset(by: -1.5).stroke(searchFocused ? ShadcnTokens.ring : .clear, lineWidth: 2)
        )
        .onHover { searchHovering = $0 }
    }

    private var accessFilterSelect: some View {
        let options = AccessFilter.allCases.map { item in
            let countText = isLive
                ? L10n.t("\(devices.lazy.filter(item.matches).count) 台", "\(devices.lazy.filter(item.matches).count)")
                : "—"
            return ShadcnSelect<AccessFilter>.Option(id: item, title: item.title, detail: countText)
        }
        return ShadcnSelect(
            options: options,
            selection: $filter,
            minWidth: 96,
            popoverWidth: 168,
            height: 30,
            arrowEdge: .bottom,
            highlightActive: filter != .all
        )
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel(L10n.t("接入类型筛选", "Filter by connection type"))
        .accessibilityValue(isLive ? filter.title : L10n.t("\(filter.title)，未连接", "\(filter.title), Offline"))
        .accessibilityIdentifier("device-access-filter")
    }

    private func summary(shownCount: Int) -> String {
        guard isLive else { return "—" }
        let total = devices.count
        return query.isEmpty && filter == .all
            ? L10n.t("\(shownCount) 台", "\(shownCount)")
            : L10n.t("\(shownCount)/\(total) 台", "\(shownCount)/\(total)")
    }

    private func list(_ shown: [ConnectedDevice]) -> some View {
        ScrollView(.vertical) {
            if !isLive || shown.isEmpty {
                emptyState
                    .padding(.horizontal, Theme.contentPadding)
                    .padding(.top, 18)
            } else {
                ShadcnCard(padding: 4, spacing: 0) {
                    ForEach(shown) { device in
                        let reserved = reservation(for: device) != nil
                        DeviceRow(device: device,
                                  symbol: glyphs.glyph(for: device, in: glyphEntries)?.symbol ?? device.systemSymbol,
                                  isReserved: reserved)
                            .accessibilityHidden(true)
                            .overlay {
                                DeviceContextMenu(
                                    device: device, glyph: glyphs.glyph(for: device, in: glyphEntries),
                                    canReserveIP: onReserveIP != nil &&
                                        device.mac?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false,
                                    onReserve: { editingDevice = $0 },
                                    onGlyph: { device, glyph in
                                        glyphs.assign(glyph, to: device)
                                        glyphEntries = glyphs.all()
                                    },
                                    isReserved: reserved,
                                    canRemoveReservation: onRemoveReservation != nil && !removingReservation,
                                    onRemove: removeReservation)
                            }
                        if device.id != shown.last?.id {
                            ShadcnSeparator(leadingInset: 46, trailingInset: 8)
                        }
                    }
                }
                .padding(.horizontal, Theme.contentPadding)
                .padding(.bottom, Theme.contentPadding)
            }
        }
        .scrollIndicators(.automatic)
        .onAppear { loadGlyphAssignments() }
        .onChange(of: devices.map { [$0.id, $0.mac ?? "", $0.hostname ?? "", $0.name] }) { _, _ in
            loadGlyphAssignments()
            if let editingDevice, !devices.contains(where: { $0.id == editingDevice.id }) {
                self.editingDevice = nil
            }
        }
    }

    private func loadGlyphAssignments() {
        glyphEntries = glyphs.all()
    }

    private func reservation(for device: ConnectedDevice) -> DHCPReservation? {
        guard let mac = device.mac else { return nil }
        let normalized = mac.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "-", with: ":").uppercased()
        return reservations.first { $0.mac == normalized }
    }

    private func removeReservation(_ device: ConnectedDevice) {
        guard isLive, !removingReservation, let onRemoveReservation else { return }
        removingReservation = true
        Task { @MainActor in
            defer { removingReservation = false }
            do {
                try await onRemoveReservation(device)
            } catch {
                guard !(error is CancellationError), error as? CPEError != .authentication else { return }
                notices?.show(error.localizedDescription, tone: .error)
            }
        }
    }

    private var emptyState: some View {
        let isFiltered = isLive && (!query.isEmpty || filter != .all)
        return ShadcnEmptyState(
            symbol: isLive ? "magnifyingglass" : "wifi.slash",
            title: isLive
                ? L10n.t("没有匹配的设备", "No Matching Devices")
                : L10n.t("设备已断开连接", "Device Disconnected"),
            subtitle: isFiltered
                ? L10n.t("试试其他关键词或接入类型筛选", "Try a different search term or connection filter.")
                : (isLive
                   ? L10n.t("当前没有读取到在线终端设备", "No connected LAN clients were reported.")
                   : L10n.t("连接路由器后可查看和管理在线设备", "Connect to your CPE to view and manage connected devices.")),
            actionTitle: isFiltered ? nil : L10n.t("重新读取", "Reload"),
            onAction: isFiltered ? nil : onReload
        )
    }
}

private struct DHCPReservationEditor: View {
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
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(ShadcnTokens.foreground)

            ShadcnCard(padding: 10, spacing: 3) {
                Text(device.name)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(ShadcnTokens.foreground)
                    .lineLimit(1)
                Text(device.mac ?? "—")
                    .font(.system(size: 10.5).monospaced())
                    .foregroundStyle(ShadcnTokens.mutedForeground)
                    .textSelection(.enabled)
            }

            VStack(alignment: .leading, spacing: 5) {
                Text(L10n.t("IPv4 地址", "IPv4 Address"))
                    .font(Theme.label)
                    .foregroundStyle(ShadcnTokens.mutedForeground)
                ShadcnInput("192.168.8.120", text: $ip, monospaced: true, height: 30, onSubmit: save)
                    .disabled(saving)
                    .accessibilityLabel(L10n.t("固定 IPv4 地址", "Static IPv4 Address"))
                Text(L10n.t("在路由器中为此设备保留 IP，续租或重新连接后生效。",
                            "Reserves this IP on the router; takes effect on DHCP renewal or reconnect."))
                    .font(Theme.footnote)
                    .foregroundStyle(ShadcnTokens.subtleForeground)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let displayedError = saveError ?? validationError {
                ShadcnAlert(.destructive, message: displayedError)
            }

            HStack(spacing: 8) {
                Spacer(minLength: 0)
                Button(L10n.t("取消", "Cancel")) { dismiss() }
                    .buttonStyle(ShadcnButtonStyle(.outline, size: .sm))
                    .keyboardShortcut(.cancelAction)
                    .disabled(saving)
                if saving {
                    ProgressView().controlSize(.mini)
                }
                Button(action: save) {
                    Text(saving ? L10n.t("正在保存…", "Saving…") : L10n.t("保存固定 IP", "Save Static IP"))
                }
                .buttonStyle(ShadcnButtonStyle(.primary, size: .sm))
                .keyboardShortcut(.defaultAction)
                .disabled(!isLive || saving || onSave == nil || validationError != nil)
            }
            .padding(.top, 2)
        }
        .padding(Theme.contentPadding)
        .frame(width: Theme.compactWidth - 32)
        .background(ShadcnTokens.card)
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

private struct DeviceRow: View {
    let device: ConnectedDevice
    let symbol: String
    let isReserved: Bool
    @State private var hovering = false

    var body: some View {
        let rowShape = RoundedRectangle(cornerRadius: ShadcnTokens.Radius.control, style: .continuous)
        let style = accessStyle
        HStack(spacing: 9) {
            ZStack {
                RoundedRectangle(cornerRadius: ShadcnTokens.Radius.control, style: .continuous)
                    .fill(style.iconBackground)
                    .frame(width: 30, height: 30)
                RoundedRectangle(cornerRadius: ShadcnTokens.Radius.control, style: .continuous)
                    .strokeBorder(style.border, lineWidth: 0.75)
                    .frame(width: 30, height: 30)
                Image(systemName: symbol)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(style.foreground)
            }
            VStack(alignment: .leading, spacing: 2.5) {
                HStack(spacing: 5) {
                    Text(device.name)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(ShadcnTokens.foreground)
                        .lineLimit(1)
                    if isReserved {
                        ShadcnBadge(L10n.t("固定 IP", "Static IP"), variant: .accent, symbol: "pin.fill", compact: true)
                    }
                }
                HStack(spacing: 4) {
                    Text(device.ip)
                        .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(ShadcnTokens.mutedForeground)
                        .lineLimit(1)
                    if let duration = Self.onlineText(device.onlineSeconds) {
                        Text("·")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(ShadcnTokens.subtleForeground)
                        Text(duration)
                            .font(.system(size: 10, weight: .medium).monospacedDigit())
                            .foregroundStyle(ShadcnTokens.subtleForeground)
                            .lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 6)
            ShadcnBadge(accessTitle, variant: style.badgeVariant, compact: true)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity)
        .background(hovering ? ShadcnTokens.cardHover : .clear, in: rowShape)
        .onHover { value in withAnimation(Theme.quick) { hovering = value } }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(device.name), \(device.ip), \(accessTitle)")
    }

    private var accessTitle: String {
        switch device.access {
        case .wifi5G: "5 GHz"
        case .wifi24G: "2.4 GHz"
        case .wired: L10n.t("以太网", "Ethernet")
        case .unknown: device.access.title
        }
    }

    private struct AccessVisualStyle {
        let foreground: Color
        let iconBackground: Color
        let border: Color
        let badgeVariant: ShadcnBadgeVariant
    }

    private var accessStyle: AccessVisualStyle {
        switch device.access {
        case .wifi5G:
            return AccessVisualStyle(
                foreground: ShadcnTokens.accentInk,
                iconBackground: ShadcnTokens.accentFill,
                border: ShadcnTokens.accentBorder,
                badgeVariant: .accent
            )
        case .wifi24G:
            return AccessVisualStyle(
                foreground: ShadcnTokens.positiveInk,
                iconBackground: ShadcnTokens.positiveFill,
                border: ShadcnTokens.positiveBorder,
                badgeVariant: .success
            )
        case .wired:
            return AccessVisualStyle(
                foreground: ShadcnTokens.wiredInk,
                iconBackground: ShadcnTokens.wiredFill,
                border: ShadcnTokens.wiredBorder,
                badgeVariant: .wired
            )
        case .unknown:
            return AccessVisualStyle(
                foreground: ShadcnTokens.mutedForeground,
                iconBackground: ShadcnTokens.muted,
                border: ShadcnTokens.border,
                badgeVariant: .secondary
            )
        }
    }

    static func onlineText(_ seconds: TimeInterval?) -> String? {
        guard let seconds, seconds > 0 else { return nil }
        return MetricFormatter.formatDuration(seconds)?
            .split(separator: " ").prefix(2).joined(separator: " ")
    }
}
