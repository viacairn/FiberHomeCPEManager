import SwiftUI
import FHCPECore

/// Overview page: shadcn Zinc hero card, framed 2×2 traffic bento card, system stats card,
/// and 4×3 cellular summary card.
public struct OverviewPage: View {
    public let data: PageData
    public let onMoreInfo: () -> Void

    public init(data: PageData, onMoreInfo: @escaping () -> Void) {
        self.data = data
        self.onMoreInfo = onMoreInfo
    }

    public var body: some View {
        VStack(spacing: 8) {
            heroCard
            metricGrid
            connectionGrid
            if data.shouldShowCellularSummary {
                cellularSummary
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Theme.contentPadding)
        .padding(.top, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    // MARK: Hero card

    private var heroCard: some View {
        ShadcnCard(padding: 11, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                if data.shouldShowCellularSummary {
                    SignalBars(level: data.signalBars, activeColor: ShadcnTokens.accentInk,
                               inactiveColor: ShadcnTokens.borderStrong,
                               barWidth: 3.5, gap: 2.5, unit: 3.2)
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(ShadcnTokens.wiredFill)
                            .frame(width: 24, height: 24)
                        Image(systemName: "cable.connector")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(ShadcnTokens.wiredInk)
                    }
                }

                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(heroTitle)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(ShadcnTokens.foreground)
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                    if let plmn = carrierPLMN {
                        Text(plmn)
                            .font(.system(size: 10, weight: .medium).monospacedDigit())
                            .foregroundStyle(ShadcnTokens.subtleForeground)
                            .fixedSize()
                    }
                }

                Spacer(minLength: 4)

                if data.isLive, data.hasCellularSignal {
                    HStack(spacing: 4) {
                        ShadcnBadge(data.network, variant: .accent, compact: true)
                        if data.isNR, let mode = data.snapshot?.nrMode, !mode.isEmpty {
                            ShadcnBadge(mode, variant: .accent, compact: true)
                        }
                        if data.bandText != "—" {
                            ShadcnBadge(data.bandText, variant: .secondary, compact: true)
                        }
                    }
                    .fixedSize()
                }
            }
            .frame(minHeight: 22)

            ShadcnSeparator()

            HStack(alignment: .center, spacing: 8) {
                Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 5) {
                    addressGridRow(
                        L10n.t("蜂窝网", "Cellular"),
                        data.wanAddress,
                        placeholder: data.isLive
                            ? (data.hasCellularSignal ? L10n.t("未连接", "Disconnected") : L10n.t("未插卡", "No SIM"))
                            : "—"
                    )
                    addressGridRow(
                        L10n.t("以太网", "Ethernet"),
                        data.ethernetAddress,
                        placeholder: data.isLive
                            ? (data.ethernetConnected ? L10n.t("已连接", "Connected") : L10n.t("未接入", "Unplugged"))
                            : "—"
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .trailing, spacing: 5) {
                    heroStatusBadge
                    uplinkBadge
                }
                .fixedSize(horizontal: true, vertical: false)
            }
        }
    }

    private var heroTitle: String {
        guard data.isLive else { return "—" }
        if !data.hasCellularSignal && data.ethernetConnected {
            return L10n.t("以太网宽带", "Ethernet WAN")
        }
        guard let carrierPLMN else { return "—" }
        return CarrierMapper.displayName(for: carrierPLMN)
    }

    private var carrierPLMN: String? {
        guard let plmn = data.radio.plmn ?? data.snapshot?.plmn, !plmn.isEmpty, plmn != "—" else {
            return nil
        }
        return plmn
    }

    private func addressGridRow(_ label: String, _ value: String?, placeholder: String) -> some View {
        GridRow {
            Text(label)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(ShadcnTokens.mutedForeground)
                .lineLimit(1)
            Text(value ?? placeholder)
                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(value == nil ? ShadcnTokens.subtleForeground : ShadcnTokens.foreground)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .textSelection(.enabled)
        }
    }

    private var uplinkSymbol: String {
        switch data.uplink {
        case .cellular: "antenna.radiowaves.left.and.right"
        case .broadband: "cable.connector"
        case .aggregation: "arrow.triangle.merge"
        case .masterSlave: "arrow.left.arrow.right"
        case .unknown: "network"
        }
    }

    private var uplinkBadge: some View {
        ShadcnBadge(data.uplink.title, variant: .accent, symbol: uplinkSymbol, compact: true)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(L10n.t("当前上行模式：\(data.uplink.title)", "Active uplink: \(data.uplink.title)"))
    }

