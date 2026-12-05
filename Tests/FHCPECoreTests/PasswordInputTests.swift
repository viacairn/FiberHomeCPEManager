import Testing
import Foundation
@testable import FHCPECore

/// Login entry normalizes characters; only an empty submitted password is rejected.
struct PasswordInputTests {
    @Test func asciiPasswordIsAccepted() {
        #expect(PasswordInput.issue(in: "Test12345,") == nil)
    }

    @Test func fullWidthCharactersAreNormalizedForLogin() {
        #expect(PasswordInput.halfWidth("Test12345，") == "Test12345,")
        #expect(PasswordInput.halfWidth("！ＡＢＣ") == "!ABC")
        #expect(PasswordInput.halfWidth("foo。bar、baz　1") == "foo.bar\\baz 1")
    }

    @Test func surroundingWhitespaceDoesNotProduceAnError() {
        #expect(PasswordInput.issue(in: " Test12345,") == nil)
        #expect(PasswordInput.issue(in: "Test12345, ") == nil)
    }

    @Test func emptyIsDistinct() {
        #expect(PasswordInput.issue(in: "") == .empty)
    }

    @Test func westernOnlyStripsNonASCIICharactersAfterNormalization() {
        #expect(PasswordInput.westernOnly("密码Admin１２３。，！😀") == "Admin123.,!")
        #expect(PasswordInput.westernOnly("中文测试") == "")
    }
}
