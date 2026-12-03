import SwiftUI
import FHCPECore

struct MobileNetworkSection: View {
    let state: MobileNetworkState?
    let busy: Bool
    let onSetAirplane: (Bool) -> Void
    let onSetCellular: (Bool) -> Void
    let onSaveAntenna: (Bool, AntennaType) -> Void

    private enum AntennaOption: Hashable {
        case off
        case mode(AntennaType)

        var title: String {
            switch self {
            case .off: L10n.t("关闭", "Off")
            case .mode(let type): type.title
            }
        }
    }

    private static let antennaOptions: [AntennaOption] = [
        .off,
        .mode(.automatic),
        .mode(.n41),
        .mode(.n78n77)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            PanelHeading(L10n.t("移动网络", "Mobile Network"))
            ShadcnCard(padding: 10, spacing: 8) {
                if let state {
                    switchRow(L10n.t("飞行模式", "Airplane Mode"),
                              symbol: "airplane",
                              value: state.airplaneMode,
                              enabled: !busy,
                              action: onSetAirplane)
                    ShadcnSeparator()
                    switchRow(L10n.t("蜂窝数据", "Cellular Data"),
                              symbol: "antenna.radiowaves.left.and.right",
                              value: state.cellularDataEnabled,
                              enabled: !busy && !state.cellularBlocked,
                              action: onSetCellular)
                    if state.cellularBlocked {
                        ShadcnAlert(
                            .info,
                            message: state.airplaneMode
                                ? L10n.t("飞行模式下蜂窝数据不可用。", "Cellular data is unavailable in Airplane Mode.")
                                : L10n.t("运营商限制了蜂窝数据设置。", "Cellular settings are restricted by the carrier.")
                        )
                    }
                    ShadcnSeparator()
                    antennaRow(state: state)
                } else {
                    ForEach([
                        L10n.t("飞行模式", "Airplane Mode"),
                        L10n.t("蜂窝数据", "Cellular Data"),
                        L10n.t("5G NR 外置天线", "5G External Antenna")
                    ], id: \.self) { title in
                        HStack {
                            Text(title)
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(ShadcnTokens.mutedForeground)
                            Spacer(minLength: 0)
                            Text("—").foregroundStyle(ShadcnTokens.subtleForeground)
                        }
                        .frame(height: Theme.inlineControlRowHeight)
                    }
                }
            }
        }
    }

    private func selectedAntennaOption(for state: MobileNetworkState) -> AntennaOption {
        guard state.antennaEnabled, let type = state.antennaType else { return .off }
        return .mode(type)
    }

    private func antennaRow(state: MobileNetworkState) -> some View {
        let current = selectedAntennaOption(for: state)
        let options = Self.antennaOptions.map {
            ShadcnSelect<AntennaOption>.Option(id: $0, title: $0.title)
        }
        return HStack(spacing: 8) {
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(ShadcnTokens.mutedForeground)
                .frame(width: 16)
            Text(L10n.t("5G NR 外置天线", "5G External Antenna"))
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(ShadcnTokens.foreground)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 4)
            ShadcnSelect(
                options: options,
                selection: .constant(current),
                popoverWidth: 152,
                height: 26,
                arrowEdge: .bottom
            ) { option in
                guard !busy, current != option else { return }
                switch option {
                case .off:
                    onSaveAntenna(false, state.antennaType ?? .automatic)
                case .mode(let type):
                    onSaveAntenna(true, type)
                }
            }
            .disabled(busy)
            .accessibilityLabel(L10n.t("5G NR 外置天线：\(current.title)", "5G External Antenna: \(current.title)"))
        }
        .frame(minHeight: Theme.inlineControlRowHeight)
    }

    private func switchRow(_ title: String, symbol: String, value: Bool, enabled: Bool,
                           action: @escaping (Bool) -> Void) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(ShadcnTokens.mutedForeground)
                .frame(width: 16)
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(ShadcnTokens.foreground)
                .lineLimit(1)
            Spacer(minLength: 4)
            Toggle(title, isOn: Binding(get: { value }, set: { action($0) }))
                .labelsHidden()
                .toggleStyle(ShadcnSwitchStyle())
                .disabled(!enabled)
                .accessibilityLabel(title)
        }
        .frame(height: Theme.inlineControlRowHeight)
    }
}

struct NetworkServicesSection: View {
    let ddnsCount: Int?
    let portCount: Int?
    let onOpenDDNS: () -> Void
    let onOpenPorts: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            PanelHeading(L10n.t("网络服务", "Network Services"))
            ShadcnCard(padding: 4, spacing: 0) {
                ServiceRow(title: L10n.t("DDNS 设置", "DDNS"),
                           symbol: "globe", count: ddnsCount, action: onOpenDDNS)
                ShadcnSeparator(leadingInset: 32, trailingInset: 8)
                ServiceRow(title: L10n.t("端口映射", "Port Mapping"),
                           symbol: "arrow.left.arrow.right", count: portCount, action: onOpenPorts)
            }
        }
    }
}

private struct ServiceRow: View {
    let title: String
    let symbol: String
    let count: Int?
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: ShadcnTokens.Radius.control, style: .continuous)
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(ShadcnTokens.mutedForeground)
                    .frame(width: 18)
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(ShadcnTokens.foreground)
                Spacer(minLength: 4)
                ShadcnBadge(count.map(String.init) ?? "—", variant: .secondary, compact: true)
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(ShadcnTokens.subtleForeground)
            }
            .padding(.horizontal, 8)
            .frame(height: 34)
            .background(hovering ? ShadcnTokens.cardHover : .clear, in: shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(L10n.t("\(title)，\(count.map { "\($0) 条" } ?? "未读取")",
                                   "\(title), \(count.map { "\($0) rules" } ?? "not loaded")"))
    }
}