    private var heroStatus: (text: String, dot: StatusDot.Tone, variant: ShadcnBadgeVariant) {
        guard data.isLive else { return (L10n.t("设备未连接", "Offline"), .neutral, .secondary) }
        return switch (data.cellularConnected, data.ethernetConnected) {
        case (true, true): (L10n.t("已注册 · 双网在线", "Dual WAN Online"), .positive, .success)
        case (true, false): (L10n.t("已注册", "Registered"), .positive, .success)
        case (false, true): (L10n.t("以太网在线", "Ethernet Online"), .positive, .success)
        case (false, false):
            if data.hasCellularSignal {
                (L10n.t("搜索中", "Searching"), .warning, .warning)
            } else {
                (L10n.t("未注册", "Unregistered"), .negative, .destructive)
            }
        }
    }

    private var heroStatusBadge: some View {
        let state = heroStatus
        return ShadcnBadge(state.text, variant: state.variant, dot: state.dot, compact: true)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(L10n.t("网络状态：\(state.text)", "Network status: \(state.text)"))
    }

    // MARK: Framed 2x2 Traffic Bento Card

    private var metricGrid: some View {
        let valueFont = Font.system(size: 20, weight: .bold).monospacedDigit()
        return ShadcnCard(padding: 0, spacing: 0) {
            HStack(spacing: 0) {
                MetricCell(value: rate(data.snapshot?.uploadBps), unit: rateUnit(data.snapshot?.uploadBps),
                           caption: L10n.t("上行速率", "Upload"), symbol: "arrow.up",
                           valueFont: valueFont,
                           accessibilityValue: rateAccessibility(data.snapshot?.uploadBps))
                    .padding(.vertical, 10)
                    .padding(.horizontal, 8)

                Rectangle()
                    .fill(ShadcnTokens.border)
                    .frame(width: 1)

                MetricCell(value: traffic(data.snapshot?.todayBytes), unit: trafficUnit(data.snapshot?.todayBytes),
                           caption: L10n.t("今日流量", "Today"), symbol: "sun.max",
                           valueFont: valueFont,
                           accessibilityValue: trafficAccessibility(data.snapshot?.todayBytes))
                    .padding(.vertical, 10)
                    .padding(.horizontal, 8)
            }
            .fixedSize(horizontal: false, vertical: true)

            ShadcnSeparator()

            HStack(spacing: 0) {
                MetricCell(value: rate(data.snapshot?.downloadBps), unit: rateUnit(data.snapshot?.downloadBps),
                           caption: L10n.t("下行速率", "Download"), symbol: "arrow.down",
                           valueFont: valueFont,
                           accessibilityValue: rateAccessibility(data.snapshot?.downloadBps))
                    .padding(.vertical, 10)
                    .padding(.horizontal, 8)

                Rectangle()
                    .fill(ShadcnTokens.border)
                    .frame(width: 1)

                MetricCell(value: traffic(data.snapshot?.monthBytes), unit: trafficUnit(data.snapshot?.monthBytes),
                           caption: L10n.t("本月流量", "This Month"), symbol: "calendar",
                           valueFont: valueFont,
                           accessibilityValue: trafficAccessibility(data.snapshot?.monthBytes))
                    .padding(.vertical, 10)
                    .padding(.horizontal, 8)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: System Stats Card

    private var connectionGrid: some View {
        ShadcnCard(padding: 9, spacing: 6) {
            Grid(horizontalSpacing: 8, verticalSpacing: 6) {
                GridRow {
                    StatCell(
                        label: L10n.t("在线设备", "Devices"),
                        value: data.deviceCount.map { L10n.t("\($0) 台", "\($0)") },
                        symbol: "laptopcomputer"
                    )
                    StatCell(
                        label: L10n.t("短信", "SMS"),
                        value: data.smsCount.map { L10n.t("\($0) 条", "\($0)") },
                        symbol: "message"
                    )
                }
                GridRow {
                    StatCell(
                        label: L10n.t("运行时间", "Uptime"),
                        value: data.uptimeText,
                        symbol: "clock"
                    )
                    StatCell(
                        label: L10n.t("模组温度", "Temp"),
                        value: data.snapshot?.temperature.map { "\($0) °C" },
                        symbol: "thermometer.medium"
                    )
                }
            }
        }
    }

    // MARK: Cellular Summary

    private func signalCell(_ label: String, value: String?,
                            quality: (level: Int, tint: Color)) -> some View {
        VStack(spacing: 2.5) {
            Text(label)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(ShadcnTokens.mutedForeground)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(height: 12)
            Text(value ?? "—")
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                .foregroundStyle(value == nil ? ShadcnTokens.subtleForeground : ShadcnTokens.foreground)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .frame(height: 14)
            LevelMeter(level: quality.level, tint: quality.tint)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label) \(value ?? L10n.t("未知", "Unknown"))")
    }

    private func cellularStat(_ label: String, value: String?) -> some View {
        VStack(spacing: 2.5) {
            Text(label)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(ShadcnTokens.mutedForeground)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(height: 12)
            Text(value ?? "—")
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                .foregroundStyle(value == nil ? ShadcnTokens.subtleForeground : ShadcnTokens.foreground)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .textSelection(.enabled)
                .frame(height: 14)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label) \(value ?? L10n.t("未知", "Unknown"))")
    }

    private var cellularSummary: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                PanelHeading(L10n.t("蜂窝信息", "Cellular"))
                let carrierCount = data.snapshot?.carrierCount
                let aggregated = (carrierCount ?? 0) > 1
                ShadcnBadge(
                    carrierCount == nil ? "—" : (data.snapshot?.carrierAggregationLabel ?? "—"),
                    variant: aggregated ? .accent : .secondary,
                    compact: true
                )
                Spacer(minLength: 4)
                Button(action: onMoreInfo) {
                    HStack(spacing: 3) {
                        Text(L10n.t("更多", "Details"))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 8, weight: .semibold))
                    }
                }
                .buttonStyle(ShadcnButtonStyle(.outline, size: .xs, pill: true))
                .help(L10n.t("基站与小区、载波聚合与锁定配置", "Base stations, carrier aggregation, and radio locks"))
                .accessibilityLabel(L10n.t("更多蜂窝详情", "More cellular details"))
            }

