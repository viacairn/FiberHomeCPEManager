import SwiftUI
import AppKit
import FHCPECore

// MARK: - Smart Verification Code Extractor

public enum OverviewOTPExtractor {
    private static let afterKeywordRegex: NSRegularExpression? = try? NSRegularExpression(
        pattern: #"(?:(?:验证码|校验码|动态码|确认码|安全码|取件码)|\b(?:verification\s+code|security\s+code|passcode|one-time\s+code|otp|code|pin)\b)[^0-9]{0,18}(?<!\d)(\d{4,8})(?!\d)"#,
        options: [.caseInsensitive]
    )

    private static let beforeKeywordRegex: NSRegularExpression? = try? NSRegularExpression(
        pattern: #"(?<!\d)(\d{4,8})(?!\d)[^0-9]{0,20}(?:(?:验证码|校验码|动态码|确认码|安全码)|\b(?:is\s+your\s+(?:verification|security|login|one-time)?\s*code|verification\s+code|passcode|otp)\b)"#,
        options: [.caseInsensitive]
    )

    /// Extracts a 4–8 digit verification code from an incoming SMS when accompanied by an explicit OTP cue.
    public static func extractCode(from body: String) -> String? {
        let range = NSRange(body.startIndex..., in: body)
        for regex in [afterKeywordRegex, beforeKeywordRegex].compactMap({ $0 }) {
            if let match = regex.firstMatch(in: body, range: range),
               match.numberOfRanges > 1,
               let codeRange = Range(match.range(at: 1), in: body) {
                return String(body[codeRange])
            }
        }
        return nil
    }
}

// MARK: - Focused Home Command Center

/// Core-info Desktop Home dashboard:
/// - Band 1: Unified Carrier / Dual-WAN / Live Pulse status ribbon
/// - Band 2: Interactive Live Dual-Series Traffic Graph (64%) + Data Usage & Full-Height Signal Vitals (36%)
/// - Band 3: 50/50 Live Activity Deck — Recently Connected Devices (ascending by online duration) | 3-Slot Recent SMS
///
/// Specialized 3GPP RF engineering tables live in `DesktopCellularView`; hardware/WAN controls live in `DesktopRouterNetworkView`.
public struct DesktopOverviewView: View {
    @Bindable public var model: ShellModel
    public let onOpenCellular: () -> Void
    public let onOpenDevices: () -> Void
    public let onOpenSMS: () -> Void

    @Environment(\.appNotices) private var notices
    @Environment(\.fhcpemLanguage) private var language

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

    /// Returns up to `limit` connected devices sorted ascending by shortest online duration.
    /// Devices without a valid non-negative `onlineSeconds` value are placed after devices with known durations.
    public static func recentlyConnectedDevices(from devices: [ConnectedDevice], limit: Int = 5) -> [ConnectedDevice] {
        guard limit > 0 else { return [] }
        let sorted = devices.sorted { lhs, rhs in
            let lValid = lhs.onlineSeconds.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
            let rValid = rhs.onlineSeconds.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
            switch (lValid, rValid) {
            case let (l?, r?) where l != r:
                return l < r
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            default:
                let nameOrder = lhs.name.localizedStandardCompare(rhs.name)
                if nameOrder != .orderedSame { return nameOrder == .orderedAscending }
                let ipOrder = lhs.ip.localizedStandardCompare(rhs.ip)
                if ipOrder != .orderedSame { return ipOrder == .orderedAscending }
                return lhs.id < rhs.id
            }
        }
        return Array(sorted.prefix(limit))
    }

    private var data: PageData { model.data }

