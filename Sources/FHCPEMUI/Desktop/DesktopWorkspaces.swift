import SwiftUI
import AppKit
import FHCPECore

// MARK: - 1. Desktop Cellular & Radio Engineering Bench

public struct DesktopCellularView: View {
    private enum CellLockSelection: String, Hashable {
        case automatic
        case cellLock
    }

    @Bindable public var model: ShellModel
    @Environment(\.appNotices) private var notices
    @Environment(\.fhcpemLanguage) private var language

    @State private var selection: String?
    @State private var selectedLTEBands: Set<Int> = []
    @State private var selectedNRBands: Set<Int> = []
    @State private var cellEditorPresented = false
    @State private var editingCellIndex: Int?
    @State private var editingCellAct = 2
    @State private var editingCellARFCN = ""
    @State private var editingCellPCI = ""

    public init(model: ShellModel) { self.model = model }

    private var data: PageData { model.data }
    private var cells: [CellRecord] { data.isLive ? model.cells : [] }
    private var lockState: RadioLockState? { data.isLive ? model.radioLocks : nil }
    private var effectiveLockState: RadioLockState {
        if let lockState { return lockState }
        switch model.lockMode {
        case .automatic, .unknown:
            return RadioLockState(cells: data.snapshot?.lockedCells ?? [])
        case .cell:
            return RadioLockState(cellLockEnabled: true, cells: data.snapshot?.lockedCells ?? [])
        case .bands(let lte, let nr):
            return RadioLockState(bandLockEnabled: true, cells: data.snapshot?.lockedCells ?? [], lteBands: lte, nrBands: nr)
        }
    }
    private var hasConfirmedLockState: Bool { data.isLive && lockState != nil }
    private var canConfigureLocks: Bool {
        hasConfirmedLockState && !model.lockBusy && effectiveLockState.configurationBlockedReason == nil && !effectiveLockState.hasConflict
    }
    private var servingCell: CellRecord? { cells.first { $0.state == .serving } }
    private var selectedCell: CellRecord? {
        guard data.isLive, let selection else { return nil }
        return cells.first { $0.id == selection }
    }

