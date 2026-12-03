import Foundation
import SwiftUI
import FHCPECore

/// Product, language, and local-data information inside the standard popover canvas.
public struct AboutPage: View {
    public let onBack: () -> Void

    public init(onBack: @escaping () -> Void) {
        self.onBack = onBack
    }

    public var body: some View {
        VStack(spacing: 0) {
            SubpageBar(title: L10n.t("关于", "About"), onBack: onBack)
            ScrollView(.vertical) {
                VStack(spacing: Theme.Space.m) {
                    identityPanel
                    languagePanel
                    featuresPanel
                    privacyPanel
                }
                .padding(.horizontal, Theme.contentPadding)
                .padding(.top, Theme.Space.m)
                .padding(.bottom, Theme.Space.m)
            }
            .scrollIndicators(.automatic)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var identityPanel: some View {
        ShadcnCard(padding: 14, spacing: 8) {
            VStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: ShadcnTokens.Radius.card, style: .continuous)
                        .fill(ShadcnTokens.muted)
                        .frame(width: 44, height: 44)
                    RoundedRectangle(cornerRadius: ShadcnTokens.Radius.card, style: .continuous)
                        .strokeBorder(ShadcnTokens.border, lineWidth: 1)
                        .frame(width: 44, height: 44)
                    Image(systemName: "wifi.router.fill")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(ShadcnTokens.foreground)
                }
                .accessibilityHidden(true)

                Text("FiberHome CPE Manager")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(ShadcnTokens.foreground)
                    .lineLimit(1)
                    .minimumScaleFactor(0.9)

                ShadcnBadge(versionLabel, variant: .secondary)

                Text(L10n.t("烽火 CPE macOS 本地管理工具", "Local macOS Management Utility for FiberHome CPE"))
                    .font(Theme.label)
                    .foregroundStyle(ShadcnTokens.mutedForeground)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var languagePanel: some View {
        ShadcnCard(padding: 12, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "globe")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(ShadcnTokens.mutedForeground)
                    .accessibilityHidden(true)
                PanelHeading(L10n.t("显示语言", "Display Language"))
            }
            LanguageSwitcher()
            Text(L10n.t("切换语言后所有页面立即生效，无需重启。", "Changes apply immediately across all pages."))
                .font(Theme.footnote)
                .foregroundStyle(ShadcnTokens.subtleForeground)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var featuresPanel: some View {
        ShadcnCard(padding: 12, spacing: 8) {
            HStack(spacing: 6) {
                PanelHeading(L10n.t("本地设备管理", "Local Device Management"))
                Spacer(minLength: 4)
                ShadcnBadge("RP0106+", variant: .outline, compact: true)
            }
            Text(L10n.t("烽火 5G CPE 系列设备，直接通过局域网管理接口通信。",
                        "Communicates directly with FiberHome 5G CPE routers over your local network."))
                .font(Theme.footnote)
                .foregroundStyle(ShadcnTokens.mutedForeground)
                .fixedSize(horizontal: false, vertical: true)
            Text(L10n.t("支持查看蜂窝与流量状态、管理在线设备、配置控制项、DDNS/端口映射以及收发短信。",
                        "Monitor cellular metrics & traffic, manage LAN devices, adjust settings, configure DDNS & port forwarding, and send/receive SMS."))
                .font(Theme.footnote)
                .foregroundStyle(ShadcnTokens.mutedForeground)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var privacyPanel: some View {
        ShadcnCard(padding: 12, spacing: 8) {
            PanelHeading(L10n.t("数据与隐私", "Data & Privacy"))
            privacyRow(
                symbol: "key",
                title: L10n.t("管理员密码", "Admin Password"),
                detail: L10n.t("仅在勾选保存时存入 macOS 系统钥匙串，不上传至任何外部服务器。",
                               "Stored in macOS Keychain only when opted in; never sent to external servers.")
            )
            ShadcnSeparator()
            privacyRow(
                symbol: "message",
                title: L10n.t("短信内容", "SMS Messages"),
                detail: L10n.t("仅驻留在当前会话内存中，断开连接或退出应用后立即清空。",
                               "Kept strictly in memory during an active session and cleared on disconnect.")
            )
        }
    }

    private func privacyRow(symbol: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(ShadcnTokens.mutedForeground)
                .frame(width: 16, height: 15)
                .padding(.top, 1)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2.5) {
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(ShadcnTokens.foreground)
                Text(detail)
                    .font(Theme.footnote)
                    .foregroundStyle(ShadcnTokens.mutedForeground)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var versionLabel: String {
        let version = bundleValue("CFBundleShortVersionString") ?? "1.0-Beta"
        return L10n.t("版本 \(version)", "Version \(version)")
    }

    private func bundleValue(_ key: String) -> String? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
