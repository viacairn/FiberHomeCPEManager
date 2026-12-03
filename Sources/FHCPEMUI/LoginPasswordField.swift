import SwiftUI
import FHCPECore

/// Native password entry shares one normalized binding in secure and revealed modes.
struct LoginPasswordField: View {
    @Binding var text: String
    let secure: Bool
    @FocusState.Binding var focus: ConnectionField?
    let onSubmit: () -> Void

    private var normalizedText: Binding<String> {
        Binding(get: { text }, set: { text = PasswordInput.halfWidth($0) })
    }

    var body: some View {
        let placeholder = L10n.t("请输入管理员密码", "Enter admin password")
        Group {
            if secure {
                SecureField(placeholder, text: normalizedText)
            } else {
                TextField(placeholder, text: normalizedText)
            }
        }
        .textFieldStyle(.plain)
        .textContentType(.password)
        .font(.system(size: 11.5))
        .foregroundStyle(ShadcnTokens.foreground)
        .focused($focus, equals: .password)
        .accessibilityLabel(L10n.t("密码", "Password"))
        .onSubmit(onSubmit)
    }
}
