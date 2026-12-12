import SwiftUI
import FHCPECore

/// Ultra-high-density Monochrome Quartz Desktop Telemetry Command Center.
/// Strict architectural grid alignment:
/// - Band 1: Unified Carrier / Dual-WAN / Status ribbon with hairline vertical dividers
/// - Band 2: Symmetrical 4-column KPI strip (DL waveform, UL waveform, Data Budget, System Vitals)
/// - Band 3: Hairlined RF Engineering Matrix (4 RF gauges + 6×2 technical parameter table)
/// - Band 4: 50/50 Live Operations Strip (Serving/Neighbor Cells + LAN Clients & Rules)
public struct DesktopOverviewView: View {
    @Bindable public var model: ShellModel
    public let onOpenCellular: () -> Void
    public let onOpenDevices: () -> Void
    public let onOpenSMS: () -> Void

    public init(
        model: ShellModel,
        onOpenCellular: @escaping () -> Void,
        onOpenDevices: @escaping () -> Void,
        onOpenSMS: @escaping () -> Void
    ) {
        self.model = model
        self.onOpenCellular = onOpenCellular
        self.onOpenDevices = onOpenDevices
        self.onOpenSMS = onOpenSMS
    }

    private var data: PageData { model.data }

    public var body: some View {
        GeometryReader { geo in
            let compact = geo.size.width < 760
            ScrollView(.vertical) {
                VStack(spacing: 9) {
                    // Band 1: Unified Carrier + Dual-WAN + Registration Ribbon
                    unifiedLinkRibbon(compact: compact)

                    // Band 2: Symmetrical KPI Matrix (2×2 when narrow, 4-col when wide)
                    if compact {
                        VStack(spacing: 9) {
                            HStack(alignment: .top, spacing: 9) {
                                throughputCell(
                                    title: L10n.t("下行速率", "Download"),
                                    symbol: "arrow.down",
                                    rateBits: data.snapshot?.downloadBps,
                                    series: model.throughputHistory.map(\.downloadBps),
                                    lineColor: LiquidTokens.signal
                                )
                                throughputCell(
                                    title: L10n.t("上行速率", "Upload"),
                                    symbol: "arrow.up",
                                    rateBits: data.snapshot?.uploadBps,
                                    series: model.throughputHistory.map(\.uploadBps),
                                    lineColor: LiquidTokens.wavelength
                                )
                            }
                            .fixedSize(horizontal: false, vertical: true)
                            HStack(alignment: .top, spacing: 9) {
                                dataBudgetCell
                                systemVitalsCell
                            }
                            .fixedSize(horizontal: false, vertical: true)
                        }
                    } else {
                        HStack(alignment: .top, spacing: 9) {
                            throughputCell(
                                title: L10n.t("下行速率", "Download"),
                                symbol: "arrow.down",
                                rateBits: data.snapshot?.downloadBps,
                                series: model.throughputHistory.map(\.downloadBps),
                                lineColor: LiquidTokens.signal
                            )
                            throughputCell(
                                title: L10n.t("上行速率", "Upload"),
                                symbol: "arrow.up",
                                rateBits: data.snapshot?.uploadBps,
                                series: model.throughputHistory.map(\.uploadBps),
                                lineColor: LiquidTokens.wavelength
                            )
                            dataBudgetCell
                            systemVitalsCell
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }

                    // Band 3: Hairlined RF Engineering Matrix (4 Gauges + Spec Table)
                    if data.shouldShowCellularSummary {
                        rfEngineeringMatrix(compact: compact)
                    }

                    // Band 4: Live Operations Strip (Cells + LAN Clients)
                    if compact {
                        VStack(spacing: 9) {
                            if data.shouldShowCellularSummary {
                                cellsSummaryTable
                            }
                            clientsSummaryTable
                        }
                    } else {
                        HStack(alignment: .top, spacing: 9) {
                            if data.shouldShowCellularSummary {
                                cellsSummaryTable
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                            }
                            clientsSummaryTable
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        }
                        .frame(maxHeight: .infinity, alignment: .top)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 0)
                .padding(.bottom, 12)
                .frame(minHeight: geo.size.height, alignment: .top)
            }
            .scrollIndicators(.automatic)
        }
    }

    // MARK: - Band 1: Unified Link & WAN Ribbon

    private func unifiedLinkRibbon(compact: Bool) -> some View {
        LiquidHeroPrism(padding: 0, spacing: 0, radius: LiquidTokens.Radius.card, isLive: data.isLive) {
            if compact {
                VStack(spacing: 0) {
                    carrierIdentityBlock
                    LiquidSeparator()
                    HStack(spacing: 0) {
                        wanFieldsStrip(compact: true)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                HStack(spacing: 0) {
                    carrierIdentityBlock
                    verticalRule
                    wanFieldsStrip(compact: false)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var carrierIdentityBlock: some View {
        HStack(spacing: 10) {
            if data.shouldShowCellularSummary {
                SignalBars(level: data.signalBars, activeColor: LiquidTokens.ink,
                           inactiveColor: LiquidTokens.borderStrong,
                           barWidth: 3.5, gap: 2.5, unit: 3.4)
            } else {
                Image(systemName: "cable.connector")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(LiquidTokens.ink)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(heroTitle)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(LiquidTokens.ink)
                        .lineLimit(1)
                    if let plmn = carrierPLMN {
                        Text(plmn)
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(LiquidTokens.inkTertiary)
                            .fixedSize()
                    }
                }
                if data.isLive, data.hasCellularSignal {
                    HStack(spacing: 4) {
                        tagText(data.network)
                        if data.isNR, let mode = data.snapshot?.nrMode, !mode.isEmpty {
                            tagText(mode)
                        }
                        if data.bandText != "—" {
                            tagText(data.bandText)
                        }
                        tagText(data.snapshot?.carrierAggregationLabel ?? L10n.t("单载波 PCC", "1CC PCC"))
                    }
                } else {
                    Text(data.snapshot?.formattedUplinkEvidence ?? data.statusText)
                        .font(.system(size: 10.5))
                        .foregroundStyle(LiquidTokens.inkSecondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func wanFieldsStrip(compact: Bool) -> some View {
        ribbonField(
            label: L10n.t("蜂窝 WAN", "Cellular WAN"),
            value: data.wanAddress ?? (data.isLive
                ? (data.hasCellularSignal ? L10n.t("未连接", "Disconnected") : L10n.t("未插卡", "No SIM"))
                : "—"),
            mono: data.wanAddress != nil,
            muted: data.wanAddress == nil
        )
        .frame(width: compact ? nil : 136)

        verticalRule

        ribbonField(
            label: L10n.t("以太网 WAN", "Ethernet WAN"),
            value: data.ethernetAddress ?? (data.isLive
                ? (data.ethernetConnected ? L10n.t("已连接", "Connected") : L10n.t("未接入", "Unplugged"))
                : "—"),
            mono: data.ethernetAddress != nil,
            muted: data.ethernetAddress == nil
        )
        .frame(width: compact ? nil : 136)

        verticalRule

        ribbonField(
            label: L10n.t("当前上行", "Active Uplink"),
            value: data.isLive ? data.uplink.title : "—",
            mono: false,
            muted: !data.isLive
        )
        .frame(width: compact ? nil : 92)

        verticalRule

        VStack(alignment: .leading, spacing: 3) {
            Text(L10n.t("网络状态", "Status"))
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(LiquidTokens.inkTertiary)
                .lineLimit(1)
            HStack(spacing: 5) {
                StatusDot(registrationDot, size: 6)
                Text(registrationLabel)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(LiquidTokens.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .frame(width: compact ? nil : 96, alignment: .leading)
        .frame(maxWidth: compact ? .infinity : nil, alignment: .leading)
    }

    private func ribbonField(label: String, value: String, mono: Bool, muted: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(LiquidTokens.inkTertiary)
                .lineLimit(1)
            Text(value)
                .font(mono ? .system(size: 11.5, weight: .semibold, design: .monospaced)
                           : .system(size: 11.5, weight: .semibold))
                .foregroundStyle(muted ? LiquidTokens.inkTertiary : LiquidTokens.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.82)
                .textSelection(.enabled)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func tagText(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
            .foregroundStyle(LiquidTokens.inkSecondary)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 5.5)
            .padding(.vertical, 1.5)
            .background(LiquidTokens.well, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(LiquidTokens.border, lineWidth: 0.6))
    }

    // MARK: - Band 2: Symmetrical 4-Column KPI Matrix

    private func throughputCell(
        title: String,
        symbol: String,
        rateBits: Double?,
        series: [Double],
        lineColor: Color
    ) -> some View {
        let formatted = data.isLive ? MetricFormatter.bitRate(rateBits) : nil
        let peak = series.max().flatMap { MetricFormatter.bitRate($0) }
        return LiquidCard(padding: 12, spacing: 7, fillHeight: true) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(lineColor)
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(LiquidTokens.inkSecondary)
                Spacer(minLength: 2)
                if let peak, !series.isEmpty {
                    Text("\(peak.value) \(peak.unit)")
                        .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(LiquidTokens.inkTertiary)
                        .lineLimit(1)
                }
            }

            HStack(alignment: .firstTextBaseline, spacing: 3.5) {
                Text(formatted?.value ?? "—")
                    .font(.system(size: 23, weight: .bold).monospacedDigit())
                    .foregroundStyle(formatted == nil ? LiquidTokens.inkTertiary : LiquidTokens.ink)
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                if let unit = formatted?.unit {
                    Text(unit)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(LiquidTokens.inkSecondary)
                }
            }

            ThroughputSparkline(values: series, color: lineColor, height: 34, showBaseline: true)
        }
        .frame(maxWidth: .infinity)
    }

    private var dataBudgetCell: some View {
        let today = data.isLive ? MetricFormatter.bytes(data.snapshot?.todayBytes) : nil
        let month = data.isLive ? MetricFormatter.bytes(data.snapshot?.monthBytes) : nil
        let rawShare: Double? = {
            guard data.isLive,
                  let t = data.snapshot?.todayBytes,
                  let m = data.snapshot?.monthBytes, m > 0 else { return nil }
            return min(1, max(0, t / m))
        }()
        let barFraction: Double = {
            guard let rawShare, rawShare > 0 else { return 0 }
            return min(1, max(0.03, rawShare))
        }()
        return LiquidCard(padding: 12, spacing: 8, fillHeight: true) {
            HStack {
                Text(L10n.t("流量统计", "Data Usage"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(LiquidTokens.inkSecondary)
                Spacer()
                Text(rawShare.map { String(format: "%.1f%%", $0 * 100) } ?? "—")
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                    .foregroundStyle(LiquidTokens.inkTertiary)
            }

            VStack(spacing: 6) {
                denseKVRow(L10n.t("今日流量", "Today"),
                           value: today.map { "\($0.value) \($0.unit)" } ?? "—",
                           emphasized: true)
                LiquidSeparator()
                denseKVRow(L10n.t("本月累计", "This Month"),
                           value: month.map { "\($0.value) \($0.unit)" } ?? "—",
                           emphasized: true)
            }

            Spacer(minLength: 2)

            RFGaugeMeter(fraction: barFraction, tint: LiquidTokens.signal, height: 4.5)
        }
        .frame(maxWidth: .infinity)
    }

    private var systemVitalsCell: some View {
        let unreadSMS = data.isLive ? model.threads.reduce(0) { $0 + $1.unreadCount } : 0
        return LiquidCard(padding: 12, spacing: 6, fillHeight: true) {
            HStack {
                Text(L10n.t("设备状态", "System"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(LiquidTokens.inkSecondary)
                Spacer()
                if let fan = model.settings?.fan {
                    Text(fan.title)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(LiquidTokens.inkTertiary)
                }
            }

            VStack(spacing: 5) {
                Button(action: onOpenDevices) {
                    denseKVRow(L10n.t("在线终端", "Clients"),
                               value: data.deviceCount.map { L10n.t("\($0) 台 ›", "\($0) ›") } ?? "—")
                }
                .buttonStyle(.plain)
                LiquidSeparator()
                Button(action: onOpenSMS) {
                    let smsText: String = {
                        guard let count = data.smsCount else { return "—" }
                        if unreadSMS > 0 {
                            return L10n.t("\(unreadSMS) 未读 / \(count) ›", "\(unreadSMS) unread ›")
                        }
                        return L10n.t("\(count) 条 ›", "\(count) ›")
                    }()
                    denseKVRow(L10n.t("短信", "SMS"), value: smsText)
                }
                .buttonStyle(.plain)
                LiquidSeparator()
                denseKVRow(L10n.t("运行时间", "Uptime"), value: data.uptimeText ?? "—")
                LiquidSeparator()
                denseKVRow(L10n.t("模组温度", "Temp"),
                           value: data.snapshot?.temperature.map { "\($0) °C" } ?? "—")
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func denseKVRow(_ label: String, value: String, emphasized: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(label)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(LiquidTokens.inkSecondary)
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(value)
                .font(.system(size: emphasized ? 13 : 11.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(value == "—" ? LiquidTokens.inkTertiary : LiquidTokens.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .contentShape(Rectangle())
    }

    // MARK: - Band 3: Hairlined RF Engineering Matrix

    private func rfEngineeringMatrix(compact: Bool) -> some View {
        let rsrpNum = MetricFormatter.number(data.radio.rsrp)
        let rsrqNum = MetricFormatter.number(data.radio.rsrq)
        let sinrNum = MetricFormatter.number(data.radio.sinr)
        let rssiNum = MetricFormatter.number(data.radio.rssi)
        let caLabel = data.isLive
            ? (data.snapshot?.carrierAggregationLabel ?? L10n.t("单载波 PCC", "1CC PCC"))
            : "—"

        return LiquidCard(padding: 0, spacing: 0) {
            // Header bar
            HStack(spacing: 8) {
                Text(L10n.t("射频遥测矩阵", "RF Telemetry Matrix"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(LiquidTokens.ink)
                Spacer()
                Button(action: onOpenCellular) {
                    HStack(spacing: 3) {
                        Text(L10n.t("蜂窝网络", "Cellular"))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 8.5, weight: .semibold))
                    }
                }
                .buttonStyle(LiquidButtonStyle(.ghost, size: .xs, pill: true))
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 8)

            LiquidSeparator()

            // Row A: 4-column equal-width RF gauges
            HStack(spacing: 0) {
                rfGaugeCell("RSRP", value: FieldFormat.dbm(data.radio.rsrp),
                            fraction: SignalQuality.rsrpFraction(rsrpNum),
                            quality: SignalQuality.rsrp(rsrpNum))
                verticalRule
                rfGaugeCell("RSRQ", value: FieldFormat.db(data.radio.rsrq),
                            fraction: SignalQuality.rsrqFraction(rsrqNum),
                            quality: SignalQuality.rsrq(rsrqNum))
                verticalRule
                rfGaugeCell("SINR", value: FieldFormat.db(data.radio.sinr),
                            fraction: SignalQuality.sinrFraction(sinrNum),
                            quality: SignalQuality.sinr(sinrNum))
                verticalRule
                rfGaugeCell("RSSI", value: FieldFormat.dbm(data.radio.rssi),
                            fraction: SignalQuality.rssiFraction(rssiNum),
                            quality: SignalQuality.rssi(rssiNum))
            }
            .fixedSize(horizontal: false, vertical: true)

            LiquidSeparator()

            if compact {
                // 3×4 grid on narrow windows so NCI / Carrier never truncate
                HStack(spacing: 0) {
                    specCell("TAC", data.radio.tac, mono: true)
                    verticalRule
                    specCell(data.isNR ? "NCI" : "Cell ID", data.radio.cell.map(FieldFormat.hex), mono: true)
                    verticalRule
                    specCell("PCI", data.radio.pci, mono: true)
                }
                .fixedSize(horizontal: false, vertical: true)
                LiquidSeparator()
                HStack(spacing: 0) {
                    specCell(data.isNR ? "NR-ARFCN" : "EARFCN", data.radio.arfcn, mono: true)
                    verticalRule
                    specCell(L10n.t("发射功率", "TX Power"), FieldFormat.dbm(data.radio.power), mono: true)
                    verticalRule
                    specCell(L10n.t("载波聚合", "Carrier"), caLabel, mono: false)
                }
                .fixedSize(horizontal: false, vertical: true)
                LiquidSeparator()
                HStack(spacing: 0) {
                    specCell("CQI", data.radio.cqi, mono: true)
                    verticalRule
                    specCell("QCI", data.radio.qci, mono: true)
                    verticalRule
                    specCell(L10n.t("上行签约", "UL AMBR"), RadioFormatting.formatAmbr(data.radio.ulAmbrKbps), mono: false)
                }
                .fixedSize(horizontal: false, vertical: true)
                LiquidSeparator()
                HStack(spacing: 0) {
                    specCell(L10n.t("下行签约", "DL AMBR"), RadioFormatting.formatAmbr(data.radio.dlAmbrKbps), mono: false)
                    verticalRule
                    specCell("SCS", normalizedRF(data.radio.scs), mono: true)
                    verticalRule
                    specCell("MIMO", normalizedRF(data.radio.mimo), mono: true)
                }
                .fixedSize(horizontal: false, vertical: true)
            } else {
                // Row B: 6 equal aligned technical cells
                HStack(spacing: 0) {
                    specCell("TAC", data.radio.tac, mono: true)
                    verticalRule
                    specCell(data.isNR ? "NCI" : "Cell ID", data.radio.cell.map(FieldFormat.hex), mono: true)
                    verticalRule
                    specCell("PCI", data.radio.pci, mono: true)
                    verticalRule
                    specCell(data.isNR ? "NR-ARFCN" : "EARFCN", data.radio.arfcn, mono: true)
                    verticalRule
                    specCell(L10n.t("发射功率", "TX Power"), FieldFormat.dbm(data.radio.power), mono: true)
                    verticalRule
                    specCell(L10n.t("载波聚合", "Carrier"), caLabel, mono: false)
                }
                .fixedSize(horizontal: false, vertical: true)

                LiquidSeparator()

                // Row C: 6 equal aligned QoS / PHY cells
                HStack(spacing: 0) {
                    specCell("CQI", data.radio.cqi, mono: true)
                    verticalRule
                    specCell("QCI", data.radio.qci, mono: true)
                    verticalRule
                    specCell(L10n.t("上行签约", "UL AMBR"), RadioFormatting.formatAmbr(data.radio.ulAmbrKbps), mono: false)
                    verticalRule
                    specCell(L10n.t("下行签约", "DL AMBR"), RadioFormatting.formatAmbr(data.radio.dlAmbrKbps), mono: false)
                    verticalRule
                    specCell("SCS", normalizedRF(data.radio.scs), mono: true)
                    verticalRule
                    specCell("MIMO", normalizedRF(data.radio.mimo), mono: true)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func rfGaugeCell(_ label: String, value: String?, fraction: Double, quality: (level: Int, tint: Color)) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(label)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(LiquidTokens.inkSecondary)
                Spacer()
                Text(qualityLabel(level: quality.level, hasValue: value != nil))
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(value == nil ? LiquidTokens.inkTertiary : quality.tint)
            }
            Text(value ?? "—")
                .font(.system(size: 16, weight: .bold).monospacedDigit())
                .foregroundStyle(value == nil ? LiquidTokens.inkTertiary : LiquidTokens.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            RFGaugeMeter(fraction: value == nil ? 0 : fraction, tint: quality.tint, height: 4)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func specCell(_ label: String, _ value: String?, mono: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2.5) {
            Text(label)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(LiquidTokens.inkTertiary)
                .lineLimit(1)
            Text(value ?? "—")
                .font(mono && value != nil
                      ? .system(size: 11.5, weight: .semibold, design: .monospaced)
                      : .system(size: 11.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(value == nil ? LiquidTokens.inkTertiary : LiquidTokens.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .textSelection(.enabled)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Band 4: 50/50 Live Operations Tables

    private var cellsSummaryTable: some View {
        let visibleCells = data.isLive ? Array(model.cells.prefix(6)) : []
        return LiquidCard(padding: 0, spacing: 0, fillHeight: true) {
            HStack {
                Text(L10n.t("服务小区与邻区", "Serving & Neighbor Cells"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(LiquidTokens.ink)
                Text(data.isLive ? "\(model.cells.count)" : "—")
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                    .foregroundStyle(LiquidTokens.inkTertiary)
                Spacer()
                Button(action: onOpenCellular) {
                    HStack(spacing: 3) {
                        Text(L10n.t("蜂窝网络", "Cellular"))
                        Image(systemName: "chevron.right").font(.system(size: 8.5, weight: .semibold))
                    }
                }
                .buttonStyle(LiquidButtonStyle(.ghost, size: .xs, pill: true))
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 8)

            LiquidSeparator()

            if visibleCells.isEmpty {
                Text(L10n.t("暂无小区扫描数据", "No cell data reported"))
                    .font(.system(size: 11))
                    .foregroundStyle(LiquidTokens.inkTertiary)
                    .padding(14)
            } else {
                // Table header
                HStack(spacing: 6) {
                    Text(L10n.t("状态", "Role")).frame(width: 64, alignment: .leading)
                    Text(L10n.t("频段", "Band")).frame(width: 56, alignment: .leading)
                    Text("PCI / ARFCN").frame(maxWidth: .infinity, alignment: .leading)
                    Text("RSRP").frame(width: 62, alignment: .trailing)
                    Text("SINR").frame(width: 44, alignment: .trailing)
                }
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(LiquidTokens.inkTertiary)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(LiquidTokens.well.opacity(0.45))

                ForEach(visibleCells) { cell in
                    LiquidSeparator()
                    HStack(spacing: 6) {
                        HStack(spacing: 4) {
                            StatusDot(cell.state == .serving ? .accent : .neutral, size: 5)
                            Text(cell.state.title)
                                .font(.system(size: 10.5, weight: cell.state == .serving ? .semibold : .regular))
                                .foregroundStyle(cell.state == .serving ? LiquidTokens.ink : LiquidTokens.inkSecondary)
                                .lineLimit(1)
                        }
                        .frame(width: 64, alignment: .leading)

                        Text("\(cell.tech.title) \(RadioFormatting.uppercaseBand(cell.band, tech: cell.tech))")
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(LiquidTokens.ink)
                            .lineLimit(1)
                            .frame(width: 56, alignment: .leading)

                        Text("\(cell.pci) · \(cell.channel ?? "—")")
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(LiquidTokens.inkSecondary)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        Text(FieldFormat.dbm(cell.rsrp) ?? "—")
                            .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                            .foregroundStyle(SignalQuality.rsrp(MetricFormatter.number(cell.rsrp)).tint)
                            .lineLimit(1)
                            .frame(width: 62, alignment: .trailing)

                        Text(FieldFormat.db(cell.sinr) ?? "—")
                            .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                            .foregroundStyle(LiquidTokens.ink)
                            .lineLimit(1)
                            .frame(width: 44, alignment: .trailing)
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                }
            }
        }
    }

    private var clientsSummaryTable: some View {
        let topClients = data.isLive ? Array(model.devices.prefix(6)) : []
        let count5G = model.devices.filter { $0.access == .wifi5G }.count
        let count24G = model.devices.filter { $0.access == .wifi24G }.count
        let countWired = model.devices.filter { $0.access == .wired }.count

        return LiquidCard(padding: 0, spacing: 0, fillHeight: true) {
            HStack(spacing: 6) {
                Text(L10n.t("局域网终端", "LAN Clients"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(LiquidTokens.ink)
                if data.isLive {
                    Text("5G \(count5G) · 2.4G \(count24G) · \(L10n.t("有线", "LAN")) \(countWired)")
                        .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(LiquidTokens.inkTertiary)
                }
                Spacer()
                Button(action: onOpenDevices) {
                    HStack(spacing: 3) {
                        Text(L10n.t("在线设备", "Devices"))
                        Image(systemName: "chevron.right").font(.system(size: 8.5, weight: .semibold))
                    }
                }
                .buttonStyle(LiquidButtonStyle(.ghost, size: .xs, pill: true))
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 8)

            LiquidSeparator()

            if topClients.isEmpty {
                Text(L10n.t("暂无在线终端设备", "No connected clients"))
                    .font(.system(size: 11))
                    .foregroundStyle(LiquidTokens.inkTertiary)
                    .padding(14)
            } else {
                HStack(spacing: 6) {
                    Text(L10n.t("设备名称", "Device")).frame(maxWidth: .infinity, alignment: .leading)
                    Text("IP").frame(width: 108, alignment: .leading)
                    Text(L10n.t("接入", "Link")).frame(width: 54, alignment: .center)
                    Text(L10n.t("在线", "Online")).frame(width: 48, alignment: .trailing)
                }
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(LiquidTokens.inkTertiary)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(LiquidTokens.well.opacity(0.45))

                ForEach(topClients) { device in
                    LiquidSeparator()
                    let isPinned = model.reservations.contains {
                        $0.mac == device.mac?.replacingOccurrences(of: "-", with: ":").uppercased()
                    }
                    HStack(spacing: 6) {
                        HStack(spacing: 4) {
                            Text(device.name)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(LiquidTokens.ink)
                                .lineLimit(1)
                                .layoutPriority(1)
                            if isPinned {
                                LiquidBadge(L10n.t("固定", "Static"), tone: .neutral, compact: true)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        Text(device.ip)
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(LiquidTokens.inkSecondary)
                            .lineLimit(1)
                            .frame(width: 108, alignment: .leading)

                        Text(DeviceRow.accessTitle(for: device.access))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(LiquidTokens.inkSecondary)
                            .lineLimit(1)
                            .frame(width: 54, alignment: .center)

                        Text(DeviceRow.onlineText(device.onlineSeconds) ?? "—")
                            .font(.system(size: 10, weight: .medium).monospacedDigit())
                            .foregroundStyle(LiquidTokens.inkTertiary)
                            .lineLimit(1)
                            .frame(width: 48, alignment: .trailing)
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                }
            }
        }
    }

    // MARK: - Helpers

    private var verticalRule: some View {
        Rectangle()
            .fill(LiquidTokens.border)
            .frame(width: 0.75)
    }

    private func normalizedRF(_ raw: String?) -> String? {
        guard let v = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !v.isEmpty, v != "-", v != "—" else { return nil }
        return v
    }

    private func qualityLabel(level: Int, hasValue: Bool) -> String {
        guard hasValue else { return "—" }
        switch level {
        case 5: return L10n.t("极佳", "Excellent")
        case 4: return L10n.t("良好", "Good")
        case 3: return L10n.t("中等", "Fair")
        case 2: return L10n.t("偏弱", "Weak")
        default: return L10n.t("较差", "Poor")
        }
    }

    private var heroTitle: String {
        guard data.isLive else { return L10n.t("未连接", "Disconnected") }
        if !data.hasCellularSignal && data.ethernetConnected {
            return L10n.t("以太网宽带", "Ethernet WAN")
        }
        guard let carrierPLMN else { return data.model }
        return CarrierMapper.displayName(for: carrierPLMN)
    }

    private var carrierPLMN: String? {
        guard let plmn = data.radio.plmn ?? data.snapshot?.plmn, !plmn.isEmpty, plmn != "—" else {
            return nil
        }
        return plmn
    }

    private var registrationLabel: String {
        guard data.isLive else { return L10n.t("未连接", "Offline") }
        return switch (data.cellularConnected, data.ethernetConnected) {
        case (true, true): L10n.t("双网在线", "Dual WAN")
        case (true, false): L10n.t("已注册", "Registered")
        case (false, true): L10n.t("以太网在线", "Ethernet")
        case (false, false): data.hasCellularSignal ? L10n.t("搜索中", "Searching") : L10n.t("未注册", "Unregistered")
        }
    }

    private var registrationDot: StatusDot.Tone {
        guard data.isLive else { return .neutral }
        if data.cellularConnected || data.ethernetConnected { return .positive }
        return data.hasCellularSignal ? .warning : .negative
    }
}
