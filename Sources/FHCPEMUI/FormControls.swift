import SwiftUI
import FHCPECore

/// Shared text entry styling for the connection form with external focus binding.
struct GlassField: View {
    @Binding var text: String
    let placeholder: String
    var secure = false
    @FocusState.Binding var focus: ConnectionField?
    let tag: ConnectionField
    @State private var hovering = false
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: LiquidTokens.Radius.control, style: .continuous)
        let isFocused = focus == tag
        Group {
            if secure {
                SecureField(placeholder, text: $text)
            } else {
                TextField(placeholder, text: $text)
            }
        }
        .textFieldStyle(.plain)
        .font(.system(size: 12))
        .foregroundStyle(enabled ? LiquidTokens.ink : LiquidTokens.inkTertiary)
        .padding(.horizontal, 10)
        .frame(height: 32)
        .background(enabled ? LiquidTokens.inputBackground : LiquidTokens.well, in: shape)
        .overlay(
            shape.strokeBorder(
                isFocused ? LiquidTokens.signal : (hovering ? LiquidTokens.borderStrong : LiquidTokens.border),
                lineWidth: isFocused ? 1.25 : 0.85
            )
        )
        .overlay(
            shape.inset(by: -1.5).stroke(isFocused ? LiquidTokens.focusRing : .clear, lineWidth: 2)
        )
        .focused($focus, equals: tag)
        .onHover { hovering = $0 }
    }
}

/// Identifies which connection field owns focus.
enum ConnectionField: Hashable { case address, username, password }

/// Shared `LiquidInput` wrapper for DDNS / Port Mapping / DHCP editor sheets.
struct PanelTextField: View {
    @Binding var text: String
    let placeholder: String
    var secure = false
    var monospaced = false

    var body: some View {
        LiquidInput(placeholder, text: $text, secure: secure, monospaced: monospaced, height: 31)
    }
}

/// Primary capsule CTA button style in Optical Signal Teal.
struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        LiquidButtonStyle(.primary, size: .md, fullWidth: true, pill: true).makeBody(configuration: configuration)
    }
}
