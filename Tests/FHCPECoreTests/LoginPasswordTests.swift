import AppKit
import SwiftUI
import Testing
@testable import FHCPECore
@testable import FHCPEMUI

@MainActor
@Suite(.serialized)
struct LoginPasswordTests {
    private static func findPasswordField(_ view: NSView) -> NSTextField? {
        if let secure = view as? NSSecureTextField {
            return secure
        }
        if let field = view as? NSTextField,
           field.isEditable,
           let placeholder = field.placeholderString,
           placeholder != "192.168.8.1",
           placeholder != "admin" {
            return field
        }
        return view.subviews.lazy.compactMap(findPasswordField).first
    }

    private struct RevealedPasswordHost: View {
        @Binding var password: String
        let onSubmit: () -> Void
        @FocusState private var focus: ConnectionField?

        var body: some View {
            LoginPasswordField(text: $password, secure: false, focus: $focus, onSubmit: onSubmit)
                .frame(width: 240, height: 28)
                .onChange(of: password) { _, value in
                    let normalized = PasswordInput.halfWidth(value)
                    if normalized != value { password = normalized }
                }
        }
    }

    private func withPasswordField(password: Binding<String>,
                                   revealed: Bool = false,
                                   language: AppLanguage = .zhHans,
                                   onConnect: @escaping () -> Void = {},
                                   _ run: (NSTextField, NSTextView) throws -> Void) throws {
        try L10n.withLanguage(language) {
            _ = NSApplication.shared
            let host: NSView
            if revealed {
                host = NSHostingView(rootView: RevealedPasswordHost(password: password, onSubmit: {
                    password.wrappedValue = PasswordInput.halfWidth(password.wrappedValue)
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    guard PasswordInput.issue(in: password.wrappedValue) == nil else { return }
                    onConnect()
                }))
            } else {
                let page = ConnectPage(address: .constant("192.168.8.1"), username: .constant("admin"),
                                       password: password, savePassword: .constant(false), busy: false,
                                       error: nil, onConnect: onConnect, onDetectGateway: {})
                host = NSHostingView(rootView: page)
            }
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 350, height: 550),
                                  styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            defer { window.makeFirstResponder(nil); window.close() }
            host.layoutSubtreeIfNeeded()
            let field = try #require(Self.findPasswordField(host))
            if revealed {
                #expect(!(field is NSSecureTextField))
            }
            window.makeFirstResponder(field)
            let editor = try #require(field.currentEditor() as? NSTextView)
            try run(field, editor)
        }
    }

    @Test func pastedFullWidthCharactersBecomeHalfWidthBeforeLogin() throws {
        var password = "Original123,"
        var submittedPasswords: [String] = []
        try withPasswordField(password: Binding(get: { password }, set: { password = $0 }),
                              onConnect: { submittedPasswords.append(password) }) { field, editor in
            editor.selectAll(nil)
            editor.insertText("Ｎｅｗ１２３，", replacementRange: editor.selectedRange())
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
            #expect(password == "New123,")
            field.sendAction(field.action, to: field.target)
            #expect(submittedPasswords == ["New123,"])
        }
    }

    @Test func revealedPasswordNormalizesFullWidthCharactersAndChinesePunctuation() throws {
        var password = ""
        var submittedPasswords: [String] = []
        try withPasswordField(password: Binding(get: { password }, set: { password = $0 }),
                              revealed: true,
                              onConnect: { submittedPasswords.append(password) }) { field, editor in
            editor.selectAll(nil)
            editor.insertText("Ａｄｍｉｎ。１２３、！", replacementRange: editor.selectedRange())
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
            #expect(password == "Admin.123\\!")
            field.sendAction(field.action, to: field.target)
            #expect(submittedPasswords == ["Admin.123\\!"])
        }
    }

    @Test func submissionNormalizesAnInitiallySuppliedFullWidthPassword() throws {
        var password = "　Ａｄｍｉｎ１２３！　"
        var submittedPassword: String?
        try withPasswordField(password: Binding(get: { password }, set: { password = $0 }),
                              onConnect: { submittedPassword = password }) { field, _ in
            field.sendAction(field.action, to: field.target)
            #expect(submittedPassword == "Admin123!")
            #expect(password == "Admin123!")
        }
    }

    @Test(arguments: ["", " \t\n", "　"]) func emptyPasswordDoesNotStartLogin(_ input: String) throws {
        var password = input
        var connections = 0
        try withPasswordField(password: Binding(get: { password }, set: { password = $0 }),
                              onConnect: { connections += 1 }) { field, _ in
            field.sendAction(field.action, to: field.target)
            #expect(connections == 0)
        }
    }

    @Test func passwordFieldUsesLocalizedPlaceholderInBothLanguages() throws {
        let cases: [(AppLanguage, String)] = [
            (.zhHans, "请输入管理员密码"),
            (.en, "Enter admin password")
        ]
        for (language, expectedPlaceholder) in cases {
            var password = ""
            try withPasswordField(password: Binding(get: { password }, set: { password = $0 }),
                                  language: language) { field, _ in
                #expect(field.placeholderString == expectedPlaceholder)
            }
        }
    }

    @Test(arguments: [false, true]) func passwordFieldRestrictsToRomanInputSourcesAndStripsCJK(_ revealed: Bool) throws {
        var password = ""
        try withPasswordField(password: Binding(get: { password }, set: { password = $0 }),
                              revealed: revealed) { field, editor in
            #expect((field.cell as? NSTextFieldCell)?.allowedInputSourceLocales == [NSAllRomanInputSourcesLocaleIdentifier])
            #expect(editor.allowedInputSourceLocales == [NSAllRomanInputSourcesLocaleIdentifier])
            editor.selectAll(nil)
            editor.insertText("中文Abc123！", replacementRange: editor.selectedRange())
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
            #expect(password == "Abc123!")
            #expect(field.stringValue == "Abc123!")
        }
    }
}
