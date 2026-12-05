import SwiftUI
import AppKit
import FHCPECore

// MARK: - 1. Desktop Cellular & Radio Engineering Bench

public struct DesktopCellularView: View {
    @Bindable public var model: ShellModel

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
        ScrollView(.vertical) {
            VStack(spacing: 10) {
                // Row 1 (Full Width): Unified Live RF & Carrier Telemetry Ribbon
                rfAndCarrierRibbon

                // Row 2 (50 / 50 Equal Height): Serving & Neighbor Cells | Cell Locking
                HStack(alignment: .top, spacing: 10) {
                    cellsCard
                        .frame(maxWidth: .infinity)
                    cellLockCard
                        .frame(maxWidth: .infinity)
                }
                .fixedSize(horizontal: false, vertical: true)

                // Row 3 (Equal Height): Mobile Network & Antenna | Band Lock Matrix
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
                    .frame(width: 238)

                    bandLockCard
                        .frame(maxWidth: .infinity)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 16)
            .padding(.top, 0)
            .padding(.bottom, 12)
        }
        .scrollIndicators(.automatic)
        .onAppear { loadBandDrafts() }
        .onChange(of: model.radioLocks) { _, _ in loadBandDrafts() }
        .sheet(isPresented: $cellEditorPresented) { cellEditorSheet }
    }

    private var rfAndCarrierRibbon: some View {
        let rsrpNum = MetricFormatter.number(data.radio.rsrp)
        let rsrqNum = MetricFormatter.number(data.radio.rsrq)
        let sinrNum = MetricFormatter.number(data.radio.sinr)
        let rssiNum = MetricFormatter.number(data.radio.rssi)
        let carriers = data.isLive ? (data.snapshot?.carriers ?? []) : []
        let primary = carriers.first { $0.role == .primary }
        let secondaries = carriers.filter { $0.role == .secondary && $0.isPresent }

        return LiquidCard(padding: 0, spacing: 0) {
            // Top strip: 4 equal RF signal meters
            HStack(spacing: 0) {
                compactRFCell("RSRP", FieldFormat.dbm(data.radio.rsrp),
                              fraction: SignalQuality.rsrpFraction(rsrpNum),
                              tint: SignalQuality.rsrp(rsrpNum).tint)
                Rectangle().fill(LiquidTokens.border).frame(width: 0.75)
                compactRFCell("RSRQ", FieldFormat.db(data.radio.rsrq),
                              fraction: SignalQuality.rsrqFraction(rsrqNum),
                              tint: SignalQuality.rsrq(rsrqNum).tint)
                Rectangle().fill(LiquidTokens.border).frame(width: 0.75)
                compactRFCell("SINR", FieldFormat.db(data.radio.sinr),
                              fraction: SignalQuality.sinrFraction(sinrNum),
                              tint: SignalQuality.sinr(sinrNum).tint)
                Rectangle().fill(LiquidTokens.border).frame(width: 0.75)
                compactRFCell("RSSI", FieldFormat.dbm(data.radio.rssi),
                              fraction: SignalQuality.rssiFraction(rssiNum),
                              tint: SignalQuality.rssi(rssiNum).tint)
            }
            .fixedSize(horizontal: false, vertical: true)

            LiquidSeparator()

            // Bottom strip: Carrier aggregation + TX Power / SCS / MIMO
            HStack(spacing: 0) {
                HStack(spacing: 8) {
                    LiquidBadge(
                        data.isLive ? (data.snapshot?.carrierAggregationLabel ?? L10n.t("单载波 PCC", "1CC")) : "—",
                        tone: secondaries.isEmpty ? .neutral : .signal,
                        compact: true
                    )
                    if data.isLive {
                        carrierInlineSummary(primary: primary, secondaries: secondaries)
                    } else {
                        Text(L10n.t("设备未连接", "Device disconnected"))
                            .font(.system(size: 11))
                            .foregroundStyle(LiquidTokens.inkTertiary)
                    }
                    Spacer(minLength: 4)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)

                Rectangle().fill(LiquidTokens.border).frame(width: 0.75)
                inlineRFSpec(L10n.t("发射功率", "TX Power"), FieldFormat.dbm(data.radio.power))
                    .frame(width: 118)
                Rectangle().fill(LiquidTokens.border).frame(width: 0.75)
                inlineRFSpec("SCS", data.radio.scs)
                    .frame(width: 72)
                Rectangle().fill(LiquidTokens.border).frame(width: 0.75)
                inlineRFSpec("MIMO", data.radio.mimo)
                    .frame(width: 74)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func inlineRFSpec(_ label: String, _ value: String?) -> some View {
        HStack(spacing: 5) {
            Text(label)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(LiquidTokens.inkTertiary)
                .lineLimit(1)
            Spacer(minLength: 2)
            Text(value ?? "—")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(value == nil ? LiquidTokens.inkTertiary : LiquidTokens.ink)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    @ViewBuilder private func carrierInlineSummary(primary: CarrierComponent?, secondaries: [CarrierComponent]) -> some View {
        if let primary {
            let band = primary.band.map { RadioFormatting.uppercaseBand($0, tech: data.snapshot?.activeTech) } ?? "—"
            let pci = primary.pci.map { "PCI \($0)" } ?? "—"
            let arfcn = primary.arfcn.map { "ARFCN \($0)" } ?? "—"
            Text("PCC \(band) · \(pci) · \(arfcn)")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(LiquidTokens.ink)
                .lineLimit(1)
        } else {
            let band = data.bandText == "—" ? nil : data.bandText
            let parts = [data.network, band, data.radio.pci.map { "PCI \($0)" }, data.radio.arfcn.map { "ARFCN \($0)" }].compactMap { $0 }
            Text(parts.isEmpty ? "—" : parts.joined(separator: " · "))
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(LiquidTokens.ink)
                .lineLimit(1)
        }
        if !secondaries.isEmpty {
            Text("+\(secondaries.count) SCC")
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(LiquidTokens.inkSecondary)
                .lineLimit(1)
        }
    }

    private func compactRFCell(_ label: String, _ value: String?, fraction: Double, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(LiquidTokens.inkTertiary)
                Spacer()
                Text(value ?? "—")
                    .font(.system(size: 13.5, weight: .bold).monospacedDigit())
                    .foregroundStyle(value == nil ? LiquidTokens.inkTertiary : LiquidTokens.ink)
                    .lineLimit(1)
            }
            RFGaugeMeter(fraction: value == nil ? 0 : fraction, tint: tint, height: 3.5)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var cellsCard: some View {
        LiquidCard(padding: 12, spacing: 9, fillHeight: true) {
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
            } else {
                VStack(spacing: 0) {
                    HStack(spacing: 5) {
                        Text(L10n.t("状态", "Role")).frame(width: 46, alignment: .leading)
                        Text(L10n.t("频段", "Band")).frame(width: 54, alignment: .leading)
                        Text("PCI").frame(width: 30, alignment: .leading)
                        Text("ARFCN").frame(maxWidth: .infinity, alignment: .leading)
                        Text("RSRP").frame(width: 58, alignment: .trailing)
                        Text("SINR").frame(width: 38, alignment: .trailing)
                    }
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(LiquidTokens.inkTertiary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(LiquidTokens.well.opacity(0.45), in: RoundedRectangle(cornerRadius: 6, style: .continuous))

                    ForEach(cells) { cell in
                        let isSelected = selection == cell.id
                        let isServing = cell.state == .serving
                        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
                        Button {
                            selection = isSelected ? nil : cell.id
                        } label: {
                            HStack(spacing: 5) {
                                HStack(spacing: 4) {
                                    StatusDot(isServing ? .accent : .neutral, size: 5.5)
                                    Text(cell.state.title)
                                        .font(.system(size: 10.5, weight: isServing ? .semibold : .regular))
                                        .foregroundStyle(isServing ? LiquidTokens.ink : LiquidTokens.inkSecondary)
                                        .lineLimit(1)
                                }
                                .frame(width: 46, alignment: .leading)

                                Text("\(cell.tech.title) \(RadioFormatting.uppercaseBand(cell.band, tech: cell.tech))")
                                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(LiquidTokens.ink)
                                    .lineLimit(1)
                                    .frame(width: 54, alignment: .leading)

                                Text(cell.pci)
                                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(LiquidTokens.ink)
                                    .lineLimit(1)
                                    .frame(width: 30, alignment: .leading)

                                Text(cell.channel ?? "—")
                                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                    .foregroundStyle(LiquidTokens.inkSecondary)
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                Text(FieldFormat.dbm(cell.rsrp) ?? "—")
                                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                                    .foregroundStyle(SignalQuality.rsrp(MetricFormatter.number(cell.rsrp)).tint)
                                    .lineLimit(1)
                                    .frame(width: 58, alignment: .trailing)

                                Text(FieldFormat.db(cell.sinr) ?? "—")
                                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                                    .foregroundStyle(SignalQuality.sinr(MetricFormatter.number(cell.sinr)).tint)
                                    .lineLimit(1)
                                    .frame(width: 38, alignment: .trailing)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 8)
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
        }
    }

    private func metricPill(_ label: String, _ value: String?, color: Color) -> some View {
        VStack(alignment: .trailing, spacing: 1.5) {
            Text(label)
                .font(.system(size: 8.5, weight: .semibold))
                .foregroundStyle(LiquidTokens.inkTertiary)
            Text(value ?? "—")
                .font(.system(size: 11, weight: .bold).monospacedDigit())
                .foregroundStyle(value == nil ? LiquidTokens.inkTertiary : color)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .frame(width: 72, alignment: .trailing)
        .background(LiquidTokens.card, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }

    private var cellLockCard: some View {
        let target = selectedCell ?? servingCell
        let enabled = canConfigureLocks && target.map(RadioFormatting.isLockableCell) == true
        let lockedList = effectiveLockState.cells
        let resolvedMode = lockState?.mode ?? model.lockMode
        let hasConflict = lockState?.hasConflict == true

        return LiquidCard(padding: 12, spacing: 9, fillHeight: true) {
            HStack {
                PanelHeading(L10n.t("小区锁定", "Cell Locking"))
                Spacer()
                LiquidBadge(
                    hasConflict ? L10n.t("锁定冲突", "Conflict") : resolvedMode.title,
                    tone: hasConflict ? .vermilion : (resolvedMode.isAutomatic ? .neutral : .signal),
                    compact: true
                )
            }

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.t("启用锁小区", "Enable Cell Lock"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(LiquidTokens.ink)
                    Text(L10n.t("使用下方候选列表，与锁频段互斥", "Uses candidate list; mutually exclusive with Band Lock"))
                        .font(Theme.footnote)
                        .foregroundStyle(LiquidTokens.inkSecondary)
                }
                Spacer()
                if hasConfirmedLockState {
                    Toggle("", isOn: Binding(
                        get: { effectiveLockState.cellLockEnabled },
                        set: { model.setCellLockEnabled($0) }
                    ))
                    .labelsHidden()
                    .toggleStyle(LiquidSwitchStyle())
                    .disabled(!canConfigureLocks || (!effectiveLockState.cellLockEnabled && lockedList.isEmpty))
                } else {
                    Text("—").foregroundStyle(LiquidTokens.inkTertiary)
                }
            }

            LiquidSeparator()

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(selectedCell == nil ? L10n.t("当前服务小区", "Serving Cell") : L10n.t("已选锁定目标", "Selected Target"))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(LiquidTokens.inkTertiary)
                    if let target {
                        Text("\(target.tech.title) · \(RadioFormatting.uppercaseBand(target.band, tech: target.tech)) · PCI \(target.pci) · ARFCN \(target.channel ?? "—")")
                            .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(LiquidTokens.ink)
                            .lineLimit(1)
                    } else {
                        Text(L10n.t("暂无可锁定小区", "No lockable cell"))
                            .font(.system(size: 11.5))
                            .foregroundStyle(LiquidTokens.inkTertiary)
                    }
                }
                Spacer()
                Button(selectedCell == nil ? L10n.t("锁定当前", "Lock Serving") : L10n.t("锁定所选", "Lock Target")) {
                    model.applyLock(target)
                }
                .buttonStyle(LiquidButtonStyle(.primary, size: .sm, pill: true))
                .disabled(!enabled)
            }

            LiquidSeparator()

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(L10n.t("候选小区 (\(hasConfirmedLockState ? "\(lockedList.count)" : "—"))",
                                "Candidates (\(hasConfirmedLockState ? "\(lockedList.count)" : "—"))"))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(LiquidTokens.inkSecondary)
                    Spacer()
                    Button { presentCellEditor(nil) } label: {
                        Label(L10n.t("添加", "Add"), systemImage: "plus")
                    }
                    .buttonStyle(LiquidButtonStyle(.glass, size: .xs, pill: true))
                    .disabled(!canConfigureLocks || lockedList.count >= 20)
                }

                if lockedList.isEmpty {
                    Text(L10n.t("尚未配置候选小区，点击添加或从左侧选中基站直接锁定。",
                                "No candidate cells yet. Add one or select a cell on the left."))
                        .font(Theme.footnote)
                        .foregroundStyle(LiquidTokens.inkTertiary)
                } else {
                    ForEach(lockedList) { item in
                        HStack(spacing: 8) {
                            LiquidBadge(item.techTitle, tone: .signal, compact: true)
                            Text("PCI \(item.pciDisplay) · ARFCN \(String(item.arfcn))")
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundStyle(LiquidTokens.ink)
                            Spacer()
                            Button { presentCellEditor(item) } label: {
                                Image(systemName: "pencil").font(.system(size: 10.5))
                            }
                            .buttonStyle(LiquidButtonStyle(.ghost, size: .iconSm, pill: true))
                            .disabled(!canConfigureLocks)

                            Button { model.deleteLockedCell(item) } label: {
                                Image(systemName: "trash").font(.system(size: 10.5))
                            }
                            .buttonStyle(LiquidButtonStyle(.ghost, size: .iconSm, pill: true))
                            .disabled(!canConfigureLocks)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }

            if let reason = lockState?.configurationBlockedReason {
                LiquidAlert(.warning, message: reason)
            }
            if effectiveLockState.cellLockEnabled || effectiveLockState.bandLockEnabled {
                Button(effectiveLockState.hasConflict
                       ? L10n.t("全部关闭并修复", "Disable All & Fix")
                       : L10n.t("恢复自动选网", "Restore Automatic Selection")) {
                    model.disableLocks()
                }
                .buttonStyle(LiquidButtonStyle(effectiveLockState.hasConflict ? .destructiveGlass : .glass,
                                               size: .sm, fullWidth: true, pill: true))
                .disabled(!data.isLive || model.lockBusy)
            }
        }
    }

    private var bandLockCard: some View {
        let valid = (!selectedLTEBands.isEmpty || !selectedNRBands.isEmpty) &&
            selectedLTEBands.isSubset(of: effectiveLockState.supportedLTEBands) &&
            selectedNRBands.isSubset(of: effectiveLockState.supportedNRBands)

        return LiquidCard(padding: 12, spacing: 8, fillHeight: true) {
            HStack {
                PanelHeading(L10n.t("频段锁定矩阵", "Band Lock Matrix"))
                Text(L10n.t("· 已选 \(selectedLTEBands.count) LTE / \(selectedNRBands.count) NR",
                            "· \(selectedLTEBands.count) LTE / \(selectedNRBands.count) NR"))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(LiquidTokens.inkTertiary)
                Spacer()
                Button(effectiveLockState.bandLockEnabled
                       ? L10n.t("保存频段", "Apply")
                       : L10n.t("启用锁频段", "Lock Bands")) {
                    model.setBandLockEnabled(true, selectedLTEBands.sorted(), selectedNRBands.sorted())
                }
                .buttonStyle(LiquidButtonStyle(.primary, size: .xs, pill: true))
                .disabled(!canConfigureLocks || !valid)
                if hasConfirmedLockState {
                    Toggle("", isOn: Binding(
                        get: { effectiveLockState.bandLockEnabled },
                        set: { model.setBandLockEnabled($0, selectedLTEBands.sorted(), selectedNRBands.sorted()) }
                    ))
                    .labelsHidden()
                    .toggleStyle(LiquidSwitchStyle())
                    .disabled(!canConfigureLocks || (!effectiveLockState.bandLockEnabled && !valid))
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
        return VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(LiquidTokens.inkTertiary)
            LazyVGrid(columns: columns, spacing: 5) {
                ForEach(supported, id: \.self) { band in
                    let on = selection.wrappedValue.contains(band)
                    Button {
                        if on { selection.wrappedValue.remove(band) }
                        else { selection.wrappedValue.insert(band) }
                    } label: {
                        Text("\(prefix)\(band)")
                            .font(.system(size: 10.5, weight: on ? .bold : .medium, design: .monospaced))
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
    @Bindable public var model: ShellModel
    @State private var selectedDeviceID: String?
    @State private var glyphs = DeviceGlyphStore()
    @State private var glyphEntries: [String: DeviceGlyph] = [:]
    @State private var editingDevice: ConnectedDevice?
    @State private var removingReservation = false
    @Environment(\.appNotices) private var notices

    public init(model: ShellModel) { self.model = model }

    private var filtered: [ConnectedDevice] {
        guard model.data.isLive else { return [] }
        let q = model.searchQuery.trimmingCharacters(in: .whitespaces)
        return model.devices.filter { device in
            guard model.accessFilter.matches(device) else { return false }
            guard !q.isEmpty else { return true }
            return device.name.localizedCaseInsensitiveContains(q)
                || device.ip.localizedCaseInsensitiveContains(q)
                || (device.mac?.localizedCaseInsensitiveContains(q) ?? false)
                || (device.hostname?.localizedCaseInsensitiveContains(q) ?? false)
        }
    }

    private var selectedDevice: ConnectedDevice? {
        filtered.first { $0.id == selectedDeviceID } ?? filtered.first
    }

    public var body: some View {
        VStack(spacing: 12) {
            // Filter & Search bar
            HStack(spacing: 10) {
                LiquidInput(
                    L10n.t("搜索设备名称、IP 或 MAC…", "Search device name, IP, or MAC…"),
                    text: $model.searchQuery,
                    leadingSymbol: "magnifyingglass",
                    height: 32,
                    pill: true
                )
                .frame(maxWidth: 320)

                LiquidSegmentedControl(
                    items: DeviceAccessFilter.allCases.map { filter in
                        let count = model.data.isLive ? model.devices.filter(filter.matches).count : 0
                        return .init(id: filter, title: model.data.isLive ? "\(filter.title) (\(count))" : filter.title)
                    },
                    selection: $model.accessFilter,
                    height: 32
                )
                .frame(maxWidth: 420)

                Spacer()
            }
            .padding(.horizontal, 16)

            // Master List + Inspector Split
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
                HStack(alignment: .top, spacing: 14) {
                    // Client Table Card
                    LiquidCard(padding: 0, spacing: 0) {
                        HStack(spacing: 6) {
                            Text(L10n.t("终端设备", "Device"))
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text("IP / MAC")
                                .frame(width: 114, alignment: .leading)
                            Text(L10n.t("接入", "Link"))
                                .frame(width: 60, alignment: .center)
                            Text(L10n.t("在线时长", "Online"))
                                .frame(width: 52, alignment: .trailing)
                        }
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(LiquidTokens.inkTertiary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)

                        LiquidSeparator()

                        if filtered.isEmpty {
                            LiquidEmptyState(
                                symbol: "magnifyingglass",
                                title: L10n.t("没有匹配的设备", "No Matching Devices"),
                                subtitle: L10n.t("尝试调整搜索关键词或接入类型筛选。", "Try another query or connection filter.")
                            )
                        } else {
                            ScrollView(.vertical) {
                                LazyVStack(spacing: 0) {
                                    ForEach(filtered) { device in
                                        desktopDeviceRow(device)
                                        if device.id != filtered.last?.id {
                                            LiquidSeparator(leadingInset: 48, trailingInset: 10)
                                        }
                                    }
                                }
                                .padding(6)
                            }
                            .scrollIndicators(.automatic)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    // Right Inspector Pane
                    deviceInspector
                        .frame(width: 248)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }
        }
        .onAppear { glyphEntries = glyphs.all() }
        .sheet(item: $editingDevice) { device in
            DHCPReservationEditor(
                device: device,
                existingReservation: reservation(for: device),
                isLive: model.data.isLive,
                onSave: model.reserveIP
            )
        }
    }

    private func desktopDeviceRow(_ device: ConnectedDevice) -> some View {
        let isSelected = selectedDevice?.id == device.id
        let reserved = reservation(for: device) != nil
        let style = DeviceRow.accessStyle(for: device.access)
        let symbol = glyphs.glyph(for: device, in: glyphEntries)?.symbol ?? device.systemSymbol
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)

        return Button {
            selectedDeviceID = device.id
        } label: {
            HStack(spacing: 6) {
                HStack(spacing: 9) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(style.iconBackground)
                            .frame(width: 29, height: 29)
                        Image(systemName: symbol)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(style.foreground)
                    }
                    VStack(alignment: .leading, spacing: 1.5) {
                        HStack(spacing: 5) {
                            Text(device.name)
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(LiquidTokens.ink)
                                .lineLimit(1)
                            if reserved {
                                LiquidBadge(L10n.t("固定 IP", "Static"), tone: .signal, symbol: "pin.fill", compact: true)
                            }
                        }
                        if let host = device.hostname, !host.isEmpty, host != device.name {
                            Text(host)
                                .font(.system(size: 10, weight: .regular))
                                .foregroundStyle(LiquidTokens.inkTertiary)
                                .lineLimit(1)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(device.ip)
                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(LiquidTokens.ink)
                        .lineLimit(1)
                    if let mac = device.mac, !mac.isEmpty {
                        Text(mac.uppercased())
                            .font(.system(size: 9.5, weight: .regular, design: .monospaced))
                            .foregroundStyle(LiquidTokens.inkTertiary)
                            .lineLimit(1)
                    }
                }
                .frame(width: 114, alignment: .leading)

                LiquidBadge(DeviceRow.accessTitle(for: device.access), tone: style.badgeTone, compact: true)
                    .frame(width: 60, alignment: .center)

                Text(DeviceRow.onlineText(device.onlineSeconds) ?? "—")
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(LiquidTokens.inkSecondary)
                    .frame(width: 52, alignment: .trailing)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .background(isSelected ? LiquidTokens.signalFill : .clear, in: shape)
            .overlay(shape.strokeBorder(isSelected ? LiquidTokens.signalBorder : .clear, lineWidth: 0.75))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(L10n.t("复制 IP 地址", "Copy IP Address")) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(device.ip, forType: .string)
            }
            if let mac = device.mac, !mac.isEmpty {
                Button(L10n.t("复制 MAC 地址", "Copy MAC Address")) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(mac, forType: .string)
                }
                Divider()
                Button(reserved ? L10n.t("修改固定 IP…", "Edit Static IP…") : L10n.t("设置固定 IP…", "Assign Static IP…")) {
                    editingDevice = device
                }
                if reserved {
                    Button(L10n.t("取消固定 IP", "Remove Static IP"), role: .destructive) {
                        removeReservation(device)
                    }
                }
            }
        }
    }

    @ViewBuilder private var deviceInspector: some View {
        if let device = selectedDevice {
            let style = DeviceRow.accessStyle(for: device.access)
            let symbol = glyphs.glyph(for: device, in: glyphEntries)?.symbol ?? device.systemSymbol
            let existing = reservation(for: device)
            let canReserve = model.reserveIP != nil && device.mac?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false

            LiquidCard(padding: 14, spacing: 12) {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(style.iconBackground)
                            .frame(width: 42, height: 42)
                        Image(systemName: symbol)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(style.foreground)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(device.name)
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundStyle(LiquidTokens.ink)
                            .lineLimit(2)
                        LiquidBadge(DeviceRow.accessTitle(for: device.access), tone: style.badgeTone, compact: true)
                    }
                }

                LiquidSeparator()

                VStack(alignment: .leading, spacing: 8) {
                    inspectorRow(L10n.t("IP 地址", "IP Address"), device.ip, copyable: true)
                    inspectorRow("MAC", device.mac?.uppercased() ?? "—", copyable: device.mac != nil)
                    inspectorRow(L10n.t("在线时长", "Online Time"), DeviceRow.onlineText(device.onlineSeconds) ?? "—")
                    inspectorRow(L10n.t("DHCP 绑定", "Static IP"), existing?.ip ?? L10n.t("动态分配", "Dynamic"))
                }

                LiquidSeparator()

                // Quick icon glyph customizer
                VStack(alignment: .leading, spacing: 6) {
                    Text(L10n.t("自定义设备图标", "Device Icon"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(LiquidTokens.inkSecondary)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 5), spacing: 5) {
                        ForEach(DeviceGlyph.allCases, id: \.self) { g in
                            let active = glyphs.glyph(for: device, in: glyphEntries) == g
                            Button {
                                glyphs.assign(active ? nil : g, to: device)
                                glyphEntries = glyphs.all()
                            } label: {
                                Image(systemName: g.symbol)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(active ? LiquidTokens.signalInk : LiquidTokens.inkSecondary)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 28)
                                    .background(active ? LiquidTokens.signalFill : LiquidTokens.well.opacity(0.6),
                                                in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .strokeBorder(active ? LiquidTokens.signalBorder : .clear, lineWidth: 0.85))
                            }
                            .buttonStyle(.plain)
                            .help(g.title)
                        }
                    }
                }

                Spacer(minLength: 4)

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
        } else {
            LiquidCard(padding: 16, spacing: 8) {
                LiquidEmptyState(
                    symbol: "sidebar.right",
                    title: L10n.t("选择设备查看详情", "Select a Device"),
                    subtitle: L10n.t("点击左侧任意终端查看 MAC、定制图标或配置静态 IP。", "Click a client to inspect details, customize icons, or assign a static IP.")
                )
            }
        }
    }

    private func inspectorRow(_ label: String, _ value: String, copyable: Bool = false) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(LiquidTokens.inkSecondary)
            Spacer()
            Text(value)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(LiquidTokens.ink)
                .lineLimit(1)
                .textSelection(.enabled)
            if copyable {
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(value, forType: .string)
                    notices?.show(L10n.t("已复制 \(value)", "Copied \(value)"), tone: .info)
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 9.5))
                        .foregroundStyle(LiquidTokens.inkTertiary)
                }
                .buttonStyle(.plain)
            }
        }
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

// MARK: - 3. Desktop Unified Router & Network Workspace (Merged Controls + DDNS + Port Forwarding + DHCP)

public struct DesktopRouterNetworkView: View {
    @Bindable public var model: ShellModel

    @State private var showDisabledWiFi = false
    @State private var draftTime = "04:30"
    @State private var draftWeekday = "Everyday"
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
        Group {
            if model.data.isLive {
                ScrollView(.vertical) {
                    VStack(spacing: 10) {
                        // Row 1 (Full Width): Unified Uplink Mode + WAN Interface Ribbon
                        uplinkAndWANRibbon

                        // Row 2 (50 / 50 Equal Height): Wi-Fi Broadcasts | Hardware, Thermal & Reboot
                        HStack(alignment: .top, spacing: 10) {
                            wifiCard
                                .frame(maxWidth: .infinity)
                            hardwareAndRebootCard
                                .frame(maxWidth: .infinity)
                        }
                        .fixedSize(horizontal: false, vertical: true)

                        // Row 3 (50 / 50 Equal Height): Dynamic DNS | Port Forwarding
                        HStack(alignment: .top, spacing: 10) {
                            ddnsColumn
                                .frame(maxWidth: .infinity)
                            portMappingColumn
                                .frame(maxWidth: .infinity)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 0)
                    .padding(.bottom, 12)
                }
                .scrollIndicators(.automatic)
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
        .onAppear { syncDraft() }
        .onChange(of: model.settings) { _, _ in syncDraft() }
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

    private func syncDraft() {
        let normalized = ControlsPage.normalizedSchedule(from: settings)
        draftTime = normalized.time
        draftWeekday = normalized.weekday
    }

    private var uplinkAndWANRibbon: some View {
        let active = settings?.activeUplink
        let cellularIP = model.data.wanAddress ?? "—"
        let ethIP = model.data.ethernetAddress ?? (model.data.ethernetConnected ? L10n.t("已连接", "Connected") : L10n.t("未接入", "Unplugged"))
        let gateway = model.lanAddress.isEmpty ? model.draftAddress : model.lanAddress

        return LiquidCard(padding: 0, spacing: 0) {
            HStack(spacing: 0) {
                // Left: Uplink Mode switcher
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
                                        Text(isActive ? L10n.t("当前激活", "Active") : L10n.t("可切换", "Available"))
                                            .font(.system(size: 9, weight: .medium))
                                            .foregroundStyle(isActive ? LiquidTokens.inkSecondary : LiquidTokens.inkTertiary)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 9)
                                .padding(.vertical, 7)
                                .frame(maxWidth: .infinity)
                                .background(isActive ? LiquidTokens.signalFill : LiquidTokens.well.opacity(0.45), in: shape)
                                .overlay(shape.strokeBorder(isActive ? LiquidTokens.signalBorder : LiquidTokens.border, lineWidth: isActive ? 1.1 : 0.75))
                            }
                            .buttonStyle(.plain)
                            .disabled(busy || settings == nil)
                        }
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)

                Rectangle().fill(LiquidTokens.border).frame(width: 0.75)

                // Right: 3-column WAN / Gateway strip
                HStack(spacing: 0) {
                    wanCell(L10n.t("蜂窝 WAN", "Cellular WAN"), cellularIP, active: model.data.wanAddress != nil)
                    Rectangle().fill(LiquidTokens.border).frame(width: 0.75)
                    wanCell(L10n.t("以太网 WAN", "Ethernet WAN"), ethIP, active: model.data.ethernetAddress != nil)
                    Rectangle().fill(LiquidTokens.border).frame(width: 0.75)
                    wanCell(L10n.t("本地网关", "Gateway"), gateway.isEmpty ? "—" : gateway, active: !gateway.isEmpty)
                }
                .frame(width: 306)
            }
            .fixedSize(horizontal: false, vertical: true)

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
                    }
                }
                .padding(10)
            }
        }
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
                .minimumScaleFactor(0.75)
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
                    set: { model.saveReboot($0, normalized.time, normalized.weekday) }
                ))
                .labelsHidden()
                .toggleStyle(LiquidSwitchStyle())
                .disabled(busy || settings == nil)
                LiquidInput("04:30", text: $draftTime, monospaced: true, height: 25)
                    .frame(width: 66)
                LiquidSelect(options: ControlsPage.weekdayOptions, selection: $draftWeekday, fullWidth: true, height: 25)
            }

            if !valid {
                LiquidAlert(.destructive, message: L10n.t("请输入 HH:mm 格式时间（例如 04:30）。", "Use HH:mm format (e.g. 04:30)."))
            } else if dirty {
                HStack {
                    Spacer()
                    Button(L10n.t("重置", "Reset")) { syncDraft() }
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

    private var ddnsColumn: some View {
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
            if model.ddnsEntries.isEmpty {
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
            } else {
                VStack(spacing: 0) {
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
            }
        }
    }

    private var portMappingColumn: some View {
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
            if model.portMappings.isEmpty {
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
            } else {
                VStack(spacing: 0) {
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
            }
        }
    }
}

// MARK: - 5. Desktop Two-Pane Split SMS

public struct DesktopSMSView: View {
    @Bindable public var model: ShellModel
    @State private var composingNew = false
    @State private var searchText = ""

    public init(model: ShellModel) { self.model = model }

    private var filteredThreads: [SMSThread] {
        let q = searchText.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return model.threads }
        return model.threads.filter {
            $0.phone.localizedCaseInsensitiveContains(q) || $0.preview.localizedCaseInsensitiveContains(q)
        }
    }

    private var activeThread: SMSThread? {
        guard model.data.isLive else { return nil }
        if composingNew {
            let trimmed = model.draftNumber.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : model.threads.first { $0.phone == trimmed }
        }
        if let id = model.selectedThreadID, let match = model.threads.first(where: { $0.id == id }) {
            return match
        }
        return model.threads.first
    }

    public var body: some View {
        Group {
            if !model.data.isLive {
                LiquidEmptyState(
                    symbol: "wifi.slash",
                    title: L10n.t("设备已断开连接", "Device Disconnected"),
                    subtitle: L10n.t("连接路由器后可同步和收发 SIM 卡短信。", "Connect to your CPE to read and send SIM SMS.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(spacing: 12) {
                    // Left thread list pane
                    LiquidCard(padding: 10, spacing: 8) {
                        HStack(spacing: 6) {
                            LiquidInput(
                                L10n.t("搜索号码或内容…", "Search messages…"),
                                text: $searchText,
                                leadingSymbol: "magnifyingglass",
                                height: 29,
                                pill: true
                            )
                            Button {
                                composingNew = true
                                model.selectedThreadID = nil
                                model.draftNumber = ""
                                model.draftBody = ""
                                model.replyBody = ""
                            } label: {
                                Image(systemName: "square.and.pencil")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(LiquidTokens.signalInk)
                            }
                            .buttonStyle(LiquidButtonStyle(.glass, size: .icon, pill: true))
                            .help(L10n.t("新建短信", "New Message"))
                        }

                        if filteredThreads.isEmpty {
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
                                            composingNew = false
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
                    .frame(width: 244)

                    // Right live chat pane
                    LiquidCard(padding: 0, spacing: 0) {
                        chatHeader
                        LiquidSeparator()

                        ScrollViewReader { proxy in
                            ScrollView(.vertical) {
                                if let thread = activeThread, !thread.messages.isEmpty {
                                    LazyVStack(spacing: 11) {
                                        ForEach(thread.messages) { msg in
                                            SMSMessageBubble(message: msg, timeText: SMSFormatting.shortTime(msg.date))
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
                            .task(id: activeThread.map { "\($0.id):\($0.messages.last?.id ?? "")" }) {
                                await Task.yield()
                                if let last = activeThread?.messages.last {
                                    proxy.scrollTo(last.id, anchor: .bottom)
                                }
                            }
                        }

                        chatComposer
                            .padding(12)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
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
                Button(L10n.t("取消", "Cancel")) { composingNew = false }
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
        let textBinding = Binding<String>(
            get: { composingNew ? model.draftBody : model.replyBody },
            set: { val in
                model.replyBody = val
                model.draftBody = val
            }
        )
        let body = textBinding.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let targetPhone = (composingNew ? model.draftNumber : (activeThread?.phone ?? "")).trimmingCharacters(in: .whitespacesAndNewlines)
        let canSend = model.data.isLive && !model.smsBusy && !body.isEmpty && !targetPhone.isEmpty

        return HStack(spacing: 8) {
            TextField(targetPhone.isEmpty
                      ? L10n.t("输入短信内容…", "Write a message…")
                      : L10n.t("发送给 \(targetPhone)…", "Message \(targetPhone)…"),
                      text: textBinding)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .foregroundStyle(LiquidTokens.ink)
                .onSubmit { send(body: body) }

            Text(L10n.t("\(textBinding.wrappedValue.count) 字", "\(textBinding.wrappedValue.count) chars"))
                .font(.system(size: 10, weight: .medium).monospacedDigit())
                .foregroundStyle(LiquidTokens.inkTertiary)

            Button { send(body: body) } label: {
                if model.smsBusy {
                    ProgressView().controlSize(.mini)
                } else {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 11.5, weight: .bold))
                }
            }
            .buttonStyle(LiquidButtonStyle(.primary, size: .icon, pill: true))
            .disabled(!canSend)
        }
        .padding(.leading, 14)
        .padding(.trailing, 5)
        .frame(height: 38)
        .liquidGlass(in: Capsule(style: .circular), fallbackFill: LiquidTokens.cardProminent, shadowRadius: 6)
    }

    private func send(body: String) {
        guard model.data.isLive, !model.smsBusy, !body.isEmpty else { return }
        if let thread = activeThread {
            model.replyBody = body
            model.sendReply(thread, body)
            composingNew = false
        } else {
            model.draftBody = body
            model.sendSMS()
            composingNew = false
        }
    }
}

// MARK: - 5. Tightly Fitted macOS Settings & About Sheet (⌘,)

public struct DesktopSettingsSheet: View {
    public enum Route: Equatable, Sendable {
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

    @Bindable public var model: ShellModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var route: Route
    @State private var manualTab: ManualModeTab = .light
    @State private var themeRevision: Int = LiquidTokens.themeRevision

    public init(model: ShellModel, initialRoute: Route = .main) {
        self.model = model
        _route = State(initialValue: initialRoute)
    }

    public var body: some View {
        VStack(spacing: 0) {
            sheetHeader
            LiquidSeparator()

            Group {
                switch route {
                case .main:
                    mainSettingsContent
                case .theme:
                    themeSelectionContent
                case .manual:
                    manualColorStudioContent
                }
            }
            .padding(14)
        }
        .frame(width: 680)
        .background(LiquidTokens.canvasOpaque)
        .id(themeRevision)
        .onAppear {
            manualTab = colorScheme == .dark ? .dark : .light
        }
        .onReceive(NotificationCenter.default.publisher(for: .appThemePresetDidChange).receive(on: RunLoop.main)) { _ in
            themeRevision = LiquidTokens.themeRevision
        }
    }

    // MARK: - Sheet Navigation Header (Level 1 / 2 / 3)

    private var sheetHeader: some View {
        HStack(spacing: 8) {
            if route != .main {
                Button {
                    withAnimation(Theme.snap) {
                        route = route == .manual ? .theme : .main
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 10.5, weight: .bold))
                        Text(route == .manual ? L10n.t("外观与主题", "Theme") : L10n.t("设置", "Settings"))
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                }
                .buttonStyle(LiquidButtonStyle(.glass, size: .xs, pill: true))
            }

            Text(headerTitle)
                .font(.system(size: 14.5, weight: .bold))
                .foregroundStyle(LiquidTokens.ink)

            Spacer()

            Button(L10n.t("完成", "Done")) {
                model.desktopSettingsPresented = false
                dismiss()
            }
            .buttonStyle(LiquidButtonStyle(.primary, size: .xs, pill: true))
            .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
    }

    private var headerTitle: String {
        switch route {
        case .main: L10n.t("设置与关于", "Settings & About")
        case .theme: L10n.t("外观与主题", "Appearance & Theme")
        case .manual: L10n.t("手动调色模式", "Manual Color Studio")
        }
    }

    // MARK: - Level 1: 3 Independent Vertical Sections (About, Interface & Theme, Session & Credentials)

    private var mainSettingsContent: some View {
        VStack(spacing: 10) {
            aboutCard
            interfaceAndThemeCard
            sessionAndCredentialsCard
        }
    }

    private var aboutCard: some View {
        let version = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.1"
        return LiquidCard(padding: 14, spacing: 0) {
            HStack(spacing: 14) {
                AppBrandLogo(size: 46)
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 7) {
                        Text("FiberHome CPE Manager")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(LiquidTokens.ink)
                        LiquidBadge("v\(version)", tone: .signal, compact: true)
                        LiquidBadge("macOS 27", tone: .neutral, compact: true)
                    }
                    Text(L10n.t("纯本地局域网通信，无任何云端遥测。路由器凭据仅在勾选时安全存入本机 macOS 钥匙串。",
                                "Pure local LAN communication with zero telemetry. Router credentials stay safely in macOS Keychain."))
                        .font(.system(size: 11))
                        .foregroundStyle(LiquidTokens.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var interfaceAndThemeCard: some View {
        let swatches = LiquidTokens.swatchColors(for: model.themePreset, custom: model.customThemeColors)
        return LiquidCard(padding: 14, spacing: 11) {
            PanelHeading(L10n.t("界面与主题", "Interface & Theme"))

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(L10n.t("主题配色", "Theme Palette"))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(LiquidTokens.ink)
                        LiquidBadge(model.themePreset.title, tone: .signal, compact: true)
                    }
                    HStack(spacing: 8) {
                        HStack(spacing: -3) {
                            swatchDot(swatches.canvas)
                            swatchDot(swatches.pastel)
                            swatchDot(swatches.solid)
                            swatchDot(swatches.analog)
                        }
                        Text(model.themePreset.subtitle)
                            .font(Theme.footnote)
                            .foregroundStyle(LiquidTokens.inkSecondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                Button {
                    withAnimation(Theme.snap) { route = .theme }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "paintpalette.fill")
                            .font(.system(size: 11, weight: .semibold))
                        Text(L10n.t("主题与手动调色", "Themes & Studio"))
                            .font(.system(size: 11.5, weight: .semibold))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(LiquidTokens.inkTertiary)
                    }
                }
                .buttonStyle(LiquidButtonStyle(.glass, size: .sm, pill: true))
            }

            LiquidSeparator()

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.t("界面语言", "Display Language"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(LiquidTokens.ink)
                    Text(L10n.t("切换语言后桌面窗口与小组件将即时生效。",
                                "Applies immediately across the desktop window and widgets."))
                        .font(Theme.footnote)
                        .foregroundStyle(LiquidTokens.inkSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                LanguageSwitcher(compact: true)
                    .frame(width: 214)
            }
        }
    }

    private var sessionAndCredentialsCard: some View {
        LiquidCard(padding: 14, spacing: 10) {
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
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.t("路由器管理地址", "Router Gateway"))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(LiquidTokens.inkTertiary)
                    Text(model.lanAddress.isEmpty ? model.draftAddress : model.lanAddress)
                        .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(LiquidTokens.ink)
                }
                Spacer(minLength: 8)
                HStack(spacing: 8) {
                    Button(action: model.reloginAction) {
                        Label(L10n.t("重新登录", "Sign In"), systemImage: "person.badge.key")
                    }
                    .buttonStyle(LiquidButtonStyle(.glass, size: .sm, pill: true))

                    Button(action: model.forgetCredentialAction) {
                        Label(L10n.t("清除已保存密码", "Forget Key"), systemImage: "key.slash")
                    }
                    .buttonStyle(LiquidButtonStyle(.destructiveGlass, size: .sm, pill: true))
                }
            }
        }
    }

    // MARK: - Level 2: Dedicated Theme Selection Page (4 Presets + Manual Studio Entry)

    private var themeSelectionContent: some View {
        VStack(spacing: 10) {
            // 2×2 symmetrical grid of 4 built-in presets
            HStack(alignment: .top, spacing: 10) {
                themePresetTile(.chatGPTGlass)
                themePresetTile(.mistBlue)
            }
            .fixedSize(horizontal: false, vertical: true)

            HStack(alignment: .top, spacing: 10) {
                themePresetTile(.warmOat)
                themePresetTile(.quietQuartz)
            }
            .fixedSize(horizontal: false, vertical: true)

            // Dedicated drill-in row to Level 3: Manual Color Studio
            let customSwatches = LiquidTokens.swatchColors(for: .custom, custom: model.customThemeColors)
            let isCustom = model.themePreset == .custom
            LiquidCard(padding: 13, spacing: 8) {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(isCustom ? LiquidTokens.signalFill : LiquidTokens.well)
                            .frame(width: 34, height: 34)
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(isCustom ? LiquidTokens.signalInk : LiquidTokens.inkSecondary)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(L10n.t("手动调色模式", "Manual Color Studio"))
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundStyle(LiquidTokens.ink)
                            if isCustom {
                                LiquidBadge(L10n.t("使用中", "Active"), tone: .signal, compact: true)
                            }
                        }
                        Text(L10n.t("分别自定义浅色与深色模式下的全部 14 项界面色彩。",
                                    "Fine-tune all 14 Light & Dark UI color tokens with live preview."))
                            .font(Theme.footnote)
                            .foregroundStyle(LiquidTokens.inkSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    HStack(spacing: -3) {
                        swatchDot(customSwatches.canvas)
                        swatchDot(customSwatches.pastel)
                        swatchDot(customSwatches.solid)
                        swatchDot(customSwatches.analog)
                    }
                    Button {
                        withAnimation(Theme.snap) { route = .manual }
                    } label: {
                        HStack(spacing: 4) {
                            Text(L10n.t("自定义色彩", "Customize"))
                            Image(systemName: "chevron.right")
                                .font(.system(size: 9.5, weight: .bold))
                        }
                    }
                    .buttonStyle(LiquidButtonStyle(.primary, size: .xs, pill: true))
                }
            }
        }
    }

    private func themePresetTile(_ preset: AppThemePreset) -> some View {
        let selected = model.themePreset == preset
        let swatches = LiquidTokens.swatchColors(for: preset)
        let shape = RoundedRectangle(cornerRadius: LiquidTokens.Radius.card, style: .continuous)

        return Button {
            model.themePreset = preset
            model.setThemePreset(preset)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    HStack(spacing: -3) {
                        swatchDot(swatches.canvas, size: 15)
                        swatchDot(swatches.pastel, size: 15)
                        swatchDot(swatches.solid, size: 15)
                        swatchDot(swatches.analog, size: 15)
                    }
                    Spacer()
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

                VStack(alignment: .leading, spacing: 2) {
                    Text(preset.title)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(LiquidTokens.ink)
                    Text(preset.subtitle)
                        .font(Theme.footnote)
                        .foregroundStyle(LiquidTokens.inkSecondary)
                        .lineLimit(1)
                }
            }
            .padding(13)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(selected ? LiquidTokens.signalFill : LiquidTokens.card, in: shape)
            .overlay(shape.strokeBorder(selected ? LiquidTokens.signal : LiquidTokens.border, lineWidth: selected ? 1.4 : 0.75))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Level 3: Manual Color Studio (All 14 Tokens for Light & Dark)

    private var manualColorStudioContent: some View {
        VStack(spacing: 10) {
            // Mode bar: Light/Dark editor + Import from Preset + Reset
            HStack(spacing: 8) {
                LiquidSegmentedControl(
                    items: ManualModeTab.allCases.map { .init(id: $0, title: $0.title) },
                    selection: $manualTab,
                    height: 28
                )
                .frame(width: 186)

                Spacer()

                Menu {
                    ForEach(AppThemePreset.builtInCases) { preset in
                        Button(L10n.t("导入「\(preset.title)」色板", "Import \(preset.title)")) {
                            let exported = LiquidThemePalette.exportCustomColors(from: preset)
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
                    .padding(.horizontal, 10)
                    .frame(height: 26)
                    .background(LiquidTokens.glassCapsule, in: Capsule())
                    .overlay(Capsule().strokeBorder(LiquidTokens.borderStrong, lineWidth: 0.75))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                Button {
                    let defaults = CustomThemeColors()
                    model.customThemeColors = defaults
                    model.themePreset = .custom
                    model.setCustomThemeColors(defaults)
                } label: {
                    Text(L10n.t("恢复默认", "Reset"))
                }
                .buttonStyle(LiquidButtonStyle(.ghost, size: .xs, pill: true))
            }

            // 50/50 Equal-Height 2-Column Token Grid (7 tokens left | 7 tokens right = all 14 tokens)
            HStack(alignment: .top, spacing: 10) {
                LiquidCard(padding: 11, spacing: 5, fillHeight: true) {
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
                .frame(maxWidth: .infinity)

                LiquidCard(padding: 11, spacing: 5, fillHeight: true) {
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
                .frame(maxWidth: .infinity)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func manualColorRow(_ label: String, keyPath: WritableKeyPath<CustomThemeModeColors, UInt32>) -> some View {
        let modeColors = manualTab == .light ? model.customThemeColors.light : model.customThemeColors.dark
        let currentHex = modeColors[keyPath: keyPath]
        let binding = Binding<Color>(
            get: { LiquidTokens.color(fromHex: currentHex) },
            set: { newColor in
                let rgb = LiquidTokens.hex(from: newColor)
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

        return HStack(spacing: 10) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(LiquidTokens.ink)
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(LiquidTokens.hexString(currentHex))
                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(LiquidTokens.inkSecondary)
                .frame(width: 58, alignment: .trailing)
            ColorPicker("", selection: binding, supportsOpacity: false)
                .labelsHidden()
                .fixedSize()
        }
        .frame(height: 24)
    }

    private func swatchDot(_ color: Color, size: CGFloat = 13) -> some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .overlay(Circle().strokeBorder(LiquidTokens.borderStrong, lineWidth: 0.75))
    }
}
