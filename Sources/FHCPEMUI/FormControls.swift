import SwiftUI
import FHCPECore

/// Shared text entry styling for the connection form (`ShadcnInput` geometry + external focus binding).
struct GlassField: View {
    @Binding var text: String
    let placeholder: String
    var secure = false
    @FocusState.Binding var focus: ConnectionField?
    let tag: ConnectionField
    @State private var hovering = false
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: ShadcnTokens.Radius.control, style: .continuous)
        let isFocused = focus == tag
        Group {
            if secure {
                SecureField(placeholder, text: $text)
            } else {
                TextField(placeholder, text: $text)
            }
        }
        .textFieldStyle(.plain)
        .font(.system(size: 11.5))
        .foregroundStyle(enabled ? ShadcnTokens.foreground : ShadcnTokens.subtleForeground)
        .padding(.horizontal, 10)
        .frame(height: 31)
        .background(enabled ? ShadcnTokens.inputBackground : ShadcnTokens.muted, in: shape)
        .overlay(
            shape.strokeBorder(
                isFocused ? ShadcnTokens.accent : (hovering ? ShadcnTokens.borderStrong : ShadcnTokens.border),
                lineWidth: isFocused ? 1.25 : 1
            )
        )
        .overlay(
            shape.inset(by: -1.5).stroke(isFocused ? ShadcnTokens.ring : .clear, lineWidth: 2)
        )
        .focused($focus, equals: tag)
        .onHover { hovering = $0 }
    }
}

/// Identifies which connection field owns focus.
enum ConnectionField: Hashable { case address, username, password }

/// Shared `ShadcnInput` wrapper for DDNS / Port Mapping / DHCP editor sheets.
struct PanelTextField: View {
    @Binding var text: String
    let placeholder: String
    var secure = false
    var monospaced = false

    var body: some View {
        ShadcnInput(placeholder, text: $text, secure: secure, monospaced: monospaced, height: 30)
    }
}

/// Primary button style backed by `ShadcnButtonStyle(.primary)` with high-contrast disabled state
/// in both Light and Dark modes. Never applies `.buttonStyle` internally so `AXButton` stays intact.
struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        ShadcnButtonStyle(.primary, size: .md, fullWidth: true).makeBody(configuration: configuration)
    }
}
