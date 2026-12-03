import SwiftUI
import FHCPECore

/// Base stations, carrier components, and radio lock configuration in one scrolling shadcn page.
public struct CellularDetailPage: View {
    public let data: PageData
    public let cells: [CellRecord]
    public let lockMode: LockMode
    public let lockBusy: Bool
    public let onBack: () -> Void
    public let onRefreshCells: () -> Void
    public let onLockCurrent: (CellRecord?) -> Void
    public let lockState: RadioLockState?
    public let onSetCellLockEnabled: ((Bool) -> Void)?
    public let onSetBandLockEnabled: ((Bool, [Int], [Int]) -> Void)?
    public let onAddLockedCell: ((LockedCell) -> Void)?
    public let onUpdateLockedCell: ((LockedCell) -> Void)?
    public let onDeleteLockedCell: ((LockedCell) -> Void)?
    public let onDisableLocks: (() -> Void)?

    public var initialTab = 0
    @State private var selection: String?
    @State private var selectedLTEBands: Set<Int> = []
    @State private var selectedNRBands: Set<Int> = []
    @State private var cellEditorPresented = false
    @State private var editingCellIndex: Int?
    @State private var editingCellAct = 2
    @State private var editingCellARFCN = ""
    @State private var editingCellPCI = ""

    /// Formats firmware band strings without mangling `"—"` or prefixing LTE bands with `"N"`.
    static func uppercaseBand(_ raw: String, tech: RadioTech? = nil) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != "—", trimmed != "-" else { return "—" }
        let upper = trimmed.uppercased()
        if upper.hasPrefix("N") || upper.hasPrefix("B") { return upper }
        guard upper.allSatisfy(\.isNumber) else { return upper }
        return tech == .lte ? "B\(upper)" : "N\(upper)"
    }

    public init(data: PageData, cells: [CellRecord], lockMode: LockMode, lockBusy: Bool,
                onBack: @escaping () -> Void, onRefreshCells: @escaping () -> Void,
                onLockCurrent: @escaping (CellRecord?) -> Void,
                initialTab: Int = 0, lockState: RadioLockState? = nil,
                onSetCellLockEnabled: ((Bool) -> Void)? = nil,
                onSetBandLockEnabled: ((Bool, [Int], [Int]) -> Void)? = nil,
                onAddLockedCell: ((LockedCell) -> Void)? = nil,
                onUpdateLockedCell: ((LockedCell) -> Void)? = nil,
                onDeleteLockedCell: ((LockedCell) -> Void)? = nil,
                onDisableLocks: (() -> Void)? = nil) {
        self.data = data; self.cells = cells; self.lockMode = lockMode; self.lockBusy = lockBusy
        self.initialTab = initialTab
        self.onBack = onBack; self.onRefreshCells = onRefreshCells; self.onLockCurrent = onLockCurrent
        self.lockState = lockState; self.onSetCellLockEnabled = onSetCellLockEnabled
        self.onSetBandLockEnabled = onSetBandLockEnabled; self.onAddLockedCell = onAddLockedCell
        self.onUpdateLockedCell = onUpdateLockedCell; self.onDeleteLockedCell = onDeleteLockedCell
        self.onDisableLocks = onDisableLocks
    }

    public var body: some View {
        VStack(spacing: 0) {
            SubpageBar(title: L10n.t("基站与小区", "Cellular Details"), onBack: onBack)
            detailContent
                .frame(maxHeight: .infinity, alignment: .top)
                .onAppear { loadBandDrafts() }
        }
        .onChange(of: lockState) { _, _ in loadBandDrafts() }
        .onChange(of: data.isLive) { _, live in
            if !live {
                cellEditorPresented = false; selection = nil
                editingCellIndex = nil; editingCellARFCN = ""; editingCellPCI = ""
                selectedLTEBands = []; selectedNRBands = []
            }
        }
        .sheet(isPresented: $cellEditorPresented) { cellEditor }
    }

    // MARK: - Carrier Components

    private var carrierAggregation: some View {
        let carriers = data.isLive ? (data.snapshot?.carriers ?? []) : []
        let primary = carriers.first { $0.role == .primary }
        let secondaries = carriers.filter { $0.role == .secondary && $0.isPresent }
        let label = data.snapshot?.carrierAggregationLabel ?? L10n.t("单载波 PCC", "Single Carrier")
        return VStack(alignment: .leading, spacing: 6) {
            PanelHeading(
                L10n.t("载波聚合状态", "Carrier Aggregation"),
                trailing: data.isLive
                    ? (secondaries.isEmpty ? L10n.t("单载波 · 未激活 SCC", "1CC · No Active SCC") : label)
                    : "—"
            )
            ShadcnCard(padding: 9, spacing: 6) {
                if data.isLive {
                    carrierRow(badge: "PCC", name: L10n.t("主载波", "Primary"),
                               component: primary, fallback: primaryFallback, isPrimary: true)
                    ForEach(secondaries) { component in
                        ShadcnSeparator()
                        carrierRow(badge: "SCC\(component.index)", name: L10n.t("辅载波", "Secondary"),
                                   component: component, fallback: "—", isPrimary: false)
                    }
                } else {
                    HStack {
                        Text(L10n.t("当前载波", "Active Carrier"))
                            .foregroundStyle(ShadcnTokens.mutedForeground)
                        Spacer()
                        Text("—")
                            .foregroundStyle(ShadcnTokens.subtleForeground)
                    }
                    .font(.system(size: 11, weight: .medium))
                }
            }
        }
    }

    private var primaryFallback: String {
        let band = data.bandText == "—" ? nil : data.bandText
        let arfcnPrefix = L10n.t("频点", "ARFCN")
        let parts = [data.network, band, data.radio.pci.map { "PCI \($0)" },
                     data.radio.arfcn.map { "\(arfcnPrefix) \($0)" }]
            .compactMap { $0 }
        return parts.isEmpty ? "—" : parts.joined(separator: " · ")
    }

    private func carrierRow(badge: String, name: String, component: CarrierComponent?,
                            fallback: String, isPrimary: Bool) -> some View {
        HStack(spacing: 6) {
            ShadcnBadge(badge, variant: isPrimary ? .accent : .success, compact: true)
            Text(name)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(ShadcnTokens.foreground)
                .fixedSize()
            Spacer(minLength: 4)
            if let component {
                let bandText = component.band.map { Self.uppercaseBand($0, tech: data.snapshot?.activeTech) } ?? "—"
                let pciText = component.pci.map { "PCI \($0)" } ?? "—"
                let arfcnText = component.arfcn.map { "\(L10n.t("频点", "ARFCN")) \($0)" } ?? "—"
                Text("\(bandText) · \(pciText) · \(arfcnText)")
                    .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(ShadcnTokens.mutedForeground)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            } else {
                Text(fallback)
                    .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(ShadcnTokens.mutedForeground)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            StatusDot(.positive, size: 5.5)
        }
    }

    // MARK: - Supplemental RF

    private var supplementalParameters: some View {
        VStack(alignment: .leading, spacing: 6) {
            PanelHeading(L10n.t("补充射频参数", "Supplemental RF"))
            ShadcnCard(padding: 9, spacing: 0) {
                HStack(spacing: 8) {
                    StatCell(label: L10n.t("发射功率", "TX Power"), value: FieldFormat.dbm(data.radio.power),
                             valueFont: .system(size: 12, weight: .semibold).monospacedDigit())
                    if let scs = reportedValue(data.radio.scs) {
                        StatCell(label: "SCS", value: scs,
                                 valueFont: .system(size: 12, weight: .semibold).monospacedDigit())
                    }
                    if let mimo = reportedValue(data.radio.mimo) {
                        StatCell(label: "MIMO", value: mimo,
                                 valueFont: .system(size: 12, weight: .semibold).monospacedDigit())
                    }
                }
            }
        }
    }

    private func reportedValue(_ raw: String?) -> String? {
        guard let value = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty, value != "-", value != "—" else { return nil }
        return value
    }

    private var servingCell: CellRecord? {
        data.isLive ? cells.first { $0.state == .serving } : nil
    }

    // MARK: - Base Stations and Cells

    private var detailContent: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 12) {
                carrierAggregation
                supplementalParameters

                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .center, spacing: 6) {
                        PanelHeading(L10n.t("可发现基站与邻区", "Discoverable Cells"))
                        ShadcnBadge(
                            data.isLive ? L10n.t("\(cells.count) 个", "\(cells.count)") : "—",
                            variant: .secondary,
                            compact: true
                        )
                        Spacer(minLength: 4)
                        Button(action: onRefreshCells) {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 9.5, weight: .semibold))
                                Text(L10n.t("刷新邻区", "Scan"))
                            }
                        }
                        .buttonStyle(ShadcnButtonStyle(.outline, size: .xs))
                        .disabled(!data.isLive)
                    }

                    cellCardsList
                }

                lockSection(current: selectedCell)
            }
            .padding(.horizontal, Theme.contentPadding)
            .padding(.top, 10)
            .padding(.bottom, Theme.contentPadding)
        }
        .scrollIndicators(.automatic)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var selectedCell: CellRecord? {
        guard data.isLive, let selection else { return nil }
        return cells.first { $0.id == selection }
    }

    private var cellCardsList: some View {
        ShadcnCard(padding: 6, spacing: 6) {
            if !data.isLive || cells.isEmpty {
                ShadcnEmptyState(
                    symbol: "antenna.radiowaves.left.and.right.slash",
                    title: data.isLive
                        ? L10n.t("未返回可发现小区", "No Cells Reported")
                        : L10n.t("暂无小区数据", "No Cell Data"),
                    subtitle: data.isLive
                        ? L10n.t("点击刷新以重新扫描服务与邻区基站。", "Click Scan to refresh serving and neighbor cells.")
                        : L10n.t("设备未连接。", "Device is offline.")
                )
            } else {
                ForEach(cells) { cell in
                    cellCardRow(cell)
                }
            }
        }
    }

    private func cellCardRow(_ cell: CellRecord) -> some View {
        let isSelected = selection == cell.id
        let isServing = cell.state == .serving
        let rowShape = RoundedRectangle(cornerRadius: ShadcnTokens.Radius.control, style: .continuous)
        let rsrpNum = MetricFormatter.number(cell.rsrp)
        let rsrpColor = neighborSignalColor(rsrpNum)
        let wellShape = RoundedRectangle(cornerRadius: ShadcnTokens.Radius.chip, style: .continuous)

        return Button {
            selection = isSelected ? nil : cell.id
        } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        StatusDot(isServing ? .positive : .neutral, size: 5.5)
                        Text(cell.state.title)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(isServing ? ShadcnTokens.positiveInk : ShadcnTokens.mutedForeground)
                            .lineLimit(1)
                    }
                    ShadcnBadge(
                        "\(cell.tech.title) · \(Self.uppercaseBand(cell.band, tech: cell.tech))",
                        variant: .accent,
                        compact: true
                    )
                }
                .frame(minWidth: 66, alignment: .leading)

                VStack(alignment: .leading, spacing: 2.5) {
                    Text("PCI \(cell.pci)")
                        .font(.system(size: 12, weight: .bold).monospacedDigit())
                        .foregroundStyle(ShadcnTokens.foreground)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text("\(L10n.t("频点", "ARFCN")) \(cell.channel ?? "—")")
                        .font(.system(size: 10, weight: .medium).monospacedDigit())
                        .foregroundStyle(ShadcnTokens.mutedForeground)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }

                Spacer(minLength: 4)

                HStack(spacing: 5) {
                    VStack(alignment: .trailing, spacing: 1.5) {
                        Text("RSRP")
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(ShadcnTokens.subtleForeground)
                        Text(FieldFormat.dbm(cell.rsrp) ?? "—")
                            .font(.system(size: 10.5, weight: .bold).monospacedDigit())
                            .foregroundStyle(rsrpNum != nil ? rsrpColor : ShadcnTokens.mutedForeground)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .frame(width: 68, alignment: .trailing)
                    .background(ShadcnTokens.muted, in: wellShape)

                    VStack(alignment: .trailing, spacing: 1.5) {
                        Text("SINR")
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(ShadcnTokens.subtleForeground)
                        Text(FieldFormat.db(cell.sinr) ?? "—")
                            .font(.system(size: 10.5, weight: .bold).monospacedDigit())
                            .foregroundStyle(ShadcnTokens.foreground)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .frame(width: 64, alignment: .trailing)
                    .background(ShadcnTokens.muted, in: wellShape)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isSelected ? ShadcnTokens.accentFill : ShadcnTokens.card, in: rowShape)
            .overlay(
                rowShape.strokeBorder(
                    isSelected ? ShadcnTokens.accent : (isServing ? ShadcnTokens.borderStrong : ShadcnTokens.border),
                    lineWidth: isSelected ? 1.5 : 1
                )
            )
            .contentShape(rowShape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(cell.tech.title) \(Self.uppercaseBand(cell.band, tech: cell.tech)) PCI \(cell.pci), \(cell.state.title)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func neighborSignalColor(_ rsrp: Double?) -> Color {
        guard let rsrp else { return ShadcnTokens.subtleForeground }
        if rsrp >= -85 { return ShadcnTokens.positiveInk }
        if rsrp >= -95 { return ShadcnTokens.accentInk }
        if rsrp >= -105 { return ShadcnTokens.warningInk }
        return ShadcnTokens.destructiveInk
    }

    // MARK: - Radio Locks

    private func lockSection(current: CellRecord?) -> some View {
        let target = current ?? servingCell
        let enabled = canConfigureLocks && target.map(Self.isLockableCell) == true
        let lockedList = effectiveLockState.cells
        let resolvedMode = lockState?.mode ?? lockMode
        let hasConflict = lockState?.hasConflict == true
        let statusVariant: ShadcnBadgeVariant = hasConflict
            ? .destructive
            : (resolvedMode.isAutomatic ? .secondary : .accent)

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                PanelHeading(L10n.t("小区锁定与选网策略", "Cell & Band Locking"))
                Spacer(minLength: 4)
                ShadcnBadge(
                    hasConflict ? L10n.t("锁定冲突", "Lock Conflict") : resolvedMode.title,
                    variant: statusVariant,
                    compact: true
                )
            }

            ShadcnCard(padding: 10, spacing: 9) {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("锁小区", "Cell Lock"))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(ShadcnTokens.foreground)
                        Text(L10n.t("使用候选列表，与锁频段互斥", "Uses candidate list; mutually exclusive with Band Lock"))
                            .font(Theme.footnote)
                            .foregroundStyle(ShadcnTokens.mutedForeground)
                    }
                    Spacer(minLength: 4)
                    if hasConfirmedLockState {
                        Toggle(L10n.t("锁小区", "Cell Lock"), isOn: Binding(
                            get: { effectiveLockState.cellLockEnabled },
                            set: { onSetCellLockEnabled?($0) }
                        ))
                        .labelsHidden()
                        .toggleStyle(ShadcnSwitchStyle())
                        .disabled(!canConfigureLocks || onSetCellLockEnabled == nil ||
                                  (!effectiveLockState.cellLockEnabled && lockedList.isEmpty))
                    } else {
                        Text("—").font(.system(size: 11)).foregroundStyle(ShadcnTokens.subtleForeground)
                    }
                }

                ShadcnSeparator()

                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(current == nil
                             ? L10n.t("当前服务小区", "Serving Cell")
                             : L10n.t("已选锁定目标", "Selected Target"))
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(ShadcnTokens.subtleForeground)
                        if let target {
                            Text("\(target.tech.title) · \(Self.uppercaseBand(target.band, tech: target.tech)) · PCI \(target.pci) · \(L10n.t("频点", "ARFCN")) \(target.channel ?? "—")")
                                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                .foregroundStyle(ShadcnTokens.foreground)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        } else {
                            Text(L10n.t("缺少服务小区信息，无法锁定", "Serving cell unavailable"))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(ShadcnTokens.subtleForeground)
                        }
                    }
                    Spacer(minLength: 4)
                    Button(current == nil ? L10n.t("锁定当前", "Lock Serving") : L10n.t("锁定所选", "Lock Target")) {
                        onLockCurrent(target)
                    }
                    .buttonStyle(ShadcnButtonStyle(.primary, size: .sm))
                    .disabled(!enabled)
                }

                ShadcnSeparator()

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(L10n.t(
                            "已配置候选小区 (\(hasConfirmedLockState ? String(lockedList.count) : "—"))",
                            "Lock Candidates (\(hasConfirmedLockState ? String(lockedList.count) : "—"))"
                        ))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(ShadcnTokens.mutedForeground)
                        Spacer()
                        Button {
                            presentCellEditor(nil)
                        } label: {
                            Label(L10n.t("添加", "Add"), systemImage: "plus")
                        }
                        .buttonStyle(ShadcnButtonStyle(.ghost, size: .xs))
                        .disabled(!canConfigureLocks || onAddLockedCell == nil || lockedList.count >= 20)
                    }

                    if !hasConfirmedLockState {
                        Text("—").font(.system(size: 10.5)).foregroundStyle(ShadcnTokens.subtleForeground)
                    } else if lockedList.isEmpty {
                        Text(L10n.t("添加候选小区后即可启用；最多可保存 20 个。",
                                    "Add at least one candidate cell to enable (up to 20)."))
                            .font(Theme.footnote)
                            .foregroundStyle(ShadcnTokens.subtleForeground)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        ForEach(lockedList) { item in
                            HStack(spacing: 6) {
                                ShadcnBadge(item.techTitle, variant: .accent, compact: true)
                                Text("PCI \(item.pciDisplay) · \(L10n.t("频点", "ARFCN")) \(item.arfcn)")
                                    .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                                    .foregroundStyle(ShadcnTokens.foreground)
                                    .lineLimit(1)
                                Spacer()
                                Button {
                                    presentCellEditor(item)
                                } label: {
                                    Image(systemName: "pencil")
                                        .font(.system(size: 10, weight: .semibold))
                                }
                                .buttonStyle(ShadcnButtonStyle(.ghost, size: .iconSm))
                                .help(L10n.t("编辑候选小区", "Edit candidate cell"))
                                .accessibilityLabel(L10n.t("编辑 \(item.techTitle) PCI \(item.pciDisplay)",
                                                           "Edit \(item.techTitle) PCI \(item.pciDisplay)"))
                                .disabled(!canConfigureLocks || onUpdateLockedCell == nil)

                                Button {
                                    onDeleteLockedCell?(item)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 10, weight: .medium))
                                }
                                .buttonStyle(ShadcnButtonStyle(.ghost, size: .iconSm))
                                .help(L10n.t("删除候选小区", "Delete candidate cell"))
                                .accessibilityLabel(L10n.t("删除 \(item.techTitle) PCI \(item.pciDisplay)",
                                                           "Delete \(item.techTitle) PCI \(item.pciDisplay)"))
                                .disabled(!canConfigureLocks || onDeleteLockedCell == nil)
                            }
                        }
                    }
                }
            }

            bandLockPanel

            if let reason = lockState?.configurationBlockedReason {
                ShadcnAlert(.warning, message: reason)
            }
            if effectiveLockState.hasConflict {
                ShadcnAlert(
                    .warning,
                    message: L10n.t("锁小区与锁频段同时开启，请先全部关闭以恢复自动选网。",
                                    "Cell Lock and Band Lock are both enabled. Disable all locks to restore automatic selection.")
                )
            }
            if effectiveLockState.cellLockEnabled || effectiveLockState.bandLockEnabled {
                Button(effectiveLockState.hasConflict
                       ? L10n.t("全部关闭并修复", "Disable All & Fix")
                       : L10n.t("恢复自动选网", "Restore Automatic Selection")) {
                    onDisableLocks?()
                }
                .buttonStyle(ShadcnButtonStyle(effectiveLockState.hasConflict ? .destructiveOutline : .outline,
                                               size: .sm, fullWidth: true))
                .disabled(!data.isLive || lockBusy || onDisableLocks == nil)
            }
        }
    }

    private var effectiveLockState: RadioLockState {
        if let lockState { return lockState }
        switch lockMode {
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
        hasConfirmedLockState && !lockBusy && effectiveLockState.configurationBlockedReason == nil && !effectiveLockState.hasConflict
    }

    private static func isLockableCell(_ cell: CellRecord) -> Bool {
        (cell.tech == .nr || cell.tech == .lte) &&
        cell.channel?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false &&
        cell.channel.flatMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }.map { (0...875000).contains($0) } == true &&
        Int(cell.pci.trimmingCharacters(in: .whitespacesAndNewlines)).map { (0...2000).contains($0) } == true
    }

    private var bandLockPanel: some View {
        VStack(alignment: .leading, spacing: 6) {
            PanelHeading(L10n.t("频段锁定", "Band Lock"))
            ShadcnCard(padding: 10, spacing: 9) {
                HStack(spacing: 6) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("锁频段", "Enable Band Lock"))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(ShadcnTokens.foreground)
                        Text(L10n.t("开启时自动关闭锁小区", "Automatically turns off Cell Lock"))
                            .font(Theme.footnote)
                            .foregroundStyle(ShadcnTokens.mutedForeground)
                    }
                    Spacer()
                    if hasConfirmedLockState {
                        Toggle(L10n.t("锁频段", "Band Lock"), isOn: Binding(
                            get: { effectiveLockState.bandLockEnabled },
                            set: { enabled in
                                onSetBandLockEnabled?(enabled, selectedLTEBands.sorted(), selectedNRBands.sorted())
                            }
                        ))
                        .labelsHidden()
                        .toggleStyle(ShadcnSwitchStyle())
                        .disabled(!canConfigureLocks || onSetBandLockEnabled == nil ||
                                  (!effectiveLockState.bandLockEnabled && !bandDraftIsValid))
                    } else {
                        Text("—").font(.system(size: 11)).foregroundStyle(ShadcnTokens.subtleForeground)
                    }
                }

                ShadcnSeparator()

                bandChips(label: "4G LTE", selection: $selectedLTEBands, prefix: "B",
                          supported: effectiveLockState.supportedLTEBands)
                bandChips(label: "5G NR", selection: $selectedNRBands, prefix: "N",
                          supported: effectiveLockState.supportedNRBands)

                HStack(alignment: .center, spacing: 8) {
                    Text(L10n.t("点击频段可多选，至少选择一个。", "Select at least one band."))
                        .font(Theme.footnote)
                        .foregroundStyle(ShadcnTokens.subtleForeground)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Button(effectiveLockState.bandLockEnabled
                           ? L10n.t("保存频段", "Apply Bands")
                           : L10n.t("启用锁频段", "Lock Bands")) {
                        onSetBandLockEnabled?(true, selectedLTEBands.sorted(), selectedNRBands.sorted())
                    }
                    .buttonStyle(ShadcnButtonStyle(.primary, size: .xs))
                    .disabled(!canConfigureLocks || onSetBandLockEnabled == nil || !bandDraftIsValid)
                }
            }
        }
    }

    private func bandChips(label: String, selection: Binding<Set<Int>>, prefix: String,
                           supported: [Int]) -> some View {
        let chipShape = RoundedRectangle(cornerRadius: ShadcnTokens.Radius.chip, style: .continuous)
        return VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(ShadcnTokens.mutedForeground)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 48), spacing: 6)], spacing: 6) {
                ForEach(supported, id: \.self) { band in
                    let selected = selection.wrappedValue.contains(band)
                    Button {
                        if selected { selection.wrappedValue.remove(band) }
                        else { selection.wrappedValue.insert(band) }
                    } label: {
                        Text("\(prefix)\(band)")
                            .font(.system(size: 10.5, weight: selected ? .semibold : .medium).monospacedDigit())
                            .foregroundStyle(selected ? Color.white : ShadcnTokens.foreground)
                            .frame(maxWidth: .infinity)
                            .frame(height: 26)
                            .background(selected ? ShadcnTokens.accent : ShadcnTokens.inputBackground, in: chipShape)
                            .overlay(chipShape.strokeBorder(selected ? ShadcnTokens.accent : ShadcnTokens.border, lineWidth: 1))
                            .contentShape(chipShape)
                    }
                    .buttonStyle(.plain)
                    .disabled(!canConfigureLocks || onSetBandLockEnabled == nil)
                    .accessibilityLabel("\(label) \(prefix)\(band)")
                    .accessibilityValue(selected ? L10n.t("已选择", "Selected") : L10n.t("未选择", "Not selected"))
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }

    private var bandDraftIsValid: Bool {
        (!selectedLTEBands.isEmpty || !selectedNRBands.isEmpty) &&
        selectedLTEBands.isSubset(of: effectiveLockState.supportedLTEBands) &&
        selectedNRBands.isSubset(of: effectiveLockState.supportedNRBands)
    }

    private func loadBandDrafts() {
        selectedLTEBands = Set(effectiveLockState.lteBands)
        selectedNRBands = Set(effectiveLockState.nrBands)
    }

    // MARK: - Cell Candidate Editor Sheet

    private func presentCellEditor(_ item: LockedCell?) {
        editingCellIndex = item?.index
        if let item {
            editingCellAct = item.act
            editingCellARFCN = String(item.arfcn)
            editingCellPCI = item.pciWireValue
        } else if let target = selectedCell ?? servingCell, Self.isLockableCell(target) {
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
              let arfcn = Int(rawARFCN),
              (0...875000).contains(arfcn),
              pci.map({ (0...2000).contains($0) }) ?? true else { return nil }
        return LockedCell(index: editingCellIndex ?? 0, act: editingCellAct, arfcn: arfcn, pci: pci)
    }

    private var cellEditorValidationHint: String? {
        let rawARFCN = editingCellARFCN.trimmingCharacters(in: .whitespacesAndNewlines)
        if rawARFCN.isEmpty {
            return L10n.t("请输入 0–875000 之间的频点 ARFCN。", "Enter an ARFCN between 0 and 875000.")
        }
        guard let arfcn = Int(rawARFCN), (0...875000).contains(arfcn) else {
            return L10n.t("频点 ARFCN 必须为 0–875000 的整数。", "ARFCN must be an integer between 0 and 875000.")
        }
        let rawPCI = editingCellPCI.trimmingCharacters(in: .whitespacesAndNewlines)
        if !rawPCI.isEmpty {
            guard let pci = Int(rawPCI), (0...2000).contains(pci) else {
                return L10n.t("PCI 必须留空或为 0–2000 的整数。", "PCI must be empty or an integer between 0 and 2000.")
            }
        }
        return nil
    }

    private var cellEditor: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(editingCellIndex == nil
                 ? L10n.t("添加候选小区", "Add Lock Candidate")
                 : L10n.t("编辑候选小区", "Edit Lock Candidate"))
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(ShadcnTokens.foreground)

            ShadcnTabs(
                items: [
                    .init(id: 1, title: "4G LTE"),
                    .init(id: 2, title: "5G NR")
                ],
                selection: $editingCellAct
            )

            VStack(alignment: .leading, spacing: 5) {
                Text(L10n.t("频点 ARFCN", "ARFCN"))
                    .font(Theme.label)
                    .foregroundStyle(ShadcnTokens.mutedForeground)
                ShadcnInput("0–875000", text: $editingCellARFCN, monospaced: true, height: 30)

                Text(L10n.t("PCI（可选，留空表示任意）", "PCI (optional, blank for any)"))
                    .font(Theme.label)
                    .foregroundStyle(ShadcnTokens.mutedForeground)
                    .padding(.top, 4)
                ShadcnInput(L10n.t("留空或 0–2000", "Blank or 0–2000"), text: $editingCellPCI, monospaced: true, height: 30)
            }

            if let hint = cellEditorValidationHint {
                ShadcnAlert(.destructive, message: hint)
            }

            HStack(spacing: 8) {
                Spacer()
                Button(L10n.t("取消", "Cancel")) { cellEditorPresented = false }
                    .buttonStyle(ShadcnButtonStyle(.outline, size: .sm))
                    .keyboardShortcut(.cancelAction)
                Button(L10n.t("保存", "Save")) {
                    guard let value = cellEditorValue else { return }
                    if editingCellIndex == nil { onAddLockedCell?(value) }
                    else { onUpdateLockedCell?(value) }
                    cellEditorPresented = false
                }
                .buttonStyle(ShadcnButtonStyle(.primary, size: .sm))
                .keyboardShortcut(.defaultAction)
                .disabled(cellEditorValue == nil || !canConfigureLocks)
            }
        }
        .padding(Theme.contentPadding)
        .frame(width: Theme.compactWidth - 32)
        .background(ShadcnTokens.card)
    }
}
