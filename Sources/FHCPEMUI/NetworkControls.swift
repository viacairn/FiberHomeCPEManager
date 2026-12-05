import SwiftUI
import FHCPECore

struct MobileNetworkSection: View {
    let state: MobileNetworkState?
    let busy: Bool
    var embeddedHeader: Bool = false
    var fillHeight: Bool = false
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
            if !embeddedHeader {
                PanelHeading(L10n.t("移动网络", "Mobile Network"))
            }
            LiquidCard(padding: embeddedHeader ? 12 : 10, spacing: 8, fillHeight: fillHeight) {
                if embeddedHeader {
                    PanelHeading(L10n.t("移动网络与外置天线", "Mobile Network & Antenna"))
                    LiquidSeparator()
                }
                if let state {
                    switchRow(L10n.t("飞行模式", "Airplane Mode"),
                              symbol: "airplane",
                              value: state.airplaneMode,
                              enabled: !busy,
                              action: onSetAirplane)
                    LiquidSeparator()
                    switchRow(L10n.t("蜂窝数据", "Cellular Data"),
                              symbol: "antenna.radiowaves.left.and.right",
                              value: state.cellularDataEnabled,
                              enabled: !busy && !state.cellularBlocked,
                              action: onSetCellular)
                    if state.cellularBlocked {
                        LiquidAlert(
                            .info,
                            message: state.airplaneMode
                                ? L10n.t("飞行模式下蜂窝数据不可用。", "Cellular data is unavailable in Airplane Mode.")
                                : L10n.t("运营商限制了蜂窝数据设置。", "Cellular settings are restricted by the carrier.")
                        )
                    }
                    LiquidSeparator()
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
                                .foregroundStyle(LiquidTokens.inkSecondary)
                            Spacer(minLength: 0)
                            Text("—").foregroundStyle(LiquidTokens.inkTertiary)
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
            LiquidSelect<AntennaOption>.Option(id: $0, title: $0.title)
        }
        return HStack(spacing: 8) {
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(LiquidTokens.inkSecondary)
                .frame(width: 16)
            Text(L10n.t("5G NR 外置天线", "5G External Antenna"))
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(LiquidTokens.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 4)
            LiquidSelect(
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
                .foregroundStyle(LiquidTokens.inkSecondary)
                .frame(width: 16)
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(LiquidTokens.ink)
                .lineLimit(1)
            Spacer(minLength: 4)
            Toggle(title, isOn: Binding(get: { value }, set: { action($0) }))
                .labelsHidden()
                .toggleStyle(LiquidSwitchStyle())
                .disabled(!enabled)
                .accessibilityLabel(title)
        }
        .frame(height: Theme.inlineControlRowHeight)
    }
}
