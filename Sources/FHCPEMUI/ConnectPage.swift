import SwiftUI
import FHCPECore

/// Desktop sign-in form card styled in Liquid Glass.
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
                onDetectGateway: @escaping () -> Void,
                embeddedInDesktop: Bool = true) {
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
        guard !busy else { return }
        password = PasswordInput.westernOnly(password).trimmingCharacters(in: .whitespacesAndNewlines)
        if let issue = PasswordInput.issue(in: password) {
            focus = .password
            localValidationError = issue.message
            return
        }
        localValidationError = nil
        onConnect()
    }

    static func cleanAddress(_ text: String) -> String {
        var value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for scheme in ["http://", "https://"] where value.lowercased().hasPrefix(scheme) {
            value = String(value.dropFirst(scheme.count))
        }
        if let slash = value.firstIndex(of: "/") { value = String(value[..<slash]) }
        return value
    }

    public var body: some View {
        LiquidCard(padding: 20, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(L10n.t("登录路由器管理接口", "Sign in to Router"))
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(LiquidTokens.ink)
                Text(L10n.t("输入局域网网关地址与管理员凭据建立会话。",
                            "Enter your local gateway IP and admin credentials."))
                    .font(.system(size: 11.5))
                    .foregroundStyle(LiquidTokens.inkSecondary)
            }
            .padding(.bottom, 2)

            field(L10n.t("设备 IP", "Device IP"), placeholder: "192.168.8.1",
                  text: $address, tag: .address,
                  onSubmitField: { focus = .username },
                  accessory: {
                      Button(action: onDetectGateway) {
                          HStack(spacing: 3.5) {
                              Image(systemName: "dot.scope")
                                  .font(.system(size: 9.5, weight: .semibold))
                              Text(L10n.t("探测网关", "Detect Gateway"))
                                  .font(.system(size: 10, weight: .semibold))
                          }
                      }
                      .buttonStyle(LiquidButtonStyle(.ghost, size: .xs, pill: true))
                      .disabled(busy)
                      .accessibilityLabel(L10n.t("导入网关地址", "Detect gateway address"))
                  }) {
                let stripped = Self.cleanAddress(address)
                if stripped != address { address = stripped }
            }

            field(L10n.t("账号", "Username"), placeholder: "admin",
                  text: $username, tag: .username,
                  onSubmitField: { focus = .password })

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(L10n.t("密码", "Password"))
                        .font(Theme.label)
                        .foregroundStyle(LiquidTokens.inkSecondary)
                    Spacer(minLength: 0)
                    Toggle(isOn: $savePassword) {
                        Text(L10n.t("保存到钥匙串", "Save to Keychain"))
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(LiquidTokens.inkSecondary)
                    }
                    .toggleStyle(LiquidCheckboxStyle())
                    .disabled(busy)
                    .fixedSize()
                    .accessibilityLabel(L10n.t("保存密码", "Save Password"))
                }

                let inputShape = RoundedRectangle(cornerRadius: LiquidTokens.Radius.control, style: .continuous)
                let passwordFocused = focus == .password
                HStack(spacing: 4) {
                    LoginPasswordField(text: $password, secure: !revealPassword, focus: $focus,
                                       onSubmit: submit)
                        .disabled(busy)
                    Button {
                        revealPassword.toggle()
                        focus = .password
                    } label: {
                        Image(systemName: revealPassword ? "eye.slash" : "eye")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(LiquidTokens.inkSecondary)
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(busy)
                    .accessibilityLabel(revealPassword
                                        ? L10n.t("隐藏密码", "Hide password")
                                        : L10n.t("显示密码", "Show password"))
                }
                .padding(.leading, 10)
                .padding(.trailing, 4)
                .frame(height: 32)
                .background(busy ? LiquidTokens.well : LiquidTokens.inputBackground, in: inputShape)
                .overlay(
                    inputShape.strokeBorder(
                        passwordFocused ? LiquidTokens.signal
                            : (passwordHovering && !busy ? LiquidTokens.borderStrong : LiquidTokens.border),
                        lineWidth: passwordFocused ? 1.25 : 0.85
                    )
                )
                .overlay(
                    inputShape.inset(by: -1.5).stroke(passwordFocused ? LiquidTokens.focusRing : .clear, lineWidth: 2)
                )
                .onHover { passwordHovering = $0 }
            }

            if let displayedError {
                LiquidAlert(.destructive, message: displayedError)
            }

            Button(action: submit) {
                HStack(spacing: 6) {
                    if busy { ProgressView().controlSize(.small) }
                    Text(busy ? L10n.t("正在连接…", "Connecting…") : L10n.t("连接设备", "Connect"))
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(busy)
            .keyboardShortcut(.defaultAction)
            .padding(.top, 2)
        }
        .onChange(of: error) { _, newValue in
            if newValue != nil { focus = .password }
        }
        .onChange(of: password) { _, value in
            localValidationError = nil
            let normalized = PasswordInput.westernOnly(value)
            if normalized != value { password = normalized }
        }
    }

    @ViewBuilder private func field<Accessory: View>(
        _ label: String, placeholder: String, text: Binding<String>,
        tag: ConnectionField, secure: Bool = false,
        onSubmitField: (() -> Void)? = nil,
        @ViewBuilder accessory: () -> Accessory = { EmptyView() },
        onChange: (() -> Void)? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(label)
                    .font(Theme.label)
                    .foregroundStyle(LiquidTokens.inkSecondary)
                Spacer(minLength: 0)
                accessory()
            }
            GlassField(text: text, placeholder: placeholder, secure: secure,
                       focus: $focus, tag: tag)
                .disabled(busy)
                .onSubmit { onSubmitField?() }
                .onChange(of: text.wrappedValue) { _, _ in onChange?() }
        }
    }
}