    public var body: some View {
        let _ = language
        GeometryReader { geo in
            let compact = geo.size.width < 760
            let fitsFlat = !compact && geo.size.height >= 515

            if fitsFlat {
                VStack(spacing: 10) {
                    // Row 1 (Full Width): Unified Live RF Gauges & 6×2 3GPP Engineering Matrix
                    rfAndCarrierRibbon(compact: false)

                    // Row 2: Serving & Neighbor Cells | Cell Locking (expands cleanly so bottom edge aligns at exact 12pt)
                    HStack(alignment: .top, spacing: 10) {
                        cellsCard(scrollable: true)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        cellLockCard(scrollable: true)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .frame(maxHeight: .infinity)

                    // Row 3: Mobile Network & Antenna | Band Lock Matrix
                    HStack(alignment: .top, spacing: 10) {
                        MobileNetworkSection(
                            state: model.data.isLive ? model.mobileNetwork : nil,
                            busy: model.settingsBusy,
                            embeddedHeader: true,
                            fillHeight: true,
                            onSetAirplane: model.setAirplaneMode,
                            onSetCellular: model.setCellularData,
                            onSaveAntenna: model.saveAntenna
                        )
                        .frame(width: 268)

                        bandLockCard
                            .frame(maxWidth: .infinity)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 12)
                .padding(.top, 0)
                .padding(.bottom, 12)
                .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
            } else {
                ScrollView(.vertical) {
                    VStack(spacing: 10) {
                        rfAndCarrierRibbon(compact: compact)

                        if compact {
                            cellsCard(scrollable: false)
                            cellLockCard(scrollable: false)
                        } else {
                            HStack(alignment: .top, spacing: 10) {
                                cellsCard(scrollable: false)
                                    .frame(maxWidth: .infinity)
                                cellLockCard(scrollable: false)
                                    .frame(maxWidth: .infinity)
                            }
                            .fixedSize(horizontal: false, vertical: true)
                        }

                        if compact {
                            MobileNetworkSection(
                                state: model.data.isLive ? model.mobileNetwork : nil,
                                busy: model.settingsBusy,
                                embeddedHeader: true,
                                fillHeight: false,
                                onSetAirplane: model.setAirplaneMode,
                                onSetCellular: model.setCellularData,
                                onSaveAntenna: model.saveAntenna
                            )
                            bandLockCard
                        } else {
                            HStack(alignment: .top, spacing: 10) {
                                MobileNetworkSection(
                                    state: model.data.isLive ? model.mobileNetwork : nil,
                                    busy: model.settingsBusy,
                                    embeddedHeader: true,
                                    fillHeight: true,
                                    onSetAirplane: model.setAirplaneMode,
                                    onSetCellular: model.setCellularData,
                                    onSaveAntenna: model.saveAntenna
                                )
                                .frame(width: 268)

                                bandLockCard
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
        .onAppear { loadBandDrafts() }
        .onChange(of: lockState) { _, _ in loadBandDrafts() }
        .sheet(isPresented: $cellEditorPresented) { cellEditorSheet }
    }

    private func normalizedRF(_ raw: String?) -> String? {
        guard let v = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !v.isEmpty, v != "-", v != "—" else { return nil }
        return v
    }

    private func rfAndCarrierRibbon(compact: Bool) -> some View {
        let rsrpNum = MetricFormatter.number(data.radio.rsrp)
        let rsrqNum = MetricFormatter.number(data.radio.rsrq)
        let sinrNum = MetricFormatter.number(data.radio.sinr)
        let rssiNum = MetricFormatter.number(data.radio.rssi)
        let carriers = data.isLive ? (data.snapshot?.carriers ?? []) : []
        let primary = carriers.first { $0.role == .primary }

        let plmn = data.radio.plmn ?? data.snapshot?.plmn
        let operatorText: String? = {
            guard data.isLive, let plmn, !plmn.isEmpty, plmn != "—" else { return nil }
            return "\(CarrierMapper.displayName(for: plmn)) · \(plmn)"
        }()
        let modeBandText: String? = {
            guard data.isLive else { return nil }
            let primaryBand = primary?.band.map { RadioFormatting.uppercaseBand($0, tech: data.snapshot?.activeTech) }
                ?? (data.bandText == "—" ? nil : data.bandText)
            let techLabel: String? = {
                if data.isNR, let mode = data.snapshot?.nrMode, !mode.isEmpty {
                    return "\(data.network) \(mode)"
                }
                return data.network.isEmpty || data.network == "—" ? nil : data.network
            }()
            let parts = [techLabel, primaryBand].compactMap { $0 }
            return parts.isEmpty ? nil : parts.joined(separator: " · ")
        }()
        let caText: String? = {
            guard data.isLive else { return nil }
            return data.snapshot?.carrierAggregationLabel ?? L10n.t("单载波 PCC", "1CC PCC")
        }()
        let cqiQciText: String? = {
            let parts = [normalizedRF(data.radio.cqi), normalizedRF(data.radio.qci)]
            guard parts[0] != nil || parts[1] != nil else { return nil }
            return "\(parts[0] ?? "—") / \(parts[1] ?? "—")"
        }()
        let scsMimo: String? = {
            let parts = [normalizedRF(data.radio.scs), normalizedRF(data.radio.mimo)].compactMap { $0 }
            return parts.isEmpty ? nil : parts.joined(separator: " · ")
        }()

        return LiquidCard(padding: 0, spacing: 0) {
            // Top strip: 4 calibrated RF signal gauges with quality labels
            HStack(spacing: 0) {
                compactRFCell("RSRP", FieldFormat.dbm(data.radio.rsrp),
                              fraction: SignalQuality.rsrpFraction(rsrpNum),
                              quality: SignalQuality.rsrp(rsrpNum))
                rfVerticalRule
                compactRFCell("RSRQ", FieldFormat.db(data.radio.rsrq),
                              fraction: SignalQuality.rsrqFraction(rsrqNum),
                              quality: SignalQuality.rsrq(rsrqNum))
                rfVerticalRule
                compactRFCell("SINR", FieldFormat.db(data.radio.sinr),
                              fraction: SignalQuality.sinrFraction(sinrNum),
                              quality: SignalQuality.sinr(sinrNum))
                rfVerticalRule
                compactRFCell("RSSI", FieldFormat.dbm(data.radio.rssi),
                              fraction: SignalQuality.rssiFraction(rssiNum),
                              quality: SignalQuality.rssi(rssiNum))
            }
            .fixedSize(horizontal: false, vertical: true)

            LiquidSeparator()

            // Unified 12-cell 3GPP Engineering Parameter Matrix (6×2 wide, 3×4 compact)
            if compact {
                HStack(spacing: 0) {
                    rfMatrixCell(L10n.t("运营商", "Operator"), operatorText, mono: false)
                    rfVerticalRule
                    rfMatrixCell(L10n.t("制式 / 频段", "Mode / Band"), modeBandText, mono: true)
                    rfVerticalRule
                    rfMatrixCell(L10n.t("载波聚合", "Carrier"), caText, mono: false)
                }
                .fixedSize(horizontal: false, vertical: true)
                LiquidSeparator()
                HStack(spacing: 0) {
                    rfMatrixCell("TAC", data.radio.tac, mono: true)
                    rfVerticalRule
                    rfMatrixCell(data.isNR ? "NCI" : "Cell ID", data.radio.cell.map(FieldFormat.hex), mono: true)
                    rfVerticalRule
                    rfMatrixCell("PCI", data.radio.pci, mono: true)
                }
                .fixedSize(horizontal: false, vertical: true)
                LiquidSeparator()
                HStack(spacing: 0) {
                    rfMatrixCell(data.isNR ? "NR-ARFCN" : "EARFCN", data.radio.arfcn, mono: true)
                    rfVerticalRule
                    rfMatrixCell(L10n.t("发射功率", "TX Power"), FieldFormat.dbm(data.radio.power), mono: true)
                    rfVerticalRule
                    rfMatrixCell("CQI / QCI", cqiQciText, mono: true)
                }
                .fixedSize(horizontal: false, vertical: true)
                LiquidSeparator()
                HStack(spacing: 0) {
                    rfMatrixCell(L10n.t("上行签约", "UL AMBR"), RadioFormatting.formatAmbr(data.radio.ulAmbrKbps), mono: false)
                    rfVerticalRule
                    rfMatrixCell(L10n.t("下行签约", "DL AMBR"), RadioFormatting.formatAmbr(data.radio.dlAmbrKbps), mono: false)
                    rfVerticalRule
                    rfMatrixCell("SCS / MIMO", scsMimo, mono: true)
                }
                .fixedSize(horizontal: false, vertical: true)
            } else {
                HStack(spacing: 0) {
                    rfMatrixCell(L10n.t("运营商", "Operator"), operatorText, mono: false)
                    rfVerticalRule
                    rfMatrixCell(L10n.t("制式 / 频段", "Mode / Band"), modeBandText, mono: true)
                    rfVerticalRule
                    rfMatrixCell(L10n.t("载波聚合", "Carrier"), caText, mono: false)
                    rfVerticalRule
                    rfMatrixCell("TAC", data.radio.tac, mono: true)
                    rfVerticalRule
                    rfMatrixCell(data.isNR ? "NCI" : "Cell ID", data.radio.cell.map(FieldFormat.hex), mono: true)
                    rfVerticalRule
                    rfMatrixCell("PCI", data.radio.pci, mono: true)
                }
                .fixedSize(horizontal: false, vertical: true)

                LiquidSeparator()

                HStack(spacing: 0) {
                    rfMatrixCell(data.isNR ? "NR-ARFCN" : "EARFCN", data.radio.arfcn, mono: true)
                    rfVerticalRule
                    rfMatrixCell(L10n.t("发射功率", "TX Power"), FieldFormat.dbm(data.radio.power), mono: true)
                    rfVerticalRule
                    rfMatrixCell("CQI / QCI", cqiQciText, mono: true)
                    rfVerticalRule
                    rfMatrixCell(L10n.t("上行签约", "UL AMBR"), RadioFormatting.formatAmbr(data.radio.ulAmbrKbps), mono: false)
                    rfVerticalRule
                    rfMatrixCell(L10n.t("下行签约", "DL AMBR"), RadioFormatting.formatAmbr(data.radio.dlAmbrKbps), mono: false)
                    rfVerticalRule
                    rfMatrixCell("SCS / MIMO", scsMimo, mono: true)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var rfVerticalRule: some View {
        Rectangle().fill(LiquidTokens.border).frame(width: 0.75)
    }

    private func rfQualityLabel(level: Int, hasValue: Bool) -> String {
        guard hasValue else { return "—" }
        switch level {
        case 5: return L10n.t("极佳", "Excellent")
        case 4: return L10n.t("良好", "Good")
        case 3: return L10n.t("中等", "Fair")
        case 2: return L10n.t("偏弱", "Weak")
        default: return L10n.t("较差", "Poor")
        }
    }

    private func rfMatrixCell(_ label: String, _ value: String?, mono: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(LiquidTokens.inkTertiary)
                .lineLimit(1)
            Text(value ?? "—")
                .font(mono && value != nil
                      ? .system(size: 11, weight: .semibold, design: .monospaced)
                      : .system(size: 11, weight: .semibold).monospacedDigit())
                .foregroundStyle(value == nil ? LiquidTokens.inkTertiary : LiquidTokens.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .textSelection(.enabled)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func compactRFCell(_ label: String, _ value: String?, fraction: Double, quality: (level: Int, tint: Color)) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(label)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(LiquidTokens.inkSecondary)
                Spacer()
                Text(rfQualityLabel(level: quality.level, hasValue: value != nil))
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(value == nil ? LiquidTokens.inkTertiary : quality.tint)
            }
            Text(value ?? "—")
                .font(.system(size: 14.5, weight: .bold).monospacedDigit())
                .foregroundStyle(value == nil ? LiquidTokens.inkTertiary : LiquidTokens.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            RFGaugeMeter(fraction: value == nil ? 0 : fraction, tint: quality.tint, height: 3.5)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func cellsCard(scrollable: Bool) -> some View {
        LiquidCard(padding: 12, spacing: 7, fillHeight: true) {
            HStack {
                PanelHeading(L10n.t("服务小区与邻区列表", "Serving & Neighbor Cells"))
                LiquidBadge(data.isLive ? "\(cells.count)" : "—", tone: .neutral, compact: true)
                Spacer()
                Button(action: model.refreshCells) {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.clockwise")
                        Text(L10n.t("扫描邻区", "Scan Cells"))
                    }
                }
                .buttonStyle(LiquidButtonStyle(.glass, size: .xs, pill: true))
                .disabled(!data.isLive)
            }

            if !data.isLive || cells.isEmpty {
                LiquidEmptyState(
                    symbol: "antenna.radiowaves.left.and.right.slash",
                    title: data.isLive ? L10n.t("未返回可发现小区", "No Cells Reported") : L10n.t("暂无小区数据", "Offline"),
                    subtitle: data.isLive
                        ? L10n.t("点击扫描以读取当前服务小区和周边邻区。", "Click Scan Cells to query serving and neighbor towers.")
                        : nil
                )
                .frame(maxHeight: scrollable ? .infinity : nil)
            } else {
                VStack(spacing: 0) {
                    HStack(spacing: 5) {
                        Text(L10n.t("状态", "Role")).frame(width: 60, alignment: .leading)
                        Text(L10n.t("频段", "Band")).frame(width: 54, alignment: .leading)
                        Text("PCI").frame(width: 34, alignment: .leading)
                        Text("ARFCN").lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                        Text("RSRP").frame(width: 60, alignment: .trailing)
                        Text("SINR").frame(width: 42, alignment: .trailing)
                    }
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(LiquidTokens.inkTertiary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4.5)
                    LiquidSeparator()

                    if scrollable {
                        ScrollView(.vertical) {
                            cellsRowsList
                        }
                        .scrollIndicators(.automatic)
                        .frame(maxHeight: .infinity)
                    } else {
                        cellsRowsList
                    }
                }
                .frame(maxHeight: scrollable ? .infinity : nil, alignment: .top)
            }
        }
    }

    private var cellsRowsList: some View {
        VStack(spacing: 0) {
            ForEach(cells) { cell in
                let isSelected = selection == cell.id
                let isServing = cell.state == .serving
                let shape = RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                Button {
                    selection = isSelected ? nil : cell.id
                } label: {
                    HStack(spacing: 5) {
                        HStack(spacing: 4) {
                            StatusDot(isServing ? .accent : .neutral, size: 5)
                            Text(cell.state.title)
                                .font(.system(size: 10.5, weight: isServing ? .semibold : .regular))
                                .foregroundStyle(isServing ? LiquidTokens.ink : LiquidTokens.inkSecondary)
                                .lineLimit(1)
                        }
                        .frame(width: 60, alignment: .leading)

                        Text("\(cell.tech.title) \(RadioFormatting.uppercaseBand(cell.band, tech: cell.tech))")
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(LiquidTokens.ink)
                            .lineLimit(1)
                            .frame(width: 54, alignment: .leading)

                        Text(cell.pci)
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(LiquidTokens.ink)
                            .lineLimit(1)
                            .frame(width: 34, alignment: .leading)

                        Text(cell.channel ?? "—")
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(LiquidTokens.inkSecondary)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        Text(FieldFormat.dbm(cell.rsrp) ?? "—")
                            .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                            .foregroundStyle(SignalQuality.rsrp(MetricFormatter.number(cell.rsrp)).tint)
                            .lineLimit(1)
                            .frame(width: 60, alignment: .trailing)

                        Text(FieldFormat.db(cell.sinr) ?? "—")
                            .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                            .foregroundStyle(SignalQuality.sinr(MetricFormatter.number(cell.sinr)).tint)
                            .lineLimit(1)
                            .frame(width: 42, alignment: .trailing)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(isSelected ? LiquidTokens.signalFill : .clear, in: shape)
                    .overlay(shape.strokeBorder(isSelected ? LiquidTokens.signalBorder : .clear, lineWidth: 0.85))
                    .contentShape(shape)
                }
                .buttonStyle(.plain)
                if cell.id != cells.last?.id {
                    LiquidSeparator(leadingInset: 8, trailingInset: 8)
                }
            }
        }
    }

    private func cellLockCard(scrollable: Bool) -> some View {
        let target = selectedCell ?? servingCell
        let enabled = canConfigureLocks && target.map(RadioFormatting.isLockableCell) == true
        let lockedList = effectiveLockState.cells
        let hasConflict = lockState?.hasConflict == true
        let targetAlreadyLocked: Bool = {
            guard effectiveLockState.cellLockEnabled, let target,
                  let arfcn = target.channel.flatMap(Int.init), let pci = Int(target.pci) else { return false }
            let act = target.tech == .nr ? 2 : 1
            return lockedList.contains { $0.act == act && $0.arfcn == arfcn && $0.pci == pci }
        }()
        let activeSelection: CellLockSelection? = {
            if effectiveLockState.cellLockEnabled { return .cellLock }
            if effectiveLockState.bandLockEnabled { return nil }
            return .automatic
        }()
        let modePlaceholder: String = {
            guard hasConfirmedLockState else { return "—" }
            if effectiveLockState.bandLockEnabled { return L10n.t("已锁频段", "Band Locked") }
            return L10n.t("自动选网", "Auto")
        }()
        let lockOptions: [LiquidSelect<CellLockSelection?>.Option] = [
            .init(id: .automatic, title: L10n.t("自动选网", "Auto")),
            .init(id: .cellLock, title: L10n.t("启用锁小区", "Cell Lock"))
        ]

        return LiquidCard(padding: 12, spacing: 7, fillHeight: true) {
            // Merged Header: Title + Unified Selection Mode Dropdown (replaces separate badge + switch row)
            HStack(spacing: 8) {
                PanelHeading(L10n.t("小区锁定", "Cell Locking"))
                Spacer(minLength: 4)
                if hasConflict {
                    LiquidBadge(L10n.t("锁定冲突", "Conflict"), tone: .vermilion, compact: true)
                } else {
                    LiquidSelect(
                        options: lockOptions,
                        selection: .constant(activeSelection),
                        placeholder: modePlaceholder,
                        popoverWidth: 144,
                        height: 24,
                        highlightActive: effectiveLockState.cellLockEnabled
                    ) { next in
                        guard let next, canConfigureLocks else { return }
                        switch next {
                        case .automatic:
                            if effectiveLockState.bandLockEnabled {
                                model.disableLocks()
                            } else if effectiveLockState.cellLockEnabled {
                                model.setCellLockEnabled(false)
                            }
                        case .cellLock:
                            guard !lockedList.isEmpty else {
                                notices?.show(
                                    L10n.t("请先添加候选小区，或点击「锁定当前」直接锁定。",
                                           "Add a candidate cell first or click Lock Serving."),
                                    tone: .info
                                )
                                return
                            }
                            if !effectiveLockState.cellLockEnabled {
                                model.setCellLockEnabled(true)
                            }
                        }
                    }
                    .disabled(!canConfigureLocks)
                    .help(L10n.t("切换自动选网或启用候选小区锁定（与锁频段互斥）",
                                 "Switch between Auto and Cell Lock (mutually exclusive with Band Lock)"))
                }
            }

            LiquidSeparator()

            // Balanced Action Row: Candidate count + current/selected target + paired Lock & Add buttons
            HStack(spacing: 6) {
                Text(L10n.t("候选小区 (\(hasConfirmedLockState ? "\(lockedList.count)" : "—"))",
                            "Candidates (\(hasConfirmedLockState ? "\(lockedList.count)" : "—"))"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(LiquidTokens.inkSecondary)
                    .lineLimit(1)
                if let target {
                    Text("· \(RadioFormatting.uppercaseBand(target.band, tech: target.tech)) PCI \(target.pci)")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(LiquidTokens.inkTertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 4)
                if targetAlreadyLocked {
                    LiquidBadge(L10n.t("已锁定", "Locked"), tone: .signal, compact: true)
                } else {
                    Button(selectedCell == nil ? L10n.t("锁定当前", "Lock Serving") : L10n.t("锁定所选", "Lock Target")) {
                        model.applyLock(target)
                    }
                    .buttonStyle(LiquidButtonStyle(.primary, size: .xs, pill: true))
                    .disabled(!enabled)
                }
                Button { presentCellEditor(nil) } label: {
                    Label(L10n.t("添加", "Add"), systemImage: "plus")
                }
                .buttonStyle(LiquidButtonStyle(.secondary, size: .xs, pill: true))
                .disabled(!canConfigureLocks || lockedList.count >= 20)
            }

            // Structured Candidate List Inset Container (scrolls internally inside flat layout)
            Group {
                if lockedList.isEmpty {
                    Text(L10n.t("暂无候选小区，可点击「锁定当前」或从左侧点选基站后锁定。",
                                "No candidates yet. Click Lock Serving or select a cell on the left."))
                        .font(Theme.footnote)
                        .foregroundStyle(LiquidTokens.inkTertiary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 9)
                        .frame(maxWidth: .infinity, maxHeight: scrollable ? .infinity : nil, alignment: .topLeading)
                } else {
                    let listContent = VStack(spacing: 0) {
                        ForEach(lockedList) { item in
                            HStack(spacing: 8) {
                                LiquidBadge(item.techTitle, tone: .signal, compact: true)
                                Text("PCI \(item.pciDisplay) · ARFCN \(String(item.arfcn))")
                                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                                    .foregroundStyle(LiquidTokens.ink)
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                Button { presentCellEditor(item) } label: {
                                    Image(systemName: "pencil").font(.system(size: 10))
                                }
                                .buttonStyle(LiquidButtonStyle(.ghost, size: .iconSm, pill: true))
                                .disabled(!canConfigureLocks)

                                Button { model.deleteLockedCell(item) } label: {
                                    Image(systemName: "trash").font(.system(size: 10))
                                }
                                .buttonStyle(LiquidButtonStyle(.ghost, size: .iconSm, pill: true))
                                .disabled(!canConfigureLocks)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5.5)
                            if item.id != lockedList.last?.id {
                                LiquidSeparator(leadingInset: 9, trailingInset: 9)
                            }
                        }
                    }
                    if scrollable {
                        ScrollView(.vertical) {
                            listContent
                        }
                        .scrollIndicators(.automatic)
                        .frame(maxHeight: .infinity)
                    } else {
                        listContent
                    }
                }
            }
            .background(LiquidTokens.canvasOpaque, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(LiquidTokens.border, lineWidth: 0.75))

            if let reason = lockState?.configurationBlockedReason {
                LiquidAlert(.warning, message: reason)
            }
            if effectiveLockState.hasConflict {
                Button(L10n.t("全部关闭并修复", "Disable All & Fix")) {
                    model.disableLocks()
                }
                .buttonStyle(LiquidButtonStyle(.destructiveGlass, size: .xs, fullWidth: true, pill: true))
                .disabled(!data.isLive || model.lockBusy)
            }
        }
    }

    private var bandLockCard: some View {
        let valid = (!selectedLTEBands.isEmpty || !selectedNRBands.isEmpty) &&
            selectedLTEBands.isSubset(of: effectiveLockState.supportedLTEBands) &&
            selectedNRBands.isSubset(of: effectiveLockState.supportedNRBands)
        let bandsDirty = selectedLTEBands != Set(effectiveLockState.lteBands)
            || selectedNRBands != Set(effectiveLockState.nrBands)

        return LiquidCard(padding: 12, spacing: 7, fillHeight: true) {
            HStack(spacing: 6) {
                PanelHeading(L10n.t("频段锁定矩阵", "Band Lock Matrix"))
                Text(L10n.t("· 已选 \(selectedLTEBands.count) LTE / \(selectedNRBands.count) NR",
                            "· \(selectedLTEBands.count) LTE / \(selectedNRBands.count) NR"))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(LiquidTokens.inkTertiary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if !selectedLTEBands.isEmpty || !selectedNRBands.isEmpty {
                    Button(L10n.t("清空", "Clear")) {
                        selectedLTEBands.removeAll()
                        selectedNRBands.removeAll()
                    }
                    .buttonStyle(LiquidButtonStyle(.ghost, size: .xs, pill: true))
                    .disabled(!canConfigureLocks)
                }
                if effectiveLockState.bandLockEnabled && bandsDirty {
                    Button(L10n.t("保存更改", "Apply")) {
                        model.setBandLockEnabled(true, selectedLTEBands.sorted(), selectedNRBands.sorted())
                    }
                    .buttonStyle(LiquidButtonStyle(.primary, size: .xs, pill: true))
                    .disabled(!canConfigureLocks || !valid)
                } else if !effectiveLockState.bandLockEnabled && !valid {
                    Text(L10n.t("先点选频段", "Select bands"))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(LiquidTokens.inkTertiary)
                }
                if hasConfirmedLockState {
                    Toggle("", isOn: Binding(
                        get: { effectiveLockState.bandLockEnabled },
                        set: { model.setBandLockEnabled($0, selectedLTEBands.sorted(), selectedNRBands.sorted()) }
                    ))
                    .labelsHidden()
                    .toggleStyle(LiquidSwitchStyle())
                    .disabled(!canConfigureLocks || (!effectiveLockState.bandLockEnabled && !valid))
                    .help(effectiveLockState.bandLockEnabled
                          ? L10n.t("关闭锁频段并恢复自动选网", "Disable band lock")
                          : L10n.t("开启后将按已选频段锁定（与锁小区互斥）", "Enable band lock with selected bands"))
                }
            }

            LiquidSeparator()

            bandGrid("4G LTE", selection: $selectedLTEBands, prefix: "B",
                     supported: effectiveLockState.supportedLTEBands)
            bandGrid("5G NR", selection: $selectedNRBands, prefix: "N",
                     supported: effectiveLockState.supportedNRBands)
        }
    }

    private func bandGrid(_ label: String, selection: Binding<Set<Int>>, prefix: String,
                          supported: [Int]) -> some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        let columns = Array(repeating: GridItem(.flexible(), spacing: 5), count: 7)
        return VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(LiquidTokens.inkTertiary)
            LazyVGrid(columns: columns, spacing: 5) {
                ForEach(supported, id: \.self) { band in
                    let on = selection.wrappedValue.contains(band)
                    Button {
                        if on { selection.wrappedValue.remove(band) }
                        else { selection.wrappedValue.insert(band) }
                    } label: {
                        Text("\(prefix)\(band)")
                            .font(.system(size: 10, weight: on ? .bold : .medium, design: .monospaced))
                            .foregroundStyle(on ? LiquidTokens.signalForeground : LiquidTokens.ink)
                            .frame(maxWidth: .infinity)
                            .frame(height: 24)
                            .background(on ? LiquidTokens.signal : LiquidTokens.inputBackground, in: shape)
                            .overlay(shape.strokeBorder(on ? LiquidTokens.signal : LiquidTokens.border, lineWidth: 0.85))
                    }
                    .buttonStyle(.plain)
                    .disabled(!canConfigureLocks)
                }
            }
        }
    }

    private func loadBandDrafts() {
        guard hasConfirmedLockState else {
            selectedLTEBands = []
            selectedNRBands = []
            return
        }
        selectedLTEBands = Set(effectiveLockState.lteBands)
        selectedNRBands = Set(effectiveLockState.nrBands)
    }

    private func presentCellEditor(_ item: LockedCell?) {
        editingCellIndex = item?.index
        if let item {
            editingCellAct = item.act
            editingCellARFCN = String(item.arfcn)
            editingCellPCI = item.pciWireValue
        } else if let target = selectedCell ?? servingCell, RadioFormatting.isLockableCell(target) {
            editingCellAct = target.tech == .lte ? 1 : 2
            editingCellARFCN = target.channel ?? ""
            editingCellPCI = target.pci
        } else {
            editingCellAct = 2; editingCellARFCN = ""; editingCellPCI = ""
        }
        cellEditorPresented = true
    }

    private var cellEditorValue: LockedCell? {
        let rawARFCN = editingCellARFCN.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawPCI = editingCellPCI.trimmingCharacters(in: .whitespacesAndNewlines)
        let pci = rawPCI.isEmpty ? nil : Int(rawPCI)
        guard rawPCI.isEmpty || pci != nil,
              let arfcn = Int(rawARFCN), (0...875000).contains(arfcn),
              pci.map({ (0...2000).contains($0) }) ?? true else { return nil }
        return LockedCell(index: editingCellIndex ?? 0, act: editingCellAct, arfcn: arfcn, pci: pci)
    }

    private var cellEditorError: String? {
        let rawARFCN = editingCellARFCN.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawPCI = editingCellPCI.trimmingCharacters(in: .whitespacesAndNewlines)
        if !rawARFCN.isEmpty {
            guard let arfcn = Int(rawARFCN), (0...875000).contains(arfcn) else {
                return L10n.t("频点 ARFCN 须为 0–875000 之间的整数。", "ARFCN must be an integer between 0 and 875000.")
            }
        }
        if !rawPCI.isEmpty {
            guard let pci = Int(rawPCI), (0...2000).contains(pci) else {
                return L10n.t("PCI 须留空或为 0–2000 之间的整数。", "PCI must be blank or an integer between 0 and 2000.")
            }
        }
        return nil
    }

    private var cellEditorSheet: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(editingCellIndex == nil ? L10n.t("添加候选小区", "Add Lock Candidate") : L10n.t("编辑候选小区", "Edit Lock Candidate"))
                .font(.system(size: 14.5, weight: .semibold))
                .foregroundStyle(LiquidTokens.ink)
            LiquidSegmentedControl(items: [.init(id: 1, title: "4G LTE"), .init(id: 2, title: "5G NR")], selection: $editingCellAct)
            VStack(alignment: .leading, spacing: 5) {
                Text(L10n.t("频点 ARFCN", "ARFCN")).font(Theme.label).foregroundStyle(LiquidTokens.inkSecondary)
                LiquidInput("0–875000", text: $editingCellARFCN, monospaced: true)
                Text(L10n.t("PCI（可选）", "PCI (optional)")).font(Theme.label).foregroundStyle(LiquidTokens.inkSecondary).padding(.top, 4)
                LiquidInput(L10n.t("留空或 0–2000", "Blank or 0–2000"), text: $editingCellPCI, monospaced: true)
            }
            if let error = cellEditorError {
                LiquidAlert(.destructive, message: error)
            }
            HStack {
                Spacer()
                Button(L10n.t("取消", "Cancel")) { cellEditorPresented = false }
                    .buttonStyle(LiquidButtonStyle(.glass, size: .sm, pill: true))
                    .keyboardShortcut(.cancelAction)
                Button(L10n.t("保存", "Save")) {
                    guard let value = cellEditorValue else { return }
                    if editingCellIndex == nil { model.addLockedCell(value) }
                    else { model.updateLockedCell(value) }
                    cellEditorPresented = false
                }
                .buttonStyle(LiquidButtonStyle(.primary, size: .sm, pill: true))
                .keyboardShortcut(.defaultAction)
                .disabled(cellEditorValue == nil || !canConfigureLocks)
            }
        }
        .padding(16)
        .frame(width: 340)
        .background(LiquidTokens.cardProminent)
    }
}

// MARK: - 2. Desktop Devices Master + Inspector

public struct DesktopDevicesView: View {
    public enum SortColumn { case name, ip, link, online }

    @Bindable public var model: ShellModel
    @State private var selectedDeviceID: String?
    @State private var sortColumn: SortColumn?
    @State private var sortAscending = true
    @State private var inspectorVisible = true
    @State private var editingDevice: ConnectedDevice?
    @State private var removingReservation = false
    @Environment(\.appNotices) private var notices
    @Environment(\.fhcpemLanguage) private var language

    public init(model: ShellModel) { self.model = model }

    public static func sortDevices(
        _ devices: [ConnectedDevice],
        by column: SortColumn,
        ascending: Bool
    ) -> [ConnectedDevice] {
        devices.sorted { lhs, rhs in
            let order: ComparisonResult
            switch column {
            case .name:
                order = lhs.name.localizedStandardCompare(rhs.name)
            case .ip:
                order = lhs.ip.localizedStandardCompare(rhs.ip)
            case .link:
                order = DeviceRow.accessTitle(for: lhs.access)
                    .localizedStandardCompare(DeviceRow.accessTitle(for: rhs.access))
            case .online:
                let lSec = lhs.onlineSeconds.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
                let rSec = rhs.onlineSeconds.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
                switch (lSec, rSec) {
                case let (l?, r?) where l != r:
                    return ascending ? (l < r) : (l > r)
                case (_?, nil):
                    return true
                case (nil, _?):
                    return false
                default:
                    order = .orderedSame
                }
            }
            if order != .orderedSame {
                return ascending ? (order == .orderedAscending) : (order == .orderedDescending)
            }
            let nameTie = lhs.name.localizedStandardCompare(rhs.name)
            if nameTie != .orderedSame { return nameTie == .orderedAscending }
            return lhs.id < rhs.id
        }
    }

    private var filtered: [ConnectedDevice] {
        guard model.data.isLive else { return [] }
        let q = model.searchQuery.trimmingCharacters(in: .whitespaces)
        let matches = model.devices.filter { device in
            guard model.accessFilter.matches(device) else { return false }
            guard !q.isEmpty else { return true }
            return device.name.localizedCaseInsensitiveContains(q)
                || device.ip.localizedCaseInsensitiveContains(q)
                || (device.mac?.localizedCaseInsensitiveContains(q) ?? false)
                || (device.hostname?.localizedCaseInsensitiveContains(q) ?? false)
        }
        guard let sortColumn else { return matches }
        return Self.sortDevices(matches, by: sortColumn, ascending: sortAscending)
    }

    private func toggleSort(_ column: SortColumn) {
        if sortColumn == column {
            sortAscending.toggle()
        } else {
            sortColumn = column
            sortAscending = column != .online
        }
    }

    public var body: some View {
        let _ = language
        let filteredDevices = filtered
        let currentSelected = filteredDevices.first { $0.id == selectedDeviceID } ?? filteredDevices.first
        GeometryReader { geo in
            let showInspector = inspectorVisible && model.data.isLive
            let inspectorWidth: CGFloat = geo.size.width < 760 ? 236 : 272
            let tableWidth = geo.size.width - 24 - (showInspector ? inspectorWidth + 12 : 0)
            let compactTable = tableWidth < 460

            VStack(spacing: 10) {
                // Filter & Search bar
                HStack(spacing: 8) {
                    LiquidInput(
                        L10n.t("搜索设备名称、IP 或 MAC…", "Search device name, IP, or MAC…"),
                        text: $model.searchQuery,
                        leadingSymbol: "magnifyingglass",
                        height: 30,
                        pill: true,
                        clearable: true
                    )
                    .frame(minWidth: 160, maxWidth: 280)

                    LiquidSegmentedControl(
                        items: DeviceAccessFilter.allCases.map { filter in
                            let count = model.data.isLive ? model.devices.filter(filter.matches).count : 0
                            return .init(id: filter, title: model.data.isLive ? "\(filter.title) (\(count))" : filter.title)
                        },
                        selection: $model.accessFilter,
                        height: 30
                    )
                    .frame(maxWidth: 420)

                    Spacer(minLength: 4)

                    if model.data.isLive {
                        Button {
                            withAnimation(Theme.snap) { inspectorVisible.toggle() }
                        } label: {
                            Image(systemName: "sidebar.right")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .buttonStyle(LiquidButtonStyle(.glass, size: .icon, pill: true))
                        .help(inspectorVisible ? L10n.t("隐藏设备详情", "Hide Details") : L10n.t("显示设备详情", "Show Details"))
                        .accessibilityLabel(inspectorVisible ? L10n.t("隐藏设备详情", "Hide Details") : L10n.t("显示设备详情", "Show Details"))
                    }
                }
                .padding(.horizontal, 12)

                // Master Single-Line List + Right Device Details Panel
                if !model.data.isLive {
                    LiquidEmptyState(
                        symbol: "wifi.slash",
                        title: L10n.t("设备已断开连接", "Device Disconnected"),
                        subtitle: L10n.t("连接路由器后可查看在线终端并配置固定 IP。", "Connect to your CPE to view clients and manage DHCP reservations."),
                        actionTitle: L10n.t("重新读取", "Reload"),
                        onAction: model.refreshNow
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    HStack(alignment: .top, spacing: 12) {
                        // Single-Line Client Table Card
                        LiquidCard(padding: 0, spacing: 0, fillHeight: true) {
                            HStack(spacing: 8) {
                                sortHeader(L10n.t("终端设备", "Device"), column: .name, alignment: .leading)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                sortHeader(L10n.t("IP 地址", "IP Address"), column: .ip, alignment: .leading)
                                    .frame(width: 112, alignment: .leading)
                                sortHeader(L10n.t("接入", "Link"), column: .link, alignment: .center)
                                    .frame(width: 72, alignment: .center)
                                if !compactTable {
                                    sortHeader(L10n.t("在线时长", "Online"), column: .online, alignment: .trailing)
                                        .frame(width: 58, alignment: .trailing)
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)

                            LiquidSeparator()

                            if filteredDevices.isEmpty {
                                LiquidEmptyState(
                                    symbol: "magnifyingglass",
                                    title: L10n.t("没有匹配的设备", "No Matching Devices"),
                                    subtitle: L10n.t("尝试调整搜索关键词或接入类型筛选。", "Try another query or connection filter."),
                                    actionTitle: (!model.searchQuery.isEmpty || model.accessFilter != .all)
                                        ? L10n.t("清除筛选", "Clear Filters") : nil,
                                    onAction: {
                                        model.searchQuery = ""
                                        model.accessFilter = .all
                                    }
                                )
                            } else {
                                ScrollView(.vertical) {
                                    LazyVStack(spacing: 0) {
                                        ForEach(filteredDevices) { device in
                                            DesktopDeviceRowHoverWrapper(
                                                isSelected: currentSelected?.id == device.id
                                            ) { isHovering in
                                                desktopDeviceRowContent(device, compactTable: compactTable,
                                                                        isSelected: currentSelected?.id == device.id,
                                                                        isHovering: isHovering)
                                            }
                                            if device.id != filteredDevices.last?.id {
                                                LiquidSeparator(leadingInset: 10, trailingInset: 10)
                                            }
                                        }
                                    }
                                    .padding(6)
                                }
                                .scrollIndicators(.automatic)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                        // Right Device Details & Static IP Pane
                        if showInspector {
                            deviceInspector(for: currentSelected)
                                .frame(width: inspectorWidth)
                                .frame(maxHeight: .infinity)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
                }
            }
        }
        .sheet(item: $editingDevice) { device in
            DHCPReservationEditor(
                device: device,
                existingReservation: reservation(for: device),
                isLive: model.data.isLive,
                onSave: model.reserveIP
            )
        }
    }

    private func sortHeader(_ title: String, column: SortColumn, alignment: Alignment) -> some View {
        Button { toggleSort(column) } label: {
            HStack(spacing: 3) {
                if alignment == .trailing, sortColumn == column {
                    Image(systemName: sortAscending ? "chevron.up" : "chevron.down")
                        .font(.system(size: 8, weight: .bold))
                }
                Text(title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .lineLimit(1)
                if alignment != .trailing, sortColumn == column {
                    Image(systemName: sortAscending ? "chevron.up" : "chevron.down")
                        .font(.system(size: 8, weight: .bold))
                }
            }
            .foregroundStyle(sortColumn == column ? LiquidTokens.signalInk : LiquidTokens.inkTertiary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Strictly single-line client list row with zero icons; full details open in the right pane.
    private func desktopDeviceRowContent(_ device: ConnectedDevice, compactTable: Bool,
                                         isSelected: Bool, isHovering: Bool) -> some View {
        let reserved = reservation(for: device) != nil
        let style = DeviceRow.accessStyle(for: device.access)
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)

        return Button {
            selectedDeviceID = device.id
            if !inspectorVisible { inspectorVisible = true }
        } label: {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Text(device.name)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(LiquidTokens.ink)
                        .lineLimit(1)
                        .layoutPriority(1)
                    if reserved {
                        LiquidBadge(L10n.t("固定", "Static"), tone: .signal, compact: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Text(device.ip)
                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(LiquidTokens.inkSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .frame(width: 112, alignment: .leading)

                LiquidBadge(DeviceRow.accessTitle(for: device.access), tone: style.badgeTone, compact: true)
                    .frame(width: 72, alignment: .center)

                if !compactTable {
                    Text(DeviceRow.onlineText(device.onlineSeconds) ?? "—")
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(LiquidTokens.inkSecondary)
                        .lineLimit(1)
                        .frame(width: 58, alignment: .trailing)
                }
            }
            .padding(.horizontal, 9)
            .frame(height: 36)
            .background(isSelected ? LiquidTokens.signalFill : (isHovering ? LiquidTokens.cardHover : .clear), in: shape)
            .overlay(shape.strokeBorder(isSelected ? LiquidTokens.signalBorder : .clear, lineWidth: 0.75))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .contextMenu {
            let trimmedIP = device.ip.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedIP.isEmpty && trimmedIP != "—" {
                Button(L10n.t("复制 IP 地址", "Copy IP Address")) {
                    copyText(trimmedIP)
                }
            }
            if let mac = device.mac?.trimmingCharacters(in: .whitespacesAndNewlines), !mac.isEmpty {
                Button(L10n.t("复制 MAC 地址", "Copy MAC Address")) {
                    copyText(mac.uppercased())
                }
                if model.reserveIP != nil {
                    Divider()
                    Button(reserved ? L10n.t("修改固定 IP…", "Edit Static IP…") : L10n.t("设置固定 IP…", "Assign Static IP…")) {
                        editingDevice = device
                    }
                }
                if reserved && model.removeReservation != nil {
                    Button(L10n.t("取消固定 IP", "Remove Static IP"), role: .destructive) {
                        removeReservation(device)
                    }
                    .disabled(removingReservation)
                }
            }
        }
    }

    @ViewBuilder private func deviceInspector(for device: ConnectedDevice?) -> some View {
        if let device {
            let style = DeviceRow.accessStyle(for: device.access)
            let existing = reservation(for: device)
            let normalizedMAC = device.mac?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let hostname = device.hostname?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let deviceType = device.deviceType?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let canReserve = model.reserveIP != nil && !normalizedMAC.isEmpty

            LiquidCard(padding: 0, spacing: 0, fillHeight: true) {
                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: 12) {
                        // Header: Title + Access / Static IP badges (no icons)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(device.name)
                                .font(.system(size: 14.5, weight: .bold))
                                .foregroundStyle(LiquidTokens.ink)
                                .lineLimit(2)
                                .textSelection(.enabled)
                            HStack(spacing: 6) {
                                LiquidBadge(DeviceRow.accessTitle(for: device.access), tone: style.badgeTone, compact: true)
                                if existing != nil {
                                    LiquidBadge(L10n.t("固定 IP", "Static IP"), tone: .signal, compact: true)
                                } else {
                                    LiquidBadge(L10n.t("动态 DHCP", "Dynamic DHCP"), tone: .neutral, compact: true)
                                }
                            }
                        }

                        LiquidSeparator()

                        // Complete Device Metadata Details
                        VStack(alignment: .leading, spacing: 6) {
                            Text(L10n.t("设备详细信息", "Device Details"))
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(LiquidTokens.inkTertiary)

                            VStack(spacing: 0) {
                                let trimmedIP = device.ip.trimmingCharacters(in: .whitespacesAndNewlines)
                                inspectorRow(L10n.t("IP 地址", "IP Address"),
                                             trimmedIP.isEmpty ? "—" : trimmedIP,
                                             mono: true,
                                             copyable: !trimmedIP.isEmpty && trimmedIP != "—")
                                LiquidSeparator(leadingInset: 8, trailingInset: 8)
                                inspectorRow(L10n.t("MAC 地址", "MAC Address"),
                                             normalizedMAC.isEmpty ? "—" : normalizedMAC.uppercased(),
                                             mono: true,
                                             copyable: !normalizedMAC.isEmpty)
                                LiquidSeparator(leadingInset: 8, trailingInset: 8)
                                inspectorRow(L10n.t("主机名", "Hostname"),
                                             hostname.isEmpty ? "—" : hostname,
                                             mono: !hostname.isEmpty,
                                             copyable: !hostname.isEmpty)
                                LiquidSeparator(leadingInset: 8, trailingInset: 8)
                                inspectorRow(L10n.t("接入方式", "Connection"), detailedAccessTitle(for: device.access))
                                LiquidSeparator(leadingInset: 8, trailingInset: 8)
                                inspectorRow(L10n.t("在线时长", "Online Time"), DeviceRow.onlineText(device.onlineSeconds) ?? "—")
                                if !deviceType.isEmpty {
                                    LiquidSeparator(leadingInset: 8, trailingInset: 8)
                                    inspectorRow(L10n.t("上报类型", "Reported Type"), deviceType)
                                }
                                LiquidSeparator(leadingInset: 8, trailingInset: 8)
                                inspectorRow(L10n.t("DHCP 绑定", "DHCP Binding"),
                                             existing?.ip ?? L10n.t("未绑定（动态）", "Dynamic"),
                                             mono: existing != nil)
                            }
                            .background(LiquidTokens.canvasOpaque, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(LiquidTokens.border, lineWidth: 0.75))
                        }

                        // Quick Copy Actions
                        HStack(spacing: 6) {
                            Button { copyText(device.ip) } label: {
                                Label(L10n.t("复制 IP", "Copy IP"), systemImage: "doc.on.doc")
                            }
                            .buttonStyle(LiquidButtonStyle(.secondary, size: .xs, fullWidth: true, pill: true))
                            .disabled(device.ip.isEmpty || device.ip == "—")

                            Button { copyText(normalizedMAC.uppercased()) } label: {
                                Label(L10n.t("复制 MAC", "Copy MAC"), systemImage: "doc.on.doc")
                            }
                            .buttonStyle(LiquidButtonStyle(.secondary, size: .xs, fullWidth: true, pill: true))
                            .disabled(normalizedMAC.isEmpty)
                        }

                        LiquidSeparator()

                        // Static IP Management Actions
                        VStack(spacing: 6) {
                            Button(existing == nil ? L10n.t("设为固定 IP…", "Assign Static IP…") : L10n.t("修改固定 IP…", "Edit Static IP…")) {
                                editingDevice = device
                            }
                            .buttonStyle(LiquidButtonStyle(.primary, size: .sm, fullWidth: true, pill: true))
                            .disabled(!canReserve)

                            if existing != nil {
                                Button(L10n.t("取消固定 IP", "Remove Static IP")) {
                                    removeReservation(device)
                                }
                                .buttonStyle(LiquidButtonStyle(.destructiveGlass, size: .sm, fullWidth: true, pill: true))
                                .disabled(removingReservation || model.removeReservation == nil)
                            }
                        }
                    }
                    .padding(14)
                }
                .scrollIndicators(.automatic)
            }
        } else {
            LiquidCard(padding: 16, spacing: 8, fillHeight: true) {
                LiquidEmptyState(
                    symbol: "sidebar.right",
                    title: L10n.t("选择设备查看详情", "Select a Device"),
                    subtitle: L10n.t("点击左侧任意终端查看 MAC、主机名、连接状态或配置固定 IP。", "Click a client on the left to inspect its MAC, hostname, connection details, or assign a static IP.")
                )
            }
        }
    }

    private func detailedAccessTitle(for access: AccessKind) -> String {
        switch access {
        case .wifi5G: L10n.t("5 GHz Wi-Fi", "5 GHz Wi-Fi")
        case .wifi24G: L10n.t("2.4 GHz Wi-Fi", "2.4 GHz Wi-Fi")
        case .wired: L10n.t("有线以太网", "Wired Ethernet")
        case .unknown: access.title
        }
    }

    private func copyText(_ value: String) {
        guard !value.isEmpty, value != "—" else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        notices?.show(L10n.t("已复制 \(value)", "Copied \(value)"), tone: .info)
    }

    private func inspectorRow(_ label: String, _ value: String, mono: Bool = false, copyable: Bool = false) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(LiquidTokens.inkSecondary)
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(value)
                .font(mono ? .system(size: 10.5, weight: .semibold, design: .monospaced)
                           : .system(size: 10.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(value == "—" ? LiquidTokens.inkTertiary : LiquidTokens.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.78)
                .textSelection(.enabled)
            if copyable {
                Button { copyText(value) } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 9.5))
                        .foregroundStyle(LiquidTokens.inkTertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.t("复制 \(label)", "Copy \(label)"))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    private func reservation(for device: ConnectedDevice) -> DHCPReservation? {
        guard let mac = device.mac else { return nil }
        let normalized = mac.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "-", with: ":").uppercased()
        return model.reservations.first { $0.mac == normalized }
    }

    private func removeReservation(_ device: ConnectedDevice) {
        guard model.data.isLive, !removingReservation, let onRemove = model.removeReservation else { return }
        removingReservation = true
        Task { @MainActor in
            defer { removingReservation = false }
            do {
                try await onRemove(device)
            } catch {
                guard !(error is CancellationError), error as? CPEError != .authentication else { return }
                notices?.show(error.localizedDescription, tone: .error)
            }
        }
    }
}

private struct DesktopDeviceRowHoverWrapper<Content: View>: View {
    let isSelected: Bool
    @ViewBuilder let content: (Bool) -> Content
    @State private var hovering = false

    var body: some View {
        content(hovering)
            .onHover { hovering = $0 }
    }
}

// MARK: - 3. Desktop Unified Router & Network Workspace (Merged Controls + DDNS + Port Forwarding + DHCP)

public struct DesktopRouterNetworkView: View {
    @Bindable public var model: ShellModel
    @Environment(\.fhcpemLanguage) private var language

    @State private var showDisabledWiFi = false
    @State private var draftTime = "04:30"
    @State private var draftWeekday = "Everyday"
    @State private var lastSyncedTime = "04:30"
    @State private var lastSyncedWeekday = "Everyday"
    @State private var pendingUplink: UplinkTarget?
    @State private var confirmReboot = false
    @State private var deletingDDNS: DDNSEntry?
    @State private var deletingPort: PortMappingEntry?

    public init(model: ShellModel) { self.model = model }

    private var settings: DeviceSettings? { model.data.isLive ? model.settings : nil }
    private var busy: Bool { model.settingsBusy }
    private var advancedBusy: Bool { model.advancedBusy || model.advancedSaving }
    private var canWriteAdvanced: Bool { model.data.isLive && !advancedBusy }
    private var enabledWiFi: [WiFiNetwork] { (settings?.wifi ?? []).filter(\.enabled) }

    public var body: some View {
        let _ = language
        Group {
            if model.data.isLive {
                GeometryReader { geo in
                    let compact = geo.size.width < 760
                    let fitsFlat = !compact && geo.size.height >= 490

                    if fitsFlat {
                        VStack(spacing: 10) {
                            // Row 1 (Full Width): Unified Uplink Mode + WAN Interface Ribbon
                            uplinkAndWANRibbon(compact: false)

                            // Row 2: Wi-Fi Broadcasts | Hardware, Thermal & Reboot
                            HStack(alignment: .top, spacing: 10) {
                                wifiCard
                                    .frame(maxWidth: .infinity)
                                hardwareAndRebootCard
                                    .frame(maxWidth: .infinity)
                            }
                            .fixedSize(horizontal: false, vertical: true)

                            // Row 3: Dynamic DNS | Port Forwarding — expands cleanly down to exact 12pt bottom edge
                            HStack(alignment: .top, spacing: 10) {
                                ddnsColumn(scrollable: true)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                portMappingColumn(scrollable: true)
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
                                uplinkAndWANRibbon(compact: compact)

                                if compact {
                                    wifiCard
                                    hardwareAndRebootCard
                                } else {
                                    HStack(alignment: .top, spacing: 10) {
                                        wifiCard
                                            .frame(maxWidth: .infinity)
                                        hardwareAndRebootCard
                                            .frame(maxWidth: .infinity)
                                    }
                                    .fixedSize(horizontal: false, vertical: true)
                                }

                                if compact {
                                    ddnsColumn(scrollable: false)
                                    portMappingColumn(scrollable: false)
                                } else {
                                    HStack(alignment: .top, spacing: 10) {
                                        ddnsColumn(scrollable: false)
                                            .frame(maxWidth: .infinity)
                                        portMappingColumn(scrollable: false)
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
            } else if model.rebooting {
                VStack(spacing: 12) {
                    ProgressView().controlSize(.regular)
                    Text(L10n.t("正在重启路由器，等待自动重新连接…", "Rebooting router, waiting to reconnect…"))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(LiquidTokens.inkSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                LiquidEmptyState(
                    symbol: "wifi.slash",
                    title: L10n.t("设备已断开连接", "Device Disconnected"),
                    subtitle: L10n.t("连接路由器后可管理上行模式、Wi-Fi、硬件散热与 DDNS / 端口映射。",
                                     "Connect to your CPE to manage uplink, Wi-Fi, hardware, DDNS, and port rules.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onAppear { syncDraft(force: true) }
        .onChange(of: settings) { oldSettings, newSettings in
            syncDraft(force: oldSettings == nil && newSettings != nil)
        }
        .sheet(isPresented: $model.ddnsEditorPresented, onDismiss: model.dismissDDNSEditor) {
            let editorWANs = model.editingDDNS == nil ? model.availableDDNSWANs : model.wanConnections
            let input = model.ddnsDraft.input(wans: editorWANs)
            let err = input == nil
                ? L10n.t("请填写完整配置并选择可用 WAN。", "Complete all required fields and select a WAN.")
                : (model.ddnsDraft.validationError ?? input?.validationError)
            DDNSForm(
                draft: $model.ddnsDraft,
                wans: editorWANs,
                editing: model.editingDDNS != nil,
                locked: advancedBusy,
                saving: model.advancedSaving,
                error: err,
                canSave: canWriteAdvanced && err == nil,
                onCancel: model.dismissDDNSEditor,
                onSave: {
                    guard canWriteAdvanced, err == nil, let input else { return }
                    let entry = model.editingDDNS
                    model.performAdvancedMutation({ try await model.saveDDNS(entry, input) },
                                                  onSuccess: model.dismissDDNSEditor)
                }
            )
        }
        .sheet(isPresented: $model.portMappingEditorPresented, onDismiss: model.dismissPortMappingEditor) {
            let editorWANs = model.editingPortMapping == nil ? model.availablePortMappingWANs : model.wanConnections
            let input = model.portMappingDraft.input(wans: editorWANs)
            let err = input == nil
                ? L10n.t("请填写有效端口并选择可用 WAN。", "Fill in valid ports and select a WAN.")
                : input?.validationError
            PortMappingForm(
                draft: $model.portMappingDraft,
                wans: editorWANs,
                devices: model.devices,
                editing: model.editingPortMapping != nil,
                locked: advancedBusy,
                saving: model.advancedSaving,
                error: err,
                canSave: canWriteAdvanced && err == nil,
                onCancel: model.dismissPortMappingEditor,
                onSave: {
                    guard canWriteAdvanced, err == nil, let input else { return }
                    let entry = model.editingPortMapping
                    model.performAdvancedMutation({
                        if let entry { try await model.updatePortMapping(entry, input) }
                        else { try await model.addPortMapping(input) }
                    }, onSuccess: model.dismissPortMappingEditor)
                }
            )
        }
        .confirmationDialog(
            L10n.t("立即重启路由器？", "Reboot Router Now?"),
            isPresented: $confirmReboot,
            titleVisibility: .visible
        ) {
            Button(L10n.t("立即重启", "Reboot Now"), role: .destructive) { model.rebootDevice() }
            Button(L10n.t("取消", "Cancel"), role: .cancel) {}
        } message: {
            Text(L10n.t("重启期间网络会暂时中断，恢复后将自动重新连接。",
                        "Network connectivity will briefly drop while the router restarts."))
        }
        .confirmationDialog(
            L10n.t("删除 DDNS？", "Delete DDNS Entry?"),
            isPresented: Binding(get: { deletingDDNS != nil }, set: { if !$0 { deletingDDNS = nil } }),
            titleVisibility: .visible,
            presenting: deletingDDNS
        ) { entry in
            Button(L10n.t("删除", "Delete"), role: .destructive) {
                deletingDDNS = nil
                model.performAdvancedMutation { try await model.deleteDDNS(entry) }
            }
            Button(L10n.t("取消", "Cancel"), role: .cancel) { deletingDDNS = nil }
        } message: { Text($0.hostname) }
        .confirmationDialog(
            L10n.t("删除端口映射？", "Delete Port Rule?"),
            isPresented: Binding(get: { deletingPort != nil }, set: { if !$0 { deletingPort = nil } }),
            titleVisibility: .visible,
            presenting: deletingPort
        ) { entry in
            Button(L10n.t("删除", "Delete"), role: .destructive) {
                deletingPort = nil
                model.performAdvancedMutation { try await model.deletePortMapping(entry) }
            }
            Button(L10n.t("取消", "Cancel"), role: .cancel) { deletingPort = nil }
        } message: { entry in
            Text("\(entry.localIP) (\(entry.proto.title) \(entry.externalRange) → \(entry.internalRange))")
        }
    }

    private func syncDraft(force: Bool = false) {
        let normalized = ControlsPage.normalizedSchedule(from: settings)
        let userHasEdits = draftTime.trimmingCharacters(in: .whitespacesAndNewlines) != lastSyncedTime
            || draftWeekday != lastSyncedWeekday
        if force || !userHasEdits {
            draftTime = normalized.time
            draftWeekday = normalized.weekday
        }
        lastSyncedTime = normalized.time
        lastSyncedWeekday = normalized.weekday
    }

    private func uplinkAndWANRibbon(compact: Bool) -> some View {
        let active = settings?.activeUplink
        let cellularIP = model.data.wanAddress ?? "—"
        let ethIP = model.data.ethernetAddress ?? (model.data.ethernetConnected ? L10n.t("已连接", "Connected") : L10n.t("未接入", "Unplugged"))
        let gateway = model.lanAddress.isEmpty ? model.draftAddress : model.lanAddress

        return LiquidCard(padding: 0, spacing: 0) {
            if compact {
                VStack(spacing: 0) {
                    uplinkButtonsSection(active: active)
                    LiquidSeparator()
                    HStack(spacing: 0) {
                        wanCell(L10n.t("蜂窝 WAN", "Cellular WAN"), cellularIP, active: model.data.wanAddress != nil)
                        Rectangle().fill(LiquidTokens.border).frame(width: 0.75)
                        wanCell(L10n.t("以太网 WAN", "Ethernet WAN"), ethIP, active: model.data.ethernetAddress != nil)
                        Rectangle().fill(LiquidTokens.border).frame(width: 0.75)
                        wanCell(L10n.t("本地网关", "Gateway"), gateway.isEmpty ? "—" : gateway, active: !gateway.isEmpty)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                HStack(spacing: 0) {
                    uplinkButtonsSection(active: active)

                    Rectangle().fill(LiquidTokens.border).frame(width: 0.75)

                    // Right: 3-column WAN / Gateway strip
                    HStack(spacing: 0) {
                        wanCell(L10n.t("蜂窝 WAN", "Cellular WAN"), cellularIP, active: model.data.wanAddress != nil)
                        Rectangle().fill(LiquidTokens.border).frame(width: 0.75)
                        wanCell(L10n.t("以太网 WAN", "Ethernet WAN"), ethIP, active: model.data.ethernetAddress != nil)
                        Rectangle().fill(LiquidTokens.border).frame(width: 0.75)
                        wanCell(L10n.t("本地网关", "Gateway"), gateway.isEmpty ? "—" : gateway, active: !gateway.isEmpty)
                    }
                    .frame(width: 344)
                }
                .fixedSize(horizontal: false, vertical: true)
            }

            if let pendingUplink {
                LiquidSeparator()
                LiquidAlert(.warning, message: L10n.t("切换到「\(pendingUplink.title)」会短暂断网。",
                                                      "Switching to \"\(pendingUplink.title)\" will briefly disconnect.")) {
                    HStack(spacing: 6) {
                        Button(L10n.t("取消", "Cancel")) { self.pendingUplink = nil }
                            .buttonStyle(LiquidButtonStyle(.ghost, size: .xs, pill: true))
                        Button(L10n.t("确认切换", "Switch")) {
                            let t = pendingUplink; self.pendingUplink = nil; model.switchUplink(t)
                        }
                        .buttonStyle(LiquidButtonStyle(.primary, size: .xs, pill: true))
                        .disabled(busy || settings == nil)
                    }
                }
                .padding(10)
            }
        }
    }

    private func uplinkButtonsSection(active: UplinkTarget?) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            PanelHeading(L10n.t("上网运行模式", "Uplink Mode"))
            HStack(spacing: 7) {
                ForEach(UplinkTarget.allCases.filter(\.isSupported), id: \.self) { target in
                    let isActive = active == target
                    let switching = model.uplinkSwitchTarget == target
                    let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
                    Button {
                        guard !isActive, !busy, settings != nil else { return }
                        pendingUplink = target
                    } label: {
                        HStack(spacing: 6) {
                            if switching {
                                ProgressView().controlSize(.mini)
                            } else {
                                Image(systemName: target.symbol)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(isActive ? LiquidTokens.ink : LiquidTokens.inkSecondary)
                            }
                            VStack(alignment: .leading, spacing: 1) {
                                Text(target.title)
                                    .font(.system(size: 11, weight: isActive ? .bold : .medium))
                                    .foregroundStyle(isActive ? LiquidTokens.ink : LiquidTokens.inkSecondary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                                Text(isActive ? L10n.t("当前激活", "Active") : L10n.t("可切换", "Available"))
                                    .font(.system(size: 9, weight: .medium))
                                    .foregroundStyle(isActive ? LiquidTokens.inkSecondary : LiquidTokens.inkTertiary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 7)
                        .frame(maxWidth: .infinity)
                        .background(isActive ? LiquidTokens.signalFill : LiquidTokens.canvasOpaque, in: shape)
                        .overlay(shape.strokeBorder(isActive ? LiquidTokens.signalBorder : LiquidTokens.border, lineWidth: isActive ? 1.1 : 0.75))
                    }
                    .buttonStyle(.plain)
                    .disabled(busy || settings == nil)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func wanCell(_ label: String, _ value: String, active: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(LiquidTokens.inkTertiary)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(active ? LiquidTokens.ink : LiquidTokens.inkTertiary)
                .lineLimit(1)
                .minimumScaleFactor(0.78)
                .textSelection(.enabled)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var wifiCard: some View {
        LiquidCard(padding: 12, spacing: 8, fillHeight: true) {
            HStack(spacing: 6) {
                PanelHeading(L10n.t("Wi-Fi 广播", "Wi-Fi Broadcasts"))
                if let settings {
                    LiquidBadge(
                        settings.supportsMLO
                            ? L10n.t("MLO \(settings.mloGroups) 组", "MLO \(settings.mloGroups)")
                            : L10n.t("不支持 MLO", "No MLO"),
                        tone: settings.supportsMLO ? .signal : .neutral,
                        compact: true
                    )
                }
                Spacer()
                if let settings, settings.wifi.count > enabledWiFi.count {
                    Button {
                        withAnimation(Theme.snap) { showDisabledWiFi.toggle() }
                    } label: {
                        Text(showDisabledWiFi
                             ? L10n.t("隐藏已停用", "Hide Disabled")
                             : L10n.t("显示已停用 (\(settings.wifi.count - enabledWiFi.count))",
                                      "Disabled (\(settings.wifi.count - enabledWiFi.count))"))
                    }
                    .buttonStyle(LiquidButtonStyle(.ghost, size: .xs, pill: true))
                }
            }
            LiquidSeparator()
            if let settings {
                let rows = showDisabledWiFi ? settings.wifi : enabledWiFi
                VStack(spacing: 0) {
                    ForEach(rows) { network in
                        WiFiRow(network: network, busy: busy,
                                onToggle: { model.toggleSSID(network, $0) },
                                onRename: { model.renameSSID(network, $0) })
                        if network.id != rows.last?.id {
                            LiquidSeparator(leadingInset: 6, trailingInset: 6)
                        }
                    }
                }
            } else {
                Text(L10n.t("正在读取 Wi-Fi 配置…", "Loading Wi-Fi…"))
                    .font(.system(size: 11.5))
                    .foregroundStyle(LiquidTokens.inkSecondary)
            }
        }
    }

    private var hardwareAndRebootCard: some View {
        let fanOptions = FanMode.allCases.map { LiquidSelect<FanMode?>.Option(id: $0, title: $0.title) }
        let normalized = ControlsPage.normalizedSchedule(from: settings)
        let dirty = draftTime.trimmingCharacters(in: .whitespacesAndNewlines) != normalized.time || draftWeekday != normalized.weekday
        let valid = ControlsPage.isValidRebootTime(draftTime)

        return LiquidCard(padding: 12, spacing: 8, fillHeight: true) {
            HStack {
                PanelHeading(L10n.t("硬件散热与系统维护", "Hardware, Thermal & Reboot"))
                Spacer()
                Button { confirmReboot = true } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.clockwise")
                        Text(L10n.t("立即重启", "Reboot Now"))
                    }
                }
                .buttonStyle(LiquidButtonStyle(.destructiveGlass, size: .xs, pill: true))
                .disabled(busy || model.rebooting || settings == nil)
            }
            LiquidSeparator()
            HStack {
                Image(systemName: "lightbulb.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(LiquidTokens.inkSecondary)
                    .frame(width: 16)
                Text(L10n.t("机身指示灯", "Status LED"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(LiquidTokens.ink)
                Spacer()
                Toggle("", isOn: Binding(get: { settings?.ledOn ?? false }, set: { model.saveLED($0) }))
                    .labelsHidden()
                    .toggleStyle(LiquidSwitchStyle())
                    .disabled(busy || settings == nil)
            }
            LiquidSeparator()
            HStack {
                Image(systemName: "fanblades.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(LiquidTokens.inkSecondary)
                    .frame(width: 16)
                Text(L10n.t("主动散热风扇", "Cooling Fan"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(LiquidTokens.ink)
                Spacer()
                LiquidSelect(
                    options: fanOptions,
                    selection: .constant(settings?.fan),
                    placeholder: settings?.fan?.title ?? "—",
                    popoverWidth: 150,
                    height: 25
                ) { mode in
                    guard let mode, !busy, mode != settings?.fan else { return }
                    model.saveFan(mode)
                }
                .disabled(busy || settings == nil)
            }
            LiquidSeparator()
            HStack(spacing: 8) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 11))
                    .foregroundStyle(LiquidTokens.inkSecondary)
                    .frame(width: 16)
                Text(L10n.t("定时重启", "Schedule"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(LiquidTokens.ink)
                    .fixedSize()
                Toggle("", isOn: Binding(
                    get: { settings?.rebootEnabled ?? false },
                    set: {
                        let timeToSave = valid ? draftTime.trimmingCharacters(in: .whitespacesAndNewlines) : normalized.time
                        model.saveReboot($0, timeToSave, draftWeekday)
                    }
                ))
                .labelsHidden()
                .toggleStyle(LiquidSwitchStyle())
                .disabled(busy || settings == nil)
                LiquidInput("04:30", text: $draftTime, monospaced: true, height: 25)
                    .frame(width: 66)
                    .disabled(busy || settings == nil)
                LiquidSelect(options: ControlsPage.weekdayOptions, selection: $draftWeekday, fullWidth: true, height: 25)
                    .disabled(busy || settings == nil)
            }

            if !valid {
                LiquidAlert(.destructive, message: L10n.t("请输入 HH:mm 格式时间（例如 04:30）。", "Use HH:mm format (e.g. 04:30)."))
            } else if dirty {
                HStack {
                    Spacer()
                    Button(L10n.t("重置", "Reset")) { syncDraft(force: true) }
                        .buttonStyle(LiquidButtonStyle(.ghost, size: .xs, pill: true))
                    Button(L10n.t("保存计划", "Save Schedule")) {
                        model.saveReboot(settings?.rebootEnabled ?? false, draftTime.trimmingCharacters(in: .whitespacesAndNewlines), draftWeekday)
                    }
                    .buttonStyle(LiquidButtonStyle(.primary, size: .xs, pill: true))
                    .disabled(busy)
                }
            }
        }
    }

    private func ddnsColumn(scrollable: Bool) -> some View {
        let canAdd = canWriteAdvanced && !model.availableDDNSWANs.isEmpty
        return LiquidCard(padding: 12, spacing: 8, fillHeight: true) {
            HStack {
                PanelHeading(L10n.t("动态域名 DDNS", "Dynamic DNS"))
                LiquidBadge("\(model.ddnsEntries.count)", tone: .neutral, compact: true)
                Spacer()
                Button { model.presentDDNSEditor(nil) } label: {
                    Label(L10n.t("添加", "Add"), systemImage: "plus")
                }
                .buttonStyle(LiquidButtonStyle(.primary, size: .xs, pill: true))
                .disabled(!canAdd)
            }
            LiquidSeparator()
            if !model.ddnsLoaded && model.advancedBusy {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.mini)
                    Text(L10n.t("正在读取动态域名…", "Loading DDNS entries…"))
                        .font(.system(size: 11))
                        .foregroundStyle(LiquidTokens.inkSecondary)
                }
                .padding(.vertical, 10)
                if scrollable { Spacer(minLength: 0) }
            } else if model.ddnsEntries.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "globe")
                        .font(.system(size: 13))
                        .foregroundStyle(LiquidTokens.inkTertiary)
                    Text(L10n.t("尚未配置动态域名，点击右上角添加以绑定公网 WAN。",
                                "No DDNS entries. Click Add to bind your WAN address."))
                        .font(.system(size: 11))
                        .foregroundStyle(LiquidTokens.inkSecondary)
                }
                .padding(.vertical, 10)
                if scrollable { Spacer(minLength: 0) }
            } else {
                let list = VStack(spacing: 0) {
                    ForEach(model.ddnsEntries) { entry in
                        DDNSRow(
                            entry: entry,
                            canInteract: canWriteAdvanced && model.wanConnections.contains { $0.id == entry.wan.id },
                            onEdit: { model.presentDDNSEditor(entry) },
                            onToggle: { val in
                                model.performAdvancedMutation { try await model.setDDNSEnabled(entry, val) }
                            },
                            onDelete: { deletingDDNS = entry }
                        )
                        if entry.id != model.ddnsEntries.last?.id {
                            LiquidSeparator(leadingInset: 6, trailingInset: 6)
                        }
                    }
                }
                if scrollable {
                    ScrollView(.vertical) {
                        list
                    }
                    .scrollIndicators(.automatic)
                    .frame(maxHeight: .infinity)
                } else {
                    list
                }
            }
        }
    }

    private func portMappingColumn(scrollable: Bool) -> some View {
        let canAdd = canWriteAdvanced && !model.availablePortMappingWANs.isEmpty
        return LiquidCard(padding: 12, spacing: 8, fillHeight: true) {
            HStack {
                PanelHeading(L10n.t("端口映射规则", "Port Forwarding"))
                LiquidBadge("\(model.portMappings.count)", tone: .neutral, compact: true)
                Spacer()
                Button { model.presentPortMappingEditor(nil) } label: {
                    Label(L10n.t("添加", "Add"), systemImage: "plus")
                }
                .buttonStyle(LiquidButtonStyle(.primary, size: .xs, pill: true))
                .disabled(!canAdd)
            }
            LiquidSeparator()
            if !model.portMappingsLoaded && model.advancedBusy {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.mini)
                    Text(L10n.t("正在读取端口映射…", "Loading port forwarding rules…"))
                        .font(.system(size: 11))
                        .foregroundStyle(LiquidTokens.inkSecondary)
                }
                .padding(.vertical, 10)
                if scrollable { Spacer(minLength: 0) }
            } else if model.portMappings.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 13))
                        .foregroundStyle(LiquidTokens.inkTertiary)
                    Text(L10n.t("尚未配置端口映射，点击右上角添加外部到内网转发规则。",
                                "No port forwarding rules configured."))
                        .font(.system(size: 11))
                        .foregroundStyle(LiquidTokens.inkSecondary)
                }
                .padding(.vertical, 10)
                if scrollable { Spacer(minLength: 0) }
            } else {
                let list = VStack(spacing: 0) {
                    ForEach(model.portMappings) { entry in
                        PortMappingRow(
                            entry: entry,
                            canInteract: canWriteAdvanced && model.wanConnections.contains { $0.id == entry.wan.id },
                            onEdit: { model.presentPortMappingEditor(entry) },
                            onToggle: { val in
                                model.performAdvancedMutation { try await model.setPortMappingEnabled(entry, val) }
                            },
                            onDelete: { deletingPort = entry }
                        )
                        if entry.id != model.portMappings.last?.id {
                            LiquidSeparator(leadingInset: 6, trailingInset: 6)
                        }
                    }
                }
                if scrollable {
                    ScrollView(.vertical) {
                        list
                    }
                    .scrollIndicators(.automatic)
                    .frame(maxHeight: .infinity)
                } else {
                    list
                }
            }
        }
    }
}

// MARK: - 5. Desktop Two-Pane Split SMS

public struct DesktopSMSView: View {
    @Bindable public var model: ShellModel
    @State private var searchText = ""
    @Environment(\.fhcpemLanguage) private var language

    public init(model: ShellModel) { self.model = model }

    private var composingNew: Bool { model.smsRoute == .compose }

    private var filteredThreads: [SMSThread] {
        let q = searchText.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return model.threads }
        return model.threads.filter { thread in
            thread.phone.localizedCaseInsensitiveContains(q)
                || thread.messages.contains { $0.body.localizedCaseInsensitiveContains(q) }
        }
    }

    private var activeThread: SMSThread? {
        guard model.data.isLive else { return nil }
        if composingNew {
            let trimmed = model.draftNumber.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : model.threads.first { $0.phone == trimmed }
        }
        guard let id = model.activeThreadID else { return nil }
        return model.threads.first { $0.id == id }
    }

    public var body: some View {
        let _ = language
        Group {
            if !model.data.isLive {
                LiquidEmptyState(
                    symbol: "wifi.slash",
                    title: L10n.t("设备已断开连接", "Device Disconnected"),
                    subtitle: L10n.t("连接路由器后可同步和收发 SIM 卡短信。", "Connect to your CPE to read and send SIM SMS.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                GeometryReader { geo in
                    HStack(spacing: 12) {
                        // Left thread list pane
                        LiquidCard(padding: 10, spacing: 8, fillHeight: true) {
                            HStack(spacing: 6) {
                                LiquidInput(
                                    L10n.t("搜索号码或内容…", "Search messages…"),
                                    text: $searchText,
                                    leadingSymbol: "magnifyingglass",
                                    height: 29,
                                    pill: true,
                                    clearable: true
                                )
                                Button {
                                    model.smsRoute = .compose
                                } label: {
                                    Image(systemName: "square.and.pencil")
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(LiquidTokens.signalInk)
                                }
                                .buttonStyle(LiquidButtonStyle(.glass, size: .icon, pill: true))
                                .help(L10n.t("新建短信", "New Message"))
                                .accessibilityLabel(L10n.t("新建短信", "New Message"))
                            }

                            if filteredThreads.isEmpty && !model.threads.isEmpty {
                                LiquidEmptyState(
                                    symbol: "magnifyingglass",
                                    title: L10n.t("没有匹配的短信", "No Matching Messages"),
                                    actionTitle: L10n.t("清除搜索", "Clear Search"),
                                    onAction: { searchText = "" }
                                )
                            } else if filteredThreads.isEmpty {
                                LiquidEmptyState(
                                    symbol: "bubble.left.and.bubble.right",
                                    title: L10n.t("暂无短信", "No Conversations"),
                                    actionTitle: L10n.t("同步短信", "Sync"),
                                    onAction: model.reloadMessages
                                )
                            } else {
                                ScrollView(.vertical) {
                                    VStack(spacing: 3) {
                                        ForEach(filteredThreads) { thread in
                                            SMSThreadRow(
                                                thread: thread,
                                                initial: SMSFormatting.initial(of: thread.phone),
                                                timeText: SMSFormatting.shortTime(thread.lastMessage?.date),
                                                isLive: model.data.isLive,
                                                isSelected: !composingNew && activeThread?.id == thread.id
                                            ) {
                                                model.selectedThreadID = thread.id
                                                model.smsRoute = .thread
                                                model.markThreadRead(thread)
                                            }
                                        }
                                    }
                                }
                                .scrollIndicators(.automatic)
                            }
                        }
                        .frame(width: geo.size.width < 760 ? 216 : 248)
                        .disabled(model.smsBusy)

                        // Right live chat pane
                        LiquidCard(padding: 0, spacing: 0, fillHeight: true) {
                            chatHeader
                                .disabled(model.smsBusy)
                            LiquidSeparator()

                            ScrollViewReader { proxy in
                                ScrollView(.vertical) {
                                    if let thread = activeThread, !thread.messages.isEmpty {
                                        LazyVStack(spacing: 11) {
                                            ForEach(Array(thread.messages.enumerated()), id: \.element.id) { index, msg in
                                                let parts = msg.date.split(separator: " ")
                                                if parts.count == 2,
                                                   index == 0 || thread.messages[index - 1].date.split(separator: " ").first != parts.first {
                                                    Text(String(parts[0]))
                                                        .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                                                        .foregroundStyle(LiquidTokens.inkTertiary)
                                                        .padding(.vertical, 2)
                                                }
                                                let timeLabel = parts.count == 2 ? String(parts[1].prefix(5)) : SMSFormatting.shortTime(msg.date)
                                                SMSMessageBubble(message: msg, timeText: timeLabel)
                                                    .id(msg.id)
                                            }
                                        }
                                        .padding(16)
                                    } else {
                                        LiquidEmptyState(
                                            symbol: "message.and.waveform",
                                            title: composingNew
                                                ? L10n.t("新建短信会话", "New Message")
                                                : L10n.t("选择一段对话", "Select a Conversation"),
                                            subtitle: composingNew
                                                ? L10n.t("输入收件人号码并在底部撰写内容。", "Enter a recipient above and write your message below.")
                                                : nil
                                        )
                                        .padding(.top, 48)
                                    }
                                }
                                .scrollIndicators(.automatic)
                                .modifier(MessageInitialScrollAnchor())
                                .onAppear {
                                    if let lastID = activeThread?.messages.last?.id {
                                        proxy.scrollTo(lastID, anchor: .bottom)
                                    }
                                }
                                .onChange(of: activeThread?.id) { _, _ in
                                    if let lastID = activeThread?.messages.last?.id {
                                        proxy.scrollTo(lastID, anchor: .bottom)
                                    }
                                }
                                .onChange(of: activeThread?.messages.last?.id) { _, newID in
                                    guard let newID else { return }
                                    proxy.scrollTo(newID, anchor: .bottom)
                                }
                            }

                            chatComposer
                                .padding(12)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
                }
            }
        }
    }

    private var chatHeader: some View {
        HStack(spacing: 10) {
            if composingNew {
                Text(L10n.t("收件人:", "To:"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(LiquidTokens.inkSecondary)
                LiquidInput(L10n.t("输入号码，例如 10010", "Phone number, e.g. 10010"),
                            text: $model.draftNumber, monospaced: true, height: 29, pill: true)
                    .frame(maxWidth: 260)
                Spacer()
                Button(L10n.t("取消", "Cancel")) { model.smsRoute = .threads }
                    .buttonStyle(LiquidButtonStyle(.ghost, size: .xs, pill: true))
            } else if let thread = activeThread {
                VStack(alignment: .leading, spacing: 1) {
                    Text(thread.phone)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(LiquidTokens.ink)
                    Text(L10n.t("共 \(thread.messages.count) 条消息", "\(thread.messages.count) messages"))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(LiquidTokens.inkSecondary)
                }
                Spacer()
                Button(action: model.reloadMessages) {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.clockwise")
                        Text(L10n.t("同步", "Sync"))
                    }
                }
                .buttonStyle(LiquidButtonStyle(.glass, size: .xs, pill: true))
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
    }

    private var chatComposer: some View {
        let textBinding = composingNew ? $model.draftBody : $model.replyBody
        let body = textBinding.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let targetPhone = (composingNew ? model.draftNumber : (activeThread?.phone ?? "")).trimmingCharacters(in: .whitespacesAndNewlines)
        let canSend = model.data.isLive && !model.smsBusy && !body.isEmpty && !targetPhone.isEmpty
        let showRetry = model.failedSMS?.phone == targetPhone && model.failedSMS?.body == body

        return VStack(spacing: 7) {
            if showRetry {
                LiquidAlert(.destructive, message: L10n.t("发送未确认，请核对后重试。", "Send unconfirmed. Check before retrying.")) {
                    Button(L10n.t("重试", "Retry")) { send(body: body) }
                        .buttonStyle(LiquidButtonStyle(.primary, size: .xs, pill: true))
                        .disabled(!canSend)
                }
            }

            HStack(alignment: .bottom, spacing: 8) {
                TextField(targetPhone.isEmpty
                          ? L10n.t("输入短信内容…", "Write a message…")
                          : L10n.t("发送给 \(targetPhone)…", "Message \(targetPhone)…"),
                          text: textBinding, axis: .vertical)
                    .lineLimit(1...5)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5))
                    .foregroundStyle(LiquidTokens.ink)
                    .disabled(model.smsBusy || (!composingNew && activeThread == nil))
                    .padding(.vertical, 6)
                    .onSubmit { if canSend { send(body: body) } }

                Text(L10n.t("\(textBinding.wrappedValue.count) 字", "\(textBinding.wrappedValue.count) chars"))
                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                    .foregroundStyle(LiquidTokens.inkTertiary)
                    .padding(.bottom, 7)

                Button { send(body: body) } label: {
                    if model.smsBusy {
                        ProgressView().controlSize(.mini)
                    } else {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 11.5, weight: .bold))
                    }
                }
                .buttonStyle(LiquidButtonStyle(.primary, size: .icon, pill: true))
                .accessibilityLabel(L10n.t("发送", "Send"))
                .disabled(!canSend)
            }
            .padding(.leading, 14)
            .padding(.trailing, 5)
            .padding(.vertical, 4)
            .frame(minHeight: 38)
            .liquidGlass(in: RoundedRectangle(cornerRadius: 19, style: .continuous), fallbackFill: LiquidTokens.cardProminent, shadowRadius: 6)
        }
    }

    private func send(body: String) {
        guard model.data.isLive, !model.smsBusy, !body.isEmpty else { return }
        if composingNew {
            model.sendSMS()
        } else if let thread = activeThread {
            model.sendReply(thread, body)
        }
    }
}

// MARK: - 5. Fixed-Frame Tabbed macOS Settings Sheet (⌘,)

public struct DesktopSettingsSheet: View {
    public enum Route: String, Hashable, Equatable, Sendable {
        case main
        case theme
        case manual
    }

    private enum ManualModeTab: String, CaseIterable, Identifiable {
        case light, dark
        var id: String { rawValue }
        var title: String {
            self == .light ? L10n.t("浅色模式", "Light Mode") : L10n.t("深色模式", "Dark Mode")
        }
    }

    public static let sheetWidth: CGFloat = 680
    public static let sheetHeight: CGFloat = 456

    @Bindable public var model: ShellModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.fhcpemLanguage) private var fhcpemLanguage
    @Environment(\.fhcpemTheme) private var fhcpemTheme
    @AppStorage("desktopAppearance") private var appearance = DesktopAppearance.system
    @State private var route: Route
    @State private var manualTab: ManualModeTab = .light
    @State private var hexInputs: [WritableKeyPath<CustomThemeModeColors, UInt32>: String] = [:]

    public init(model: ShellModel, initialRoute: Route = .main) {
        self.model = model
        _route = State(initialValue: initialRoute)
    }

    public static func parseHex(_ input: String) -> UInt32? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let digits = trimmed.hasPrefix("#") ? trimmed.dropFirst() : trimmed[...]
        guard digits.count == 6, digits.allSatisfy(\.isHexDigit) else { return nil }
        return UInt32(digits, radix: 16)
    }

    public static func contrastRatio(_ a: UInt32, _ b: UInt32) -> Double {
        func luminance(_ rgb: UInt32) -> Double {
            func linear(_ channel: UInt32) -> Double {
                let s = Double(channel & 255) / 255
                return s <= 0.04045 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linear(rgb >> 16) + 0.7152 * linear(rgb >> 8) + 0.0722 * linear(rgb)
        }
        let x = luminance(a), y = luminance(b)
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    public var body: some View {
        let _ = (fhcpemLanguage, fhcpemTheme)
        VStack(spacing: 0) {
            staticHeader
            LiquidSeparator()

            Group {
                switch route {
                case .main:
                    generalTabContent
                case .theme:
                    appearanceTabContent
                case .manual:
                    colorStudioTabContent
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .transaction { $0.animation = nil }
        }
        .frame(
            minWidth: Self.sheetWidth, idealWidth: Self.sheetWidth, maxWidth: Self.sheetWidth,
            minHeight: Self.sheetHeight, idealHeight: Self.sheetHeight, maxHeight: Self.sheetHeight
        )
        .fixedSize()
        .background(LiquidTokens.canvasOpaque)
        .environment(\.appNotices, model.notices)
        .appNoticeOverlay(top: 12)
        .onAppear {
            manualTab = colorScheme == .dark ? .dark : .light
            DispatchQueue.main.async {
                NSApp.keyWindow?.makeFirstResponder(nil)
            }
        }
        .onChange(of: route) { _, _ in
            DispatchQueue.main.async {
                NSApp.keyWindow?.makeFirstResponder(nil)
            }
        }
        .onChange(of: manualTab) { _, _ in
            hexInputs.removeAll()
        }
    }

    // MARK: - Static 52pt Tabbed Header (Zero Resizing, Zero Back-Button Jump)

    private var staticHeader: some View {
        HStack(spacing: 12) {
            HStack(spacing: 7) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(LiquidTokens.signalFill)
                        .frame(width: 24, height: 24)
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(LiquidTokens.signalInk)
                }
                Text(L10n.t("设置", "Settings"))
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(LiquidTokens.ink)
                    .lineLimit(1)
            }
            .frame(width: 120, alignment: .leading)

            Spacer(minLength: 0)

            LiquidSegmentedControl(
                items: [
                    .init(id: Route.main, title: L10n.t("通用", "General"), symbol: "slider.horizontal.3"),
                    .init(id: Route.theme, title: L10n.t("外观", "Appearance"), symbol: "paintpalette"),
                    .init(id: Route.manual, title: L10n.t("调色", "Studio"), symbol: "eyedropper")
                ],
                selection: $route,
                height: 30,
                animated: false
            )
            .frame(width: 312)

            Spacer(minLength: 0)

            HStack {
                Spacer(minLength: 0)
                Button(L10n.t("完成", "Done")) {
                    model.desktopSettingsPresented = false
                    dismiss()
                }
                .buttonStyle(LiquidButtonStyle(.primary, size: .xs, pill: true))
                .keyboardShortcut(.cancelAction)
            }
            .frame(width: 120, alignment: .trailing)
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
        .background(LiquidTokens.glassChrome)
    }

    // MARK: - Tab 1: General & Session (Zero Redundant Cross-Tab Jump Buttons)

    private var generalTabContent: some View {
        VStack(spacing: 11) {
            aboutHeroCard
            languageCard
            SettingsSessionCard(model: model) {
                model.desktopSettingsPresented = false
                dismiss()
                DispatchQueue.main.async {
                    model.reloginAction()
                }
            }
            shortcutsFooterStrip
        }
        .frame(maxHeight: .infinity)
    }

    private var aboutHeroCard: some View {
        let version = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.2"
        return LiquidCard(padding: 14, spacing: 0) {
            HStack(spacing: 13) {
                AppBrandLogo(size: 46)
                VStack(alignment: .leading, spacing: 4.5) {
                    HStack(spacing: 7) {
                        Text("FiberHome CPE Manager")
                            .font(.system(size: 14.5, weight: .bold))
                            .foregroundStyle(LiquidTokens.ink)
                        LiquidBadge("v\(version)", tone: .signal, compact: true)
                    }
                    Text(L10n.t("纯本地局域网直连管理，无云端遥测；凭据仅按需加密保存在 macOS 钥匙串。",
                                "Direct local LAN management with zero telemetry. Credentials stay in macOS Keychain."))
                        .font(.system(size: 11))
                        .foregroundStyle(LiquidTokens.inkSecondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 8)
                HStack(spacing: 4.5) {
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(LiquidTokens.jadeInk)
                    Text(L10n.t("纯本地", "Local Only"))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(LiquidTokens.inkSecondary)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(LiquidTokens.well.opacity(0.65), in: Capsule())
                .overlay(Capsule().strokeBorder(LiquidTokens.border, lineWidth: 0.75))
                .fixedSize()
            }
        }
    }

    private var languageCard: some View {
        LiquidCard(padding: 14, spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.t("界面语言", "Display Language"))
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(LiquidTokens.ink)
                    Text(L10n.t("切换语言后桌面窗口立即生效。",
                                "Updates immediately across the desktop window."))
                        .font(Theme.footnote)
                        .foregroundStyle(LiquidTokens.inkSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                LanguageSwitcher(compact: true)
                    .frame(width: 224)
            }
        }
    }

    private var shortcutsFooterStrip: some View {
        HStack(spacing: 12) {
            shortcutPill("⌘1–5", L10n.t("切换页面", "Switch Tabs"))
            shortcutPill("⌘R", L10n.t("刷新遥测", "Refresh"))
            shortcutPill("⌘⌃S", L10n.t("切换侧边栏", "Sidebar"))
            shortcutPill("⌘,", L10n.t("设置", "Settings"))
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(LiquidTokens.card, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(LiquidTokens.border, lineWidth: 0.75))
    }

    private func shortcutPill(_ key: String, _ label: String) -> some View {
        HStack(spacing: 5) {
            Text(key)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(LiquidTokens.ink)
                .padding(.horizontal, 5.5)
                .padding(.vertical, 2)
                .background(LiquidTokens.canvasOpaque, in: RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 4.5, style: .continuous).strokeBorder(LiquidTokens.border, lineWidth: 0.65))
            Text(label)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(LiquidTokens.inkSecondary)
                .lineLimit(1)
        }
    }

    // MARK: - Tab 2: Appearance Mode & Theme Presets (Zero Redundant Studio Jump Card)

    private var appearanceTabContent: some View {
        VStack(spacing: 10) {
            LiquidCard(padding: 12, spacing: 0) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2.5) {
                        HStack(spacing: 6) {
                            Text(L10n.t("明暗外观", "Appearance Mode"))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(LiquidTokens.ink)
                            if model.themePreset == .custom {
                                LiquidBadge(L10n.t("当前使用手动调色", "Custom Studio Active"), tone: .signal, compact: true)
                            }
                        }
                        Text(L10n.t("跟随 macOS 系统外观，或固定浅色 / 深色界面。",
                                    "Follow macOS appearance or pin Light / Dark mode."))
                            .font(Theme.footnote)
                            .foregroundStyle(LiquidTokens.inkSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    LiquidSegmentedControl(
                        items: DesktopAppearance.allCases.map { .init(id: $0, title: $0.title) },
                        selection: Binding(
                            get: { appearance },
                            set: { next in
                                appearance = next
                                next.apply()
                            }
                        ),
                        height: 26,
                        animated: false
                    )
                    .frame(width: 224)
                }
            }

            // 2×2 symmetrical gallery filling cleanly to exact 14pt bottom margin
            HStack(alignment: .top, spacing: 10) {
                themePresetTile(.chatGPTGlass)
                themePresetTile(.mistBlue)
            }
            .frame(maxHeight: .infinity)

            HStack(alignment: .top, spacing: 10) {
                themePresetTile(.warmOat)
                themePresetTile(.quietQuartz)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(maxHeight: .infinity)
    }

    private func themePresetTile(_ preset: AppThemePreset) -> some View {
        let selected = model.themePreset == preset
        let swatches = LiquidTokens.presetSwatches(for: preset)
        let shape = RoundedRectangle(cornerRadius: LiquidTokens.Radius.card, style: .continuous)

        return Button {
            guard model.themePreset != preset else { return }
            model.themePreset = preset
            model.setThemePreset(preset)
        } label: {
            VStack(alignment: .leading, spacing: 9) {
                // Miniature desktop workspace preview using cached preset swatches
                miniWindowPreview(swatches: swatches)

                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(preset.title)
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(LiquidTokens.ink)
                        Text(preset.subtitle)
                            .font(Theme.footnote)
                            .foregroundStyle(LiquidTokens.inkSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    HStack(spacing: -3) {
                        swatchDot(swatches.canvas, size: 12)
                        swatchDot(swatches.pastel, size: 12)
                        swatchDot(swatches.solid, size: 12)
                        swatchDot(swatches.analog, size: 12)
                    }
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 15))
                            .foregroundStyle(LiquidTokens.signal)
                    } else {
                        Circle()
                            .strokeBorder(LiquidTokens.borderStrong, lineWidth: 1)
                            .frame(width: 14, height: 14)
                    }
                }
            }
            .padding(11)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(selected ? LiquidTokens.signalFill : LiquidTokens.card, in: shape)
            .overlay(shape.strokeBorder(selected ? LiquidTokens.signal : LiquidTokens.border, lineWidth: selected ? 1.4 : 0.75))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
    }

    private func miniWindowPreview(swatches: LiquidTokens.PresetSwatchColors) -> some View {
        let frameShape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return HStack(spacing: 6) {
            // Mini sidebar
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 3) {
                    Circle().fill(swatches.ink.opacity(0.22)).frame(width: 4.5, height: 4.5)
                    Circle().fill(swatches.ink.opacity(0.16)).frame(width: 4.5, height: 4.5)
                    Circle().fill(swatches.ink.opacity(0.12)).frame(width: 4.5, height: 4.5)
                }
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(swatches.pastel)
                    .frame(height: 11)
                    .overlay(alignment: .leading) {
                        Circle().fill(swatches.solid).frame(width: 4.5, height: 4.5).padding(.leading, 4)
                    }
                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .fill(swatches.ink.opacity(0.10))
                    .frame(height: 8)
                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .fill(swatches.ink.opacity(0.08))
                    .frame(width: 34, height: 8)
                Spacer(minLength: 0)
            }
            .padding(7)
            .frame(width: 68)
            .background(swatches.card.opacity(0.65), in: RoundedRectangle(cornerRadius: 5.5, style: .continuous))

            // Mini workspace with chart + cards
            VStack(spacing: 5) {
                // Hero chart mock
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 2).fill(swatches.ink.opacity(0.65)).frame(width: 28, height: 5)
                        Spacer()
                        Capsule().fill(swatches.solid).frame(width: 14, height: 4.5)
                        Capsule().fill(swatches.analog).frame(width: 10, height: 4.5)
                    }
                    HStack(alignment: .bottom, spacing: 3) {
                        ForEach(0..<8, id: \.self) { idx in
                            let heights: [CGFloat] = [10, 16, 14, 22, 26, 20, 24, 18]
                            RoundedRectangle(cornerRadius: 1.5)
                                .fill(idx.isMultiple(of: 2) ? swatches.solid.opacity(0.75) : swatches.analog.opacity(0.55))
                                .frame(maxWidth: .infinity)
                                .frame(height: heights[idx])
                        }
                    }
                    .frame(height: 26, alignment: .bottom)
                }
                .padding(6)
                .background(swatches.card, in: RoundedRectangle(cornerRadius: 5.5, style: .continuous))

                // Bottom twin mini cards
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                        .fill(swatches.card)
                        .frame(height: 18)
                        .overlay(alignment: .leading) {
                            Capsule().fill(swatches.solid.opacity(0.75)).frame(width: 28, height: 3.5).padding(.leading, 6)
                        }
                    RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                        .fill(swatches.card)
                        .frame(height: 18)
                        .overlay(alignment: .leading) {
                            Capsule().fill(swatches.analog.opacity(0.75)).frame(width: 22, height: 3.5).padding(.leading, 6)
                        }
                }
            }
        }
        .padding(7)
        .frame(minHeight: 84, maxHeight: .infinity)
        .background(swatches.canvas, in: frameShape)
        .overlay(frameShape.strokeBorder(LiquidTokens.border, lineWidth: 0.75))
    }

    // MARK: - Tab 3: Manual Color Studio (All 14 Tokens + Live Preview)

    private var colorStudioTabContent: some View {
        let activeColors = manualTab == .light ? model.customThemeColors.light : model.customThemeColors.dark

        return VStack(spacing: 9) {
            // Mode bar: Light/Dark editor + Import from Preset + Reset
            HStack(spacing: 8) {
                LiquidSegmentedControl(
                    items: ManualModeTab.allCases.map { .init(id: $0, title: $0.title) },
                    selection: $manualTab,
                    height: 28,
                    animated: false
                )
                .frame(width: 186)

                Spacer()

                Menu {
                    ForEach(AppThemePreset.builtInCases) { preset in
                        Button(L10n.t("导入「\(preset.title)」色板", "Import \(preset.title)")) {
                            let exported = LiquidThemePalette.exportCustomColors(from: preset)
                            hexInputs.removeAll()
                            model.customThemeColors = exported
                            model.themePreset = .custom
                            model.setCustomThemeColors(exported)
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "square.and.arrow.down")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(L10n.t("从预设导入", "Import Preset"))
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(LiquidTokens.ink)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(LiquidTokens.card, in: Capsule())
                .overlay(Capsule().strokeBorder(LiquidTokens.borderStrong, lineWidth: 0.75))

                Button {
                    let defaults = CustomThemeColors()
                    hexInputs.removeAll()
                    model.customThemeColors = defaults
                    model.themePreset = .custom
                    model.setCustomThemeColors(defaults)
                } label: {
                    Text(L10n.t("恢复默认", "Reset"))
                }
                .buttonStyle(LiquidButtonStyle(.ghost, size: .xs, pill: true))
            }

            // Live Token Preview + WCAG Contrast Strip
            liveStudioPreviewBar(colors: activeColors)

            // 50/50 Equal-Height 2-Column Token Grid (7 tokens left | 7 tokens right = all 14 tokens)
            HStack(alignment: .top, spacing: 10) {
                LiquidCard(padding: 10, spacing: 4, fillHeight: true) {
                    PanelHeading(L10n.t("表面与边框", "Surfaces & Borders"))
                    LiquidSeparator()
                    manualColorRow(L10n.t("画布背景", "Canvas"), keyPath: \.canvas)
                    LiquidSeparator()
                    manualColorRow(L10n.t("卡片表面", "Card Surface"), keyPath: \.card)
                    LiquidSeparator()
                    manualColorRow(L10n.t("液态玻璃栏", "Glass Chrome"), keyPath: \.glassChrome)
                    LiquidSeparator()
                    manualColorRow(L10n.t("控件凹槽", "Control Well"), keyPath: \.well)
                    LiquidSeparator()
                    manualColorRow(L10n.t("细线边框", "Subtle Border"), keyPath: \.border)
                    LiquidSeparator()
                    manualColorRow(L10n.t("强调边框", "Strong Border"), keyPath: \.borderStrong)
                    LiquidSeparator()
                    manualColorRow(L10n.t("主文字色", "Primary Text"), keyPath: \.ink)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                LiquidCard(padding: 10, spacing: 4, fillHeight: true) {
                    PanelHeading(L10n.t("文字、强调与状态", "Accents & Status"))
                    LiquidSeparator()
                    manualColorRow(L10n.t("次级文字色", "Secondary Text"), keyPath: \.inkSecondary)
                    LiquidSeparator()
                    manualColorRow(L10n.t("主强调色 / 按钮", "Primary Accent"), keyPath: \.signal)
                    LiquidSeparator()
                    manualColorRow(L10n.t("主按钮文字", "On Accent"), keyPath: \.signalForeground)
                    LiquidSeparator()
                    manualColorRow(L10n.t("柔和选区底色", "Selection Fill"), keyPath: \.signalFill)
                    LiquidSeparator()
                    manualColorRow(L10n.t("同类辅助色", "Secondary Accent"), keyPath: \.wavelength)
                    LiquidSeparator()
                    manualColorRow(L10n.t("警告状态色", "Warning"), keyPath: \.warning)
                    LiquidSeparator()
                    manualColorRow(L10n.t("危险告警色", "Danger"), keyPath: \.danger)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(maxHeight: .infinity)
    }

    private func liveStudioPreviewBar(colors: CustomThemeModeColors) -> some View {
        let canvasColor = LiquidTokens.color(fromHex: colors.canvas)
        let cardColor = LiquidTokens.color(fromHex: colors.card)
        let borderColor = LiquidTokens.color(fromHex: colors.border)
        let inkColor = LiquidTokens.color(fromHex: colors.ink)
        let secondaryInk = LiquidTokens.color(fromHex: colors.inkSecondary)
        let signalColor = LiquidTokens.color(fromHex: colors.signal)
        let signalFg = LiquidTokens.color(fromHex: colors.signalForeground)
        let selectionFill = LiquidTokens.color(fromHex: colors.signalFill)
        let wavelengthColor = LiquidTokens.color(fromHex: colors.wavelength)
        let warningColor = LiquidTokens.color(fromHex: colors.warning)
        let dangerColor = LiquidTokens.color(fromHex: colors.danger)

        return HStack(spacing: 10) {
            // Miniature live palette sample
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.t("预览卡片", "Sample Card"))
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(inkColor)
                    Text("5G NR · n78")
                        .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(secondaryInk)
                }
                Spacer(minLength: 4)
                Text(L10n.t("选中", "Active"))
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(signalColor)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(selectionFill, in: Capsule())
                Text(L10n.t("主按钮", "Action"))
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(signalFg)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(signalColor, in: Capsule())
                HStack(spacing: 4) {
                    Circle().fill(wavelengthColor).frame(width: 7, height: 7)
                    Circle().fill(warningColor).frame(width: 7, height: 7)
                    Circle().fill(dangerColor).frame(width: 7, height: 7)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(cardColor, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(borderColor, lineWidth: 0.75))
            .padding(5)
            .background(canvasColor, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(LiquidTokens.border, lineWidth: 0.75))

            VStack(alignment: .leading, spacing: 4) {
                contrastChip(L10n.t("正文", "Body"), colors.ink, colors.card)
                contrastChip(L10n.t("按钮", "Button"), colors.signalForeground, colors.signal)
            }
            .fixedSize()
        }
    }

    private func contrastChip(_ label: String, _ fg: UInt32, _ bg: UInt32) -> some View {
        let ratio = Self.contrastRatio(fg, bg)
        let ok = ratio >= 4.5
        return HStack(spacing: 5) {
            Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(ok ? LiquidTokens.jadeInk : LiquidTokens.ochreInk)
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(LiquidTokens.inkSecondary)
            Text(String(format: "%.1f:1", ratio))
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(ok ? LiquidTokens.ink : LiquidTokens.ochreInk)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .frame(width: 112, alignment: .leading)
        .background(LiquidTokens.well.opacity(0.65), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
    }

    private func manualColorRow(_ label: String, keyPath: WritableKeyPath<CustomThemeModeColors, UInt32>) -> some View {
        let modeColors = manualTab == .light ? model.customThemeColors.light : model.customThemeColors.dark
        let currentHex = modeColors[keyPath: keyPath]
        let textBinding = Binding<String>(
            get: { hexInputs[keyPath] ?? LiquidTokens.hexString(currentHex) },
            set: { raw in
                hexInputs[keyPath] = raw
                guard let rgb = Self.parseHex(raw) else { return }
                var updated = model.customThemeColors
                if manualTab == .light {
                    updated.light[keyPath: keyPath] = rgb
                } else {
                    updated.dark[keyPath: keyPath] = rgb
                }
                model.customThemeColors = updated
                model.themePreset = .custom
                model.setCustomThemeColors(updated)
            }
        )
        let invalid = Self.parseHex(textBinding.wrappedValue) == nil
        let colorBinding = Binding<Color>(
            get: { LiquidTokens.color(fromHex: currentHex) },
            set: { newColor in
                let rgb = LiquidTokens.hex(from: newColor)
                hexInputs[keyPath] = LiquidTokens.hexString(rgb)
                var updated = model.customThemeColors
                if manualTab == .light {
                    updated.light[keyPath: keyPath] = rgb
                } else {
                    updated.dark[keyPath: keyPath] = rgb
                }
                model.customThemeColors = updated
                model.themePreset = .custom
                model.setCustomThemeColors(updated)
            }
        )

        return HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(LiquidTokens.ink)
                .lineLimit(1)
            Spacer(minLength: 4)
            TextField("#000000", text: textBinding)
                .textFieldStyle(.plain)
                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(invalid ? LiquidTokens.vermilionInk : LiquidTokens.inkSecondary)
                .multilineTextAlignment(.trailing)
                .padding(.horizontal, 6)
                .frame(width: 72, height: 22)
                .background(LiquidTokens.inputBackground, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(invalid ? LiquidTokens.vermilionInk : LiquidTokens.border, lineWidth: 0.75))
            ColorPicker("", selection: colorBinding, supportsOpacity: false)
                .labelsHidden()
                .fixedSize()
        }
        .frame(height: 21)
    }

    private func swatchDot(_ color: Color, size: CGFloat = 13) -> some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .overlay(Circle().strokeBorder(LiquidTokens.borderStrong, lineWidth: 0.75))
    }
}

/// Isolated live session leaf card so 3-second telemetry polling updates ONLY this small card
/// on the General tab and never re-evaluates the rest of `DesktopSettingsSheet`.
private struct SettingsSessionCard: View {
    let model: ShellModel
    let onRelogin: () -> Void

    var body: some View {
        let address = model.lanAddress.isEmpty ? model.draftAddress : model.lanAddress
        LiquidCard(padding: 13, spacing: 9, fillHeight: true) {
            HStack(spacing: 8) {
                PanelHeading(L10n.t("会话与凭据管理", "Session & Credentials"))
                Spacer()
                HStack(spacing: 5) {
                    StatusDot(model.data.isLive ? .positive : (model.data.connected ? .warning : .negative), size: 5.5)
                    Text(model.data.statusText)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(model.data.isLive ? LiquidTokens.inkSecondary : LiquidTokens.inkTertiary)
                }
            }

            LiquidSeparator()

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.t("路由器管理地址", "Router Gateway"))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(LiquidTokens.inkTertiary)
                    HStack(spacing: 7) {
                        Text(address.isEmpty ? "—" : address)
                            .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(LiquidTokens.ink)
                        LiquidBadge(
                            model.isRememberingCredential
                                ? L10n.t("钥匙串已保存", "Saved in Keychain")
                                : L10n.t("未保存密码", "Not Saved"),
                            tone: .neutral,
                            compact: true
                        )
                    }
                }
                Spacer(minLength: 8)
                HStack(spacing: 8) {
                    Button(action: onRelogin) {
                        Label(L10n.t("重新登录", "Sign In"), systemImage: "person.badge.key")
                    }
                    .buttonStyle(LiquidButtonStyle(.secondary, size: .sm, pill: true))
                    .disabled(model.busy)

                    Button(action: model.forgetCredentialAction) {
                        Label(L10n.t("清除密码", "Forget Key"), systemImage: "key.slash")
                    }
                    .buttonStyle(LiquidButtonStyle(.destructiveGlass, size: .sm, pill: true))
                    .disabled(!model.isRememberingCredential || model.busy)
                }
            }

            Spacer(minLength: 0)
            LiquidSeparator()

            HStack(spacing: 14) {
                HStack(spacing: 5) {
                    Image(systemName: "waveform.path.ecg")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(LiquidTokens.inkTertiary)
                    Text(L10n.t("遥测周期：每 \(ShellModel.throughputSampleIntervalSeconds) 秒（\(ShellModel.throughputWindowSeconds) 秒窗口）",
                                "Polling: every \(ShellModel.throughputSampleIntervalSeconds)s (\(ShellModel.throughputWindowSeconds)s window)"))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(LiquidTokens.inkSecondary)
                }
                Spacer(minLength: 6)
                HStack(spacing: 5) {
                    Image(systemName: "memorychip")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(LiquidTokens.inkTertiary)
                    Text(L10n.t("会话令牌与短信仅存内存", "Tokens & SMS stay in memory only"))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(LiquidTokens.inkSecondary)
                }
            }
        }
        .frame(maxHeight: .infinity)
    }
}