    public var body: some View {
        let _ = language
        GeometryReader { geo in
            let compact = geo.size.width < 760
            let fitsFlat = !compact && geo.size.height >= 540

            if fitsFlat {
                VStack(spacing: 10) {
                    // Band 1: Unified Carrier & Active Link Ribbon
                    unifiedLinkRibbon(compact: false)

                    // Band 2: Interactive 90s Live Traffic Graph + Data Usage & Signal Quality
                    HStack(alignment: .top, spacing: 10) {
                        OverviewTrafficHeroCard(model: model, chartHeight: 138, flexibleChart: false)
                            .frame(maxWidth: .infinity)
                        VStack(spacing: 10) {
                            dataUsageCard(fillHeight: false)
                            signalQualityCard(fillBody: true)
                        }
                        .frame(width: min(312, max(268, geo.size.width * 0.34)))
                    }
                    .fixedSize(horizontal: false, vertical: true)

                    // Band 3: Live Activity Deck — fills remaining height down to exact 12pt bottom edge
                    HStack(alignment: .top, spacing: 10) {
                        clientsActivityCard(fillSlots: true)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        recentSMSCard(fillSlots: true)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .frame(maxHeight: .infinity)
                }
                .padding(.horizontal, 12)
                .padding(.top, 0)
                .padding(.bottom, 12)
                .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
            } else {
                ScrollView(.vertical) {
                    VStack(spacing: 10) {
                        unifiedLinkRibbon(compact: compact)

                        if compact {
                            VStack(spacing: 10) {
                                OverviewTrafficHeroCard(model: model, chartHeight: 136, flexibleChart: false)
                                HStack(alignment: .top, spacing: 10) {
                                    dataUsageCard(fillHeight: true)
                                    signalQualityCard(fillBody: false)
                                }
                                .fixedSize(horizontal: false, vertical: true)
                            }
                        } else {
                            HStack(alignment: .top, spacing: 10) {
                                OverviewTrafficHeroCard(model: model, chartHeight: 136, flexibleChart: false)
                                    .frame(maxWidth: .infinity)
                                VStack(spacing: 10) {
                                    dataUsageCard(fillHeight: false)
                                    signalQualityCard(fillBody: true)
                                }
                                .frame(width: min(312, max(268, geo.size.width * 0.34)))
                            }
                            .fixedSize(horizontal: false, vertical: true)
                        }

                        if compact {
                            VStack(spacing: 10) {
                                clientsActivityCard(fillSlots: false)
                                recentSMSCard(fillSlots: false)
                            }
                        } else {
                            HStack(alignment: .top, spacing: 10) {
                                clientsActivityCard(fillSlots: true)
                                    .frame(maxWidth: .infinity)
                                recentSMSCard(fillSlots: true)
                                    .frame(maxWidth: .infinity)
                            }
                            .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 0)
                    .padding(.bottom, 12)
                }
                .scrollIndicators(.automatic)
            }
        }
    }

    // MARK: - Band 1: Unified Carrier & Active Link Ribbon (WAN IPs live permanently in Sidebar)

    private func unifiedLinkRibbon(compact: Bool) -> some View {
        LiquidHeroPrism(padding: 0, spacing: 0, radius: LiquidTokens.Radius.card, isLive: data.isLive) {
            HStack(spacing: 0) {
                carrierIdentityBlock
                verticalRule
                wanFieldsStrip(compact: compact)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var carrierIdentityBlock: some View {
        VStack(alignment: .leading, spacing: 3.5) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(heroTitle)
                    .font(.system(size: 15.5, weight: .bold))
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
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func wanFieldsStrip(compact: Bool) -> some View {
        ribbonField(
            label: L10n.t("当前上行", "Active Uplink"),
            value: data.isLive ? data.uplink.title : "—",
            mono: false,
            muted: !data.isLive
        )
        .frame(width: compact ? 104 : 132)

        verticalRule

        VStack(alignment: .leading, spacing: 3) {
            Text(L10n.t("网络状态", "Status"))
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(LiquidTokens.inkTertiary)
                .lineLimit(1)
            HStack(spacing: 4) {
                LivePulseDot(
                    color: registrationDotColor,
                    size: 5.5,
                    active: data.isLive && data.connected
                )
                Text(registrationLabel)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(LiquidTokens.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(width: compact ? 92 : 112, alignment: .leading)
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

    // MARK: - Band 2 Right Column: Data Usage & Signal Quality

    private func dataUsageCard(fillHeight: Bool) -> some View {
        let today = data.isLive ? MetricFormatter.bytes(data.snapshot?.todayBytes) : nil
        let month = data.isLive ? MetricFormatter.bytes(data.snapshot?.monthBytes) : nil

        return LiquidCard(padding: 12, spacing: 8, fillHeight: fillHeight) {
            Text(L10n.t("流量统计", "Data Usage"))
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(LiquidTokens.ink)

            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 2.5) {
                    Text(L10n.t("今日流量", "Today"))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(LiquidTokens.inkTertiary)
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(today?.value ?? "—")
                            .font(.system(size: 18, weight: .bold).monospacedDigit())
                            .foregroundStyle(today == nil ? LiquidTokens.inkTertiary : LiquidTokens.ink)
                            .contentTransition(.numericText())
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        if let unit = today?.unit {
                            Text(unit)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(LiquidTokens.inkSecondary)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Rectangle()
                    .fill(LiquidTokens.border)
                    .frame(width: 0.75, height: 32)
                    .padding(.horizontal, 10)

                VStack(alignment: .leading, spacing: 2.5) {
                    Text(L10n.t("本月累计", "This Month"))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(LiquidTokens.inkTertiary)
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(month?.value ?? "—")
                            .font(.system(size: 18, weight: .bold).monospacedDigit())
                            .foregroundStyle(month == nil ? LiquidTokens.inkTertiary : LiquidTokens.ink)
                            .contentTransition(.numericText())
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        if let unit = month?.unit {
                            Text(unit)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(LiquidTokens.inkSecondary)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func signalQualityCard(fillBody: Bool) -> some View {
        let rsrpNum = MetricFormatter.number(data.radio.rsrp)
        let rsrpQuality = SignalQuality.rsrp(rsrpNum)
        let rsrpText = FieldFormat.dbm(data.radio.rsrp)
        let rsrqText = FieldFormat.db(data.radio.rsrq)
        let sinrText = FieldFormat.db(data.radio.sinr)
        let rssiText = FieldFormat.dbm(data.radio.rssi)

        return LiquidCard(padding: 0, spacing: 0, fillHeight: true) {
            HStack(spacing: 6) {
                Text(data.shouldShowCellularSummary
                     ? L10n.t("无线信号", "Signal Quality")
                     : L10n.t("上行链路", "Uplink Status"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(LiquidTokens.ink)
                Spacer()
                if data.shouldShowCellularSummary {
                    Button(action: onOpenCellular) {
                        HStack(spacing: 2.5) {
                            Text(L10n.t("蜂窝网络", "Cellular"))
                            Image(systemName: "chevron.right")
                                .font(.system(size: 8, weight: .bold))
                        }
                    }
                    .buttonStyle(LiquidButtonStyle(.ghost, size: .xs, pill: true))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            LiquidSeparator()

            if data.shouldShowCellularSummary {
                VStack(spacing: 0) {
                    Button(action: onOpenCellular) {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text("RSRP")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(LiquidTokens.inkTertiary)
                                Text(rsrpText ?? "—")
                                    .font(.system(size: 15, weight: .bold).monospacedDigit())
                                    .foregroundStyle(rsrpText == nil ? LiquidTokens.inkTertiary : LiquidTokens.ink)
                                Spacer(minLength: 4)
                                Text(qualityLabel(level: rsrpQuality.level, hasValue: rsrpText != nil))
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(rsrpText == nil ? LiquidTokens.inkTertiary : rsrpQuality.tint)
                            }
                            RFGaugeMeter(
                                fraction: rsrpText == nil ? 0 : SignalQuality.rsrpFraction(rsrpNum),
                                tint: rsrpQuality.tint,
                                height: 5.5
                            )
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, fillBody ? 6 : 9)
                        .frame(maxWidth: .infinity, minHeight: 44, maxHeight: fillBody ? .infinity : nil, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    LiquidSeparator()

                    HStack(spacing: 0) {
                        compactVitalCell(label: "RSRQ", value: rsrqText ?? "—", fillHeight: fillBody)
                        Rectangle()
                            .fill(LiquidTokens.border)
                            .frame(width: 0.75, height: fillBody ? nil : 26)
                            .padding(.vertical, fillBody ? 9 : 0)
                        compactVitalCell(label: "SINR", value: sinrText ?? "—", fillHeight: fillBody)
                        Rectangle()
                            .fill(LiquidTokens.border)
                            .frame(width: 0.75, height: fillBody ? nil : 26)
                            .padding(.vertical, fillBody ? 9 : 0)
                        compactVitalCell(label: "RSSI", value: rssiText ?? "—", fillHeight: fillBody)
                    }
                    .padding(.horizontal, 6)
                    .frame(maxWidth: .infinity, minHeight: 44, maxHeight: fillBody ? .infinity : nil)
                }
                .frame(maxWidth: .infinity, maxHeight: fillBody ? .infinity : nil)
            } else {
                HStack(spacing: 0) {
                    compactVitalCell(label: L10n.t("当前模式", "Mode"), value: data.isLive ? data.uplink.title : "—", fillHeight: fillBody)
                    Rectangle()
                        .fill(LiquidTokens.border)
                        .frame(width: 0.75, height: fillBody ? nil : 26)
                        .padding(.vertical, fillBody ? 10 : 0)
                    compactVitalCell(
                        label: L10n.t("以太网口", "Ethernet"),
                        value: data.isLive
                            ? (data.ethernetConnected ? L10n.t("已接入", "Connected") : L10n.t("未接入", "Unplugged"))
                            : "—",
                        fillHeight: fillBody
                    )
                }
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: 54, maxHeight: fillBody ? .infinity : nil)
            }
        }
    }

    private func compactVitalCell(label: String, value: String, fillHeight: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2.5) {
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(LiquidTokens.inkTertiary)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(value == "—" ? LiquidTokens.inkTertiary : LiquidTokens.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, fillHeight ? 4 : 8)
        .frame(maxWidth: .infinity, maxHeight: fillHeight ? .infinity : nil, alignment: .leading)
    }

    // MARK: - Band 3 Left: Recently Connected Devices (Ascending by Online Duration)

    private func clientsActivityCard(fillSlots: Bool) -> some View {
        let topClients = data.isLive ? Self.recentlyConnectedDevices(from: model.devices, limit: 5) : []
        let count5G = data.isLive ? model.devices.filter { $0.access == .wifi5G }.count : 0
        let count24G = data.isLive ? model.devices.filter { $0.access == .wifi24G }.count : 0
        let countWired = data.isLive ? model.devices.filter { $0.access == .wired }.count : 0

        return LiquidCard(padding: 0, spacing: 0, fillHeight: true) {
            HStack(spacing: 6) {
                Text(L10n.t("最新上线设备", "Recently Connected"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(LiquidTokens.ink)
                if data.isLive {
                    LiquidBadge("\(model.devices.count)", tone: .neutral, compact: true)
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
            .padding(.vertical, 9)

            LiquidSeparator()

            if topClients.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "laptopcomputer.and.iphone")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(LiquidTokens.inkTertiary)
                    Text(L10n.t("暂无在线终端设备", "No connected clients"))
                        .font(.system(size: 11.5))
                        .foregroundStyle(LiquidTokens.inkTertiary)
                }
                .frame(maxWidth: .infinity, minHeight: 150, maxHeight: fillSlots ? .infinity : nil)
            } else {
                // Access distribution stacked capsule bar + legend
                VStack(spacing: 6) {
                    GeometryReader { barGeo in
                        let segments: [(color: Color, count: Int)] = [
                            (LiquidTokens.signal, count5G),
                            (LiquidTokens.wavelength, count24G),
                            (LiquidTokens.inkSecondary.opacity(0.45), countWired)
                        ].filter { $0.count > 0 }
                        let gap: CGFloat = 2
                        let usable = max(0, barGeo.size.width - gap * CGFloat(max(0, segments.count - 1)))
                        let widths = Self.stackedBarWidths(counts: segments.map(\.count), totalWidth: usable, minSegmentWidth: 8)
                        HStack(spacing: gap) {
                            ForEach(Array(segments.enumerated()), id: \.offset) { idx, seg in
                                Capsule().fill(seg.color).frame(width: widths[idx])
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(height: 5.5)

                    HStack(spacing: 12) {
                        distributionLegend(color: LiquidTokens.signal, label: "5 GHz", count: count5G)
                        distributionLegend(color: LiquidTokens.wavelength, label: "2.4 GHz", count: count24G)
                        distributionLegend(color: LiquidTokens.inkSecondary.opacity(0.55), label: L10n.t("有线", "Wired"), count: countWired)
                        Spacer()
                    }
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 8)

                let slotCount = fillSlots ? max(3, topClients.count) : topClients.count
                VStack(spacing: 0) {
                    ForEach(0..<slotCount, id: \.self) { index in
                        if index < topClients.count {
                            LiquidSeparator()
                            recentClientRow(for: topClients[index], fillHeight: fillSlots)
                        } else {
                            Color.clear.frame(height: 0.75)
                            Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: fillSlots ? .infinity : nil)
            }
        }
    }

    private func recentClientRow(for device: ConnectedDevice, fillHeight: Bool) -> some View {
        let normalizedMAC = device.mac?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "-", with: ":")
            .uppercased()
        let isPinned = normalizedMAC.map { mac in
            model.reservations.contains { $0.mac == mac }
        } ?? false
        let style = DeviceRow.accessStyle(for: device.access)
        let onlineLabel = DeviceRow.onlineText(device.onlineSeconds)

        return Button(action: onOpenDevices) {
            HStack(spacing: 7) {
                HStack(spacing: 5) {
                    Text(device.name)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(LiquidTokens.ink)
                        .lineLimit(1)
                        .layoutPriority(1)
                    if isPinned {
                        LiquidBadge(L10n.t("固定", "Static"), tone: .signal, compact: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Text(onlineLabel ?? "—")
                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                    .foregroundStyle(onlineLabel == nil ? LiquidTokens.inkTertiary : LiquidTokens.inkSecondary)
                    .lineLimit(1)
                    .frame(width: 46, alignment: .trailing)

                Text(device.ip)
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(LiquidTokens.inkSecondary)
                    .lineLimit(1)
                    .frame(width: 92, alignment: .trailing)

                Text(DeviceRow.accessTitle(for: device.access))
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(style.foreground)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 2)
                    .frame(minWidth: 52)
                    .background(style.iconBackground, in: Capsule())
            }
            .padding(.horizontal, 13)
            .padding(.vertical, fillHeight ? 4 : 7)
            .frame(maxWidth: .infinity, minHeight: fillHeight ? 28 : nil, maxHeight: fillHeight ? .infinity : nil, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func distributionLegend(color: Color, label: String, count: Int) -> some View {
        HStack(spacing: 4.5) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text("\(label) \(count)")
                .font(.system(size: 10, weight: .medium).monospacedDigit())
                .foregroundStyle(LiquidTokens.inkSecondary)
        }
    }

    // MARK: - Band 3 Right: Recent SMS & Quick OTP Copy (3 Equal Vertical Slots)

    private func recentSMSCard(fillSlots: Bool) -> some View {
        let recentThreads = data.isLive ? Array(model.threads.prefix(3)) : []
        let unreadCount = data.isLive ? model.threads.reduce(0) { $0 + $1.unreadCount } : 0

        return LiquidCard(padding: 0, spacing: 0, fillHeight: true) {
            HStack(spacing: 6) {
                Text(L10n.t("最新短信", "Recent Messages"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(LiquidTokens.ink)
                if unreadCount > 0 {
                    LiquidBadge(L10n.t("\(unreadCount) 未读", "\(unreadCount) unread"), tone: .signal, compact: true)
                }
                Spacer()
                Button(action: onOpenSMS) {
                    HStack(spacing: 3) {
                        Text(L10n.t("全部短信", "All SMS"))
                        Image(systemName: "chevron.right").font(.system(size: 8.5, weight: .semibold))
                    }
                }
                .buttonStyle(LiquidButtonStyle(.ghost, size: .xs, pill: true))
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 9)

            LiquidSeparator()

            if recentThreads.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "message")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(LiquidTokens.inkTertiary)
                    Text(L10n.t("暂无短信记录", "No recent messages"))
                        .font(.system(size: 11.5))
                        .foregroundStyle(LiquidTokens.inkTertiary)
                }
                .frame(maxWidth: .infinity, minHeight: 150, maxHeight: fillSlots ? .infinity : nil)
            } else {
                let slotCount = fillSlots ? 3 : recentThreads.count
                VStack(spacing: 0) {
                    ForEach(0..<slotCount, id: \.self) { index in
                        if index < recentThreads.count {
                            recentSMSRow(for: recentThreads[index], fillHeight: fillSlots)
                        } else {
                            Color.clear
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }

                        if index < slotCount - 1 {
                            if index < recentThreads.count - 1 {
                                LiquidSeparator(leadingInset: 48, trailingInset: 10)
                            } else {
                                Color.clear.frame(height: 0.75)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: fillSlots ? .infinity : nil)
            }
        }
    }

    private func recentSMSRow(for thread: SMSThread, fillHeight: Bool) -> some View {
        let latest = thread.lastMessage
        let incomingBody = latest.flatMap { $0.isSent ? nil : $0.body }
        let otpCode = incomingBody.flatMap { OverviewOTPExtractor.extractCode(from: $0) }
        let hasUnread = thread.unreadCount > 0

        return HStack(alignment: .center, spacing: 9) {
            Button {
                model.selectedThreadID = thread.id
                model.smsRoute = .thread
                model.markThreadRead(thread)
                onOpenSMS()
            } label: {
                HStack(alignment: .center, spacing: 9) {
                    ZStack {
                        Circle()
                            .fill(hasUnread ? LiquidTokens.signalFill : LiquidTokens.well)
                            .frame(width: 28, height: 28)
                        Text(SMSFormatting.initial(of: thread.phone))
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(hasUnread ? LiquidTokens.signalInk : LiquidTokens.inkSecondary)
                    }

                    VStack(alignment: .leading, spacing: 3.5) {
                        HStack(spacing: 5) {
                            if hasUnread {
                                Circle()
                                    .fill(LiquidTokens.signal)
                                    .frame(width: 5.5, height: 5.5)
                            }
                            Text(thread.phone)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(LiquidTokens.ink)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Text(SMSFormatting.shortTime(latest?.date))
                                .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                                .foregroundStyle(LiquidTokens.inkTertiary)
                        }

                        Text(latest?.body ?? "")
                            .font(.system(size: 10.5))
                            .foregroundStyle(LiquidTokens.inkSecondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: fillHeight ? .infinity : nil, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if let otpCode {
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(otpCode, forType: .string)
                    notices?.show(L10n.t("已复制验证码 \(otpCode)", "Copied code \(otpCode)"), tone: .success)
                } label: {
                    HStack(spacing: 3.5) {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 9, weight: .semibold))
                        Text(otpCode)
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    }
                }
                .buttonStyle(LiquidButtonStyle(.primary, size: .xs, pill: true))
                .fixedSize()
                .help(L10n.t("一键复制验证码 \(otpCode)", "Copy verification code \(otpCode)"))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, fillHeight ? 6 : 8.5)
        .frame(maxWidth: .infinity, minHeight: fillHeight ? 54 : nil, maxHeight: fillHeight ? .infinity : nil, alignment: .leading)
    }

    // MARK: - Helpers

    /// Computes non-overflowing proportional widths for stacked bar segments while honoring `minSegmentWidth`.
    public static func stackedBarWidths(counts: [Int], totalWidth: CGFloat, minSegmentWidth: CGFloat = 8) -> [CGFloat] {
        guard !counts.isEmpty, totalWidth > 0 else { return Array(repeating: 0, count: counts.count) }
        let sum = max(1, counts.reduce(0, +))
        let floor = min(minSegmentWidth, totalWidth / CGFloat(counts.count))
        let remaining = max(0, totalWidth - floor * CGFloat(counts.count))
        return counts.map { count in
            floor + remaining * CGFloat(max(0, count)) / CGFloat(sum)
        }
    }

    private var verticalRule: some View {
        Rectangle()
            .fill(LiquidTokens.border)
            .frame(width: 0.75)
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

    private var registrationDotColor: Color {
        if !data.connected { return LiquidTokens.vermilion }
        if data.isLive { return LiquidTokens.statusPositiveDot }
        return LiquidTokens.ochreInk
    }

    private var registrationLabel: String {
        if !data.connected { return L10n.t("离线", "Offline") }
        if data.isLive { return L10n.t("在线", "Live") }
        return L10n.t("刷新中", "Refreshing")
    }
}

// MARK: - Isolated Live Dual-Series Traffic Hero Card

/// Observes `model.throughputHistory` and live bitrates inside a self-contained leaf view
/// so 3-second throughput updates re-render ONLY the traffic chart and live rate numbers.
private struct OverviewTrafficHeroCard: View {
    let model: ShellModel
    var chartHeight: CGFloat = 144
    var flexibleChart: Bool = false
    @State private var hoveredIndex: Int?
    @Environment(\.fhcpemLanguage) private var language

    var body: some View {
        let _ = language
        let data = model.data
        let samples = data.isLive ? model.throughputHistory : []
        let scrubbedSample: ThroughputSample? = {
            guard let hoveredIndex, samples.indices.contains(hoveredIndex) else { return nil }
            return samples[hoveredIndex]
        }()

        let dlBits = scrubbedSample?.downloadBps ?? data.snapshot?.downloadBps
        let ulBits = scrubbedSample?.uploadBps ?? data.snapshot?.uploadBps
        let dlFormatted = data.isLive ? MetricFormatter.bitRate(dlBits) : nil
        let ulFormatted = data.isLive ? MetricFormatter.bitRate(ulBits) : nil
        let dlPeak = samples.map(\.downloadBps).max().flatMap { MetricFormatter.bitRate($0) }
        let ulPeak = samples.map(\.uploadBps).max().flatMap { MetricFormatter.bitRate($0) }

        LiquidCard(padding: 13, spacing: 9, fillHeight: true) {
            // Card Header + Legend
            HStack(spacing: 8) {
                Text(L10n.t("实时网络流量", "Live Network Traffic"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(LiquidTokens.ink)

                if let hoveredIndex, samples.indices.contains(hoveredIndex) {
                    let secondsAgo = max(0, (samples.count - 1 - hoveredIndex) * ShellModel.throughputSampleIntervalSeconds)
                    LiquidBadge(
                        secondsAgo == 0
                            ? L10n.t("最新采样", "Latest")
                            : L10n.t("\(secondsAgo) 秒前", "\(secondsAgo)s ago"),
                        tone: .signal,
                        compact: true
                    )
                } else {
                    HStack(spacing: 4) {
                        LivePulseDot(
                            color: data.isLive ? LiquidTokens.statusPositiveDot : LiquidTokens.inkTertiary,
                            size: 5,
                            active: data.isLive
                        )
                        Text(data.isLive
                             ? L10n.t("实时 · \(ShellModel.throughputWindowSeconds)s / \(ShellModel.throughputSampleIntervalSeconds)s",
                                      "Live · \(ShellModel.throughputWindowSeconds)s / \(ShellModel.throughputSampleIntervalSeconds)s")
                             : L10n.t("离线", "Offline"))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(LiquidTokens.inkSecondary)
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(LiquidTokens.well.opacity(0.75), in: Capsule())
                }

                Spacer(minLength: 4)

                HStack(spacing: 10) {
                    legendChip(color: LiquidTokens.trafficDownload, label: L10n.t("下行", "DL"))
                    legendChip(color: LiquidTokens.trafficUpload, label: L10n.t("上行", "UL"))
                }
            }

            // Prominent Dual Live Rate Readouts
            HStack(alignment: .center, spacing: 0) {
                rateReadout(
                    symbol: "arrow.down",
                    title: L10n.t("下行速率", "Download"),
                    tint: LiquidTokens.trafficDownload,
                    formatted: dlFormatted,
                    peak: dlPeak
                )
                .frame(maxWidth: .infinity, alignment: .leading)

                Rectangle()
                    .fill(LiquidTokens.border)
                    .frame(width: 0.75, height: 38)
                    .padding(.horizontal, 14)

                rateReadout(
                    symbol: "arrow.up",
                    title: L10n.t("上行速率", "Upload"),
                    tint: LiquidTokens.trafficUpload,
                    formatted: ulFormatted,
                    peak: ulPeak
                )
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            // Interactive Dual-Series Canvas Chart (90s window, 3s refresh cadence)
            DualThroughputChart(
                samples: data.isLive ? samples : [],
                downloadColor: LiquidTokens.trafficDownload,
                uploadColor: LiquidTokens.trafficUpload,
                height: chartHeight,
                flexibleHeight: flexibleChart,
                maxSamples: ShellModel.maxThroughputSamples,
                windowSeconds: ShellModel.throughputWindowSeconds,
                hoveredIndex: $hoveredIndex
            )
        }
    }

    private func rateReadout(
        symbol: String,
        title: String,
        tint: Color,
        formatted: (value: String, unit: String)?,
        peak: (value: String, unit: String)?
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(LiquidTokens.inkSecondary)
                if let peak {
                    Spacer(minLength: 4)
                    Text(L10n.t("峰值 \(peak.value) \(peak.unit)", "Peak \(peak.value) \(peak.unit)"))
                        .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(LiquidTokens.inkTertiary)
                        .lineLimit(1)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(formatted?.value ?? "—")
                    .font(.system(size: 24, weight: .bold).monospacedDigit())
                    .foregroundStyle(formatted == nil ? LiquidTokens.inkTertiary : LiquidTokens.ink)
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                if let unit = formatted?.unit {
                    Text(unit)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(LiquidTokens.inkSecondary)
                }
            }
        }
    }

    private func legendChip(color: Color, label: String) -> some View {
        HStack(spacing: 4) {
            Capsule().fill(color).frame(width: 10, height: 3)
            Text(label)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(LiquidTokens.inkSecondary)
        }
    }
}
