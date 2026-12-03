import SwiftUI
import FHCPECore

/// First-run connection page with shadcn/ui Zinc card styling, inline destructive error
/// display, and pre-login bilingual language switcher.
public struct ConnectPage: View {
    @Binding public var address: String
    @Binding public var username: String
    @Binding public var password: String
    @Binding public var savePassword: Bool
    public let busy: Bool
    public let error: String?
    public let onConnect: () -> Void
    public let onDetectGateway: () -> Void

    public init(address: Binding<String>, username: Binding<String>, password: Binding<String>,
                savePassword: Binding<Bool>, busy: Bool, error: String?,
                onConnect: @escaping () -> Void,
                onDetectGateway: @escaping () -> Void) {
        self._address = address; self._username = username; self._password = password
        self._savePassword = savePassword
        self.busy = busy; self.error = error
        self.onConnect = onConnect; self.onDetectGateway = onDetectGateway
    }

    @FocusState private var focus: ConnectionField?
    @Environment(\.appNotices) private var notices
    @State private var revealPassword = false
    @State private var localValidationError: String?
    @State private var passwordHovering = false

    private var displayedError: String? {
        if let localValidationError, !localValidationError.isEmpty { return localValidationError }
        if let error, !error.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return error }
        return nil
    }

    private func submit() {
        password = PasswordInput.halfWidth(password).trimmingCharacters(in: .whitespacesAndNewlines)
        if let issue = PasswordInput.issue(in: password) {
            focus = .password
            localValidationError = issue.message
            notices?.show(issue.message, tone: .error)
            return
        }
        localValidationError = nil
        onConnect()
    }

    /// Strips `http://`, any path, and whitespace so the field only ever holds a host.
    static func cleanAddress(_ text: String) -> String {
        var value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for scheme in ["http://", "https://"] where value.lowercased().hasPrefix(scheme) {
            value = String(value.dropFirst(scheme.count))
        }
        if let slash = value.firstIndex(of: "/") { value = String(value[..<slash]) }
        return value
    }

    public var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 8)

            VStack(spacing: 14) {
                VStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: ShadcnTokens.Radius.card, style: .continuous)
                            .fill(ShadcnTokens.card)
                            .frame(width: 44, height: 44)
                        RoundedRectangle(cornerRadius: ShadcnTokens.Radius.card, style: .continuous)
                            .strokeBorder(ShadcnTokens.border, lineWidth: 1)
                            .frame(width: 44, height: 44)
                        Image(systemName: "wifi.router.fill")
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(ShadcnTokens.foreground)
                    }
                    .shadow(color: ShadcnTokens.shadow, radius: 3, x: 0, y: 1)

                    VStack(spacing: 2) {
                        Text(L10n.t("连接到 CPE 设备", "Connect to CPE"))
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(ShadcnTokens.foreground)
                        Text(L10n.t("烽火 CPE 本地管理工具", "Local FiberHome CPE Management"))
                            .font(.system(size: 11, weight: .regular))
                            .foregroundStyle(ShadcnTokens.mutedForeground)
                    }
                }

                ShadcnCard(padding: 14, spacing: 11) {
                    field(L10n.t("设备 IP", "Device IP"), placeholder: "192.168.8.1",
                          text: $address, tag: .address,
                          accessory: {
                              Button(action: onDetectGateway) {
                                  HStack(spacing: 3) {
                                      Image(systemName: "arrow.down.doc")
                                          .font(.system(size: 9.5, weight: .semibold))
                                      Text(L10n.t("导入网关", "Detect Gateway"))
                                          .font(.system(size: 10, weight: .medium))
                                  }
                              }
                              .buttonStyle(ShadcnButtonStyle(.ghost, size: .xs))
                              .accessibilityLabel(L10n.t("导入网关地址", "Detect gateway address"))
                          }) {
                        let stripped = Self.cleanAddress(address)
                        if stripped != address { address = stripped }
                    }

                    field(L10n.t("账号", "Username"), placeholder: "admin",
                          text: $username, tag: .username)

                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Text(L10n.t("密码", "Password"))
                                .font(Theme.label)
                                .foregroundStyle(ShadcnTokens.mutedForeground)
                            Spacer(minLength: 0)
                            Toggle(isOn: $savePassword) {
                                Text(L10n.t("保存密码", "Save Password"))
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(ShadcnTokens.mutedForeground)
                            }
                            .toggleStyle(ShadcnCheckboxStyle())
                            .fixedSize()
                            .accessibilityLabel(L10n.t("保存密码", "Save Password"))
                        }

                        let inputShape = RoundedRectangle(cornerRadius: ShadcnTokens.Radius.control, style: .continuous)
                        let passwordFocused = focus == .password
                        HStack(spacing: 4) {
                            LoginPasswordField(text: $password, secure: !revealPassword, focus: $focus,
                                               onSubmit: submit)
                            Button {
                                revealPassword.toggle()
                                focus = .password
                            } label: {
                                Image(systemName: revealPassword ? "eye.slash" : "eye")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(ShadcnTokens.mutedForeground)
                                    .frame(width: 24, height: 24)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(revealPassword
                                                ? L10n.t("隐藏密码", "Hide password")
                                                : L10n.t("显示密码", "Show password"))
                        }
                        .padding(.leading, 10)
                        .padding(.trailing, 4)
                        .frame(height: 31)
                        .background(ShadcnTokens.inputBackground, in: inputShape)
                        .overlay(
                            inputShape.strokeBorder(
                                passwordFocused ? ShadcnTokens.accent
                                    : (passwordHovering ? ShadcnTokens.borderStrong : ShadcnTokens.border),
                                lineWidth: passwordFocused ? 1.25 : 1
                            )
                        )
                        .overlay(
                            inputShape.inset(by: -1.5).stroke(passwordFocused ? ShadcnTokens.ring : .clear, lineWidth: 2)
                        )
                        .onHover { passwordHovering = $0 }
                    }

                    if let displayedError {
                        ShadcnAlert(.destructive, message: displayedError)
                    }

                    Button(action: submit) {
                        HStack(spacing: 6) {
                            if busy { ProgressView().controlSize(.small) }
                            Text(busy ? L10n.t("正在连接…", "Connecting…") : L10n.t("连接", "Connect"))
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(busy)
                    .keyboardShortcut(.defaultAction)
                    .padding(.top, 2)
                }
            }
            .padding(.horizontal, Theme.contentPadding)

            Spacer(minLength: 10)

            HStack(spacing: 8) {
                Image(systemName: "globe")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(ShadcnTokens.subtleForeground)
                    .accessibilityHidden(true)
                LanguageSwitcher(compact: true)
                    .frame(width: 176)
            }
            .padding(.bottom, 16)
        }
        .frame(maxHeight: .infinity)
        .onChange(of: error) { _, newValue in
            if newValue != nil { focus = .password }
        }
        .onChange(of: password) { _, value in
            localValidationError = nil
            let normalized = PasswordInput.halfWidth(value)
            if normalized != value { password = normalized }
        }
    }

    @ViewBuilder private func field<Accessory: View>(
        _ label: String, placeholder: String, text: Binding<String>,
        tag: ConnectionField, secure: Bool = false, submit: Bool = false,
        @ViewBuilder accessory: () -> Accessory = { EmptyView() },
        onChange: (() -> Void)? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(label)
                    .font(Theme.label)
                    .foregroundStyle(ShadcnTokens.mutedForeground)
                Spacer(minLength: 0)
                accessory()
            }
            GlassField(text: text, placeholder: placeholder, secure: secure,
                       focus: $focus, tag: tag)
                .onSubmit { if submit { self.submit() } }
                .onChange(of: text.wrappedValue) { _, _ in onChange?() }
        }
    }
}
