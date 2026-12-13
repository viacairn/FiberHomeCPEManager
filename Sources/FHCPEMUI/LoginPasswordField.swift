import SwiftUI
import AppKit
import FHCPECore

/// Native AppKit password entry that signals macOS's Text Input System to restrict
/// input sources to Roman/Western layouts (`NSAllRomanInputSourcesLocaleIdentifier`)
/// in both masked (`NSSecureTextField`) and revealed (`NSTextField`) modes, while
/// enforcing ASCII/Western-only characters on edit and paste.
struct LoginPasswordField: View {
    @Binding var text: String
    let secure: Bool
    @FocusState.Binding var focus: ConnectionField?
    let onSubmit: () -> Void
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        let placeholder = L10n.t("请输入管理员密码", "Enter admin password")
        RomanPasswordRepresentable(
            text: $text,
            secure: secure,
            enabled: enabled,
            textColor: NSColor(LiquidTokens.ink),
            placeholder: placeholder,
            isFocused: focus == .password,
            onFocusChange: { active in
                if active {
                    if focus != .password { focus = .password }
                } else if focus == .password {
                    focus = nil
                }
            },
            onSubmit: onSubmit
        )
        .id(secure)
        .accessibilityLabel(L10n.t("密码", "Password"))
    }
}

private final class RomanSecureTextField: NSSecureTextField {
    var pendingFocus = false

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard pendingFocus, let window else { return }
        pendingFocus = false
        DispatchQueue.main.async { [weak self, weak window] in
            guard let self, let window, self.window === window else { return }
            if window.firstResponder !== self && window.firstResponder !== self.currentEditor() {
                window.makeFirstResponder(self)
            }
        }
    }

    override func becomeFirstResponder() -> Bool {
        (cell as? NSTextFieldCell)?.allowedInputSourceLocales = [NSAllRomanInputSourcesLocaleIdentifier]
        let ok = super.becomeFirstResponder()
        if ok, let editor = currentEditor() as? NSTextView {
            RomanPasswordRepresentable.configureFieldEditor(editor)
        }
        return ok
    }
}

private final class RomanPlainTextField: NSTextField {
    var pendingFocus = false

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard pendingFocus, let window else { return }
        pendingFocus = false
        DispatchQueue.main.async { [weak self, weak window] in
            guard let self, let window, self.window === window else { return }
            if window.firstResponder !== self && window.firstResponder !== self.currentEditor() {
                window.makeFirstResponder(self)
            }
        }
    }

    override func becomeFirstResponder() -> Bool {
        (cell as? NSTextFieldCell)?.allowedInputSourceLocales = [NSAllRomanInputSourcesLocaleIdentifier]
        let ok = super.becomeFirstResponder()
        if ok, let editor = currentEditor() as? NSTextView {
            RomanPasswordRepresentable.configureFieldEditor(editor)
        }
        return ok
    }
}

private struct RomanPasswordRepresentable: NSViewRepresentable {
    @Binding var text: String
    let secure: Bool
    let enabled: Bool
    let textColor: NSColor
    let placeholder: String
    let isFocused: Bool
    let onFocusChange: (Bool) -> Void
    let onSubmit: () -> Void