            ShadcnCard(padding: 9, spacing: 0) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 6), count: 4), spacing: 8) {
                    signalCell("RSRP", value: FieldFormat.dbm(data.radio.rsrp),
                               quality: SignalQuality.rsrp(MetricFormatter.number(data.radio.rsrp)))
                    signalCell("RSRQ", value: FieldFormat.db(data.radio.rsrq),
                               quality: SignalQuality.rsrq(MetricFormatter.number(data.radio.rsrq)))
                    signalCell("SINR", value: FieldFormat.db(data.radio.sinr),
                               quality: SignalQuality.sinr(MetricFormatter.number(data.radio.sinr)))
                    signalCell("RSSI", value: FieldFormat.dbm(data.radio.rssi),
                               quality: SignalQuality.rssi(MetricFormatter.number(data.radio.rssi)))

                    cellularStat("TAC", value: data.radio.tac)
                    cellularStat(data.isNR ? "NCI" : "Cell ID", value: data.radio.cell.map(FieldFormat.hex))
                    cellularStat("PCI", value: data.radio.pci)
                    cellularStat(data.isNR ? "NR-ARFCN" : "EARFCN", value: data.radio.arfcn)

                    cellularStat("CQI", value: data.radio.cqi)
                    cellularStat(L10n.t("QCI 等级", "QCI"), value: data.radio.qci)
                    cellularStat(L10n.t("上行签约", "UL AMBR"), value: ulAmbrText)
                    cellularStat(L10n.t("下行签约", "DL AMBR"), value: dlAmbrText)
                }
            }
        }
    }

    // MARK: Formatting

    private func rate(_ bits: Double?) -> String? {
        guard data.isLive else { return nil }
        return MetricFormatter.bitRate(bits)?.value
    }
    private func rateUnit(_ bits: Double?) -> String? {
        guard data.isLive else { return nil }
        return MetricFormatter.bitRate(bits)?.unit
    }
    private func rateAccessibility(_ bits: Double?) -> String {
        guard data.isLive, let value = MetricFormatter.bitRate(bits) else {
            return L10n.t("无数据", "No data")
        }
        return "\(value.value) \(value.unit)"
    }

    private var ulAmbrText: String? { Self.formatAmbr(data.radio.ulAmbrKbps) }
    private var dlAmbrText: String? { Self.formatAmbr(data.radio.dlAmbrKbps) }

    private static func formatAmbr(_ kbps: Double?) -> String? {
        guard let kbps, kbps > 0 else { return nil }
        let value = Double(kbps)
        return value >= 1000 ? "\(Int(value / 1000)) Mbps" : "\(Int(value)) Kbps"
    }

    private func traffic(_ bytes: Double?) -> String? {
        guard data.isLive else { return nil }
        return MetricFormatter.bytes(bytes)?.value
    }
    private func trafficUnit(_ bytes: Double?) -> String? {
        guard data.isLive else { return nil }
        return MetricFormatter.bytes(bytes)?.unit
    }
    private func trafficAccessibility(_ bytes: Double?) -> String {
        guard data.isLive, let value = MetricFormatter.bytes(bytes) else {
            return L10n.t("无数据", "No data")
        }
        return "\(value.value) \(value.unit)"
    }
}

// MARK: - Page View Model

public struct PageData: Sendable, Equatable {
    private var rawSnapshot: DeviceSnapshot?
    public var snapshot: DeviceSnapshot? {
        get { isLive ? rawSnapshot : nil }
        set { rawSnapshot = newValue }
    }
    private var rawDevices: [ConnectedDevice]
    public var devices: [ConnectedDevice] {
        get { isLive ? rawDevices : [] }
        set { rawDevices = newValue }
    }
    public var stale: Bool
    public var connected: Bool

    public init(snapshot: DeviceSnapshot?, devices: [ConnectedDevice] = [], stale: Bool = false, connected: Bool = false) {
        self.rawSnapshot = snapshot; self.rawDevices = devices; self.stale = stale; self.connected = connected
    }

    public var isLive: Bool { connected && !stale && rawSnapshot != nil }
    public var model: String {
        guard let snapshot, !snapshot.model.isEmpty else { return L10n.t("待连接", "Not Connected") }
        return snapshot.model
    }
    public var statusText: String {
        if connected {
            return stale ? L10n.t("连接待确认", "Reconnecting") : L10n.t("已连接", "Connected")
        }
        return L10n.t("未连接", "Disconnected")
    }
    public var network: String {
        guard isLive, let snapshot, !snapshot.network.isEmpty else { return "—" }
        return snapshot.network
    }
    public var radio: RadioReading { snapshot?.servingRadio ?? RadioReading() }
    public var isNR: Bool { snapshot?.activeTech == .nr }
    public var signalBars: Int? { isLive ? snapshot?.signalBars : nil }
    public var deviceCount: Int? { isLive ? devices.count : nil }

    public var hasCellularSignal: Bool {
        guard isLive else { return false }
        if cellularConnected { return true }
        if radio.hasAnyValue { return true }
        if let bars = signalBars, bars > 0 { return true }
        if let plmn = radio.plmn ?? snapshot?.plmn, !plmn.isEmpty, plmn != "—" { return true }
        return false
    }

    public var shouldShowCellularSummary: Bool {
        guard isLive else { return true }
        return hasCellularSignal
    }

    public var wanAddress: String? {
        guard isLive, let address = snapshot?.wanAddress, !address.isEmpty else { return nil }
        return address
    }

    public var uptimeText: String? {
        guard isLive, let snapshot else { return nil }
        if let text = snapshot.uptime, !text.isEmpty {
            guard let seconds = Double(text) else { return text }
            return Self.uptimeDuration(seconds)
        }
        guard let seconds = snapshot.wanUptime, seconds > 0 else { return nil }
        return Self.uptimeDuration(seconds)
    }

    private static func uptimeDuration(_ seconds: Double) -> String? {
        guard let text = MetricFormatter.formatDuration(seconds) else { return nil }
        return text.hasSuffix(" 分") && !text.contains(" 小时") ? text + "钟" : text
    }

    public var smsCount: Int? { isLive ? snapshot?.smsCount : nil }
    public var uplink: UplinkMode { snapshot?.uplink ?? .unknown }
    public var uplinkAvailable: Bool { isLive && (snapshot?.uplinkAvailable ?? false) }
    public var cellularConnected: Bool { isLive && (snapshot?.cellularConnected ?? false) }
    public var ethernetConnected: Bool { isLive && (snapshot?.ethernetConnected ?? false) }

    public var ethernetAddress: String? {
        guard isLive, let address = snapshot?.ethernetAddress else { return nil }
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty || trimmed == "0.0.0.0" ? nil : trimmed
    }

    public var bandText: String {
        guard isLive, let band = radio.band, !band.isEmpty else { return "—" }
        return band.uppercased()
    }

    public var uplinkHelp: String {
        guard isLive else { return L10n.t("未连接设备，无法确认上行可用性", "Device offline; uplink status unavailable") }
        let evidence = snapshot?.formattedUplinkEvidence ?? ""
        if uplinkAvailable {
            return L10n.t(
                "设备已确认当前上行可用（\(uplink.title)）\(evidence.isEmpty ? "" : " · \(evidence)")",
                "Uplink active (\(uplink.title))\(evidence.isEmpty ? "" : " · \(evidence)")"
            )
        }
        return L10n.t(
            "当前无法确认上行可用（\(uplink.title)）\(evidence.isEmpty ? "" : " · \(evidence)")",
            "Uplink unconfirmed (\(uplink.title))\(evidence.isEmpty ? "" : " · \(evidence)")"
        )
    }
}

// MARK: - Shared Formatting Helpers

public enum FieldFormat {
    public static func dbm(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        return raw.contains("dBm") ? raw : "\(raw) dBm"
    }
    public static func db(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        return raw.contains("dB") ? raw : "\(raw) dB"
    }
    public static func hex(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        if trimmed.lowercased().hasPrefix("0x") { return trimmed }
        if let value = UInt64(trimmed) { return "0x" + String(value, radix: 16, uppercase: false) }
        return trimmed
    }
}