    static func configureFieldEditor(_ editor: NSTextView) {
        editor.allowedInputSourceLocales = [NSAllRomanInputSourcesLocaleIdentifier]
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.isAutomaticTextReplacementEnabled = false
        editor.isAutomaticSpellingCorrectionEnabled = false
        editor.isContinuousSpellCheckingEnabled = false
        editor.isGrammarCheckingEnabled = false
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> NSTextField {
        let field: NSTextField = secure ? RomanSecureTextField(frame: .zero) : RomanPlainTextField(frame: .zero)
        field.isBordered = false
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.isEditable = true
        field.isSelectable = true
        field.usesSingleLineMode = true
        field.lineBreakMode = .byTruncatingHead
        field.font = NSFont.systemFont(ofSize: 12)
        field.textColor = textColor
        field.isEnabled = enabled
        field.placeholderString = placeholder
        field.contentType = .password
        (field.cell as? NSTextFieldCell)?.allowedInputSourceLocales = [NSAllRomanInputSourcesLocaleIdentifier]
        field.stringValue = PasswordInput.westernOnly(text)
        field.delegate = context.coordinator
        field.target = context.coordinator
        field.action = #selector(Coordinator.didSubmit(_:))
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.parent = self
        if field.isEnabled != enabled {
            field.isEnabled = enabled
            field.isEditable = enabled
        }
        field.textColor = enabled ? textColor : NSColor.tertiaryLabelColor
        if field.placeholderString != placeholder {
            field.placeholderString = placeholder
        }
        (field.cell as? NSTextFieldCell)?.allowedInputSourceLocales = [NSAllRomanInputSourcesLocaleIdentifier]
        if let editor = field.currentEditor() as? NSTextView {
            Self.configureFieldEditor(editor)
        }
        let sanitized = PasswordInput.westernOnly(text)
        if field.stringValue != sanitized {
            let selection = (field.currentEditor() as? NSTextView)?.selectedRange()
            field.stringValue = sanitized
            if let selection, let editor = field.currentEditor() as? NSTextView {
                let len = (sanitized as NSString).length
                let clampedLoc = min(selection.location, len)
                editor.setSelectedRange(NSRange(location: clampedLoc, length: 0))
            }
        }
        if isFocused {
            if let window = field.window {
                let isEditingThisField = window.firstResponder === field || window.firstResponder === field.currentEditor()
                if !isEditingThisField {
                    DispatchQueue.main.async { [weak field] in
                        guard let field, let window = field.window else { return }
                        if window.firstResponder !== field && window.firstResponder !== field.currentEditor() {
                            window.makeFirstResponder(field)
                        }
                    }
                }
            } else if let secureField = field as? RomanSecureTextField {
                secureField.pendingFocus = true
            } else if let plainField = field as? RomanPlainTextField {
                plainField.pendingFocus = true
            }
        }
    }

    static func dismantleNSView(_ field: NSTextField, coordinator: Coordinator) {
        coordinator.isDismantled = true
        field.delegate = nil
        field.target = nil
        field.action = nil
    }

    @MainActor final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: RomanPasswordRepresentable
        var isDismantled = false

        init(parent: RomanPasswordRepresentable) {
            self.parent = parent
        }

        func controlTextDidBeginEditing(_ obj: Notification) {
            guard !isDismantled else { return }
            if let field = obj.object as? NSTextField,
               let editor = field.currentEditor() as? NSTextView {
                RomanPasswordRepresentable.configureFieldEditor(editor)
            }
            parent.onFocusChange(true)
        }

        func controlTextDidEndEditing(_ obj: Notification) {
            guard !isDismantled else { return }
            parent.onFocusChange(false)
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? NSTextField else { return }
            let raw = field.stringValue
            let sanitized = PasswordInput.westernOnly(raw)
            if sanitized != raw {
                let editor = field.currentEditor() as? NSTextView
                let oldLoc = editor?.selectedRange().location ?? (sanitized as NSString).length
                let delta = (raw as NSString).length - (sanitized as NSString).length
                field.stringValue = sanitized
                if let editor {
                    let nextLoc = max(0, min((sanitized as NSString).length, oldLoc - max(0, delta)))
                    editor.setSelectedRange(NSRange(location: nextLoc, length: 0))
                }
            }
            if parent.text != sanitized {
                parent.text = sanitized
            }
        }

        @objc func didSubmit(_ sender: Any?) {
            if let field = sender as? NSTextField {
                let sanitized = PasswordInput.westernOnly(field.stringValue)
                if field.stringValue != sanitized { field.stringValue = sanitized }
                if parent.text != sanitized { parent.text = sanitized }
            }
            parent.onSubmit()
        }
    }
}
