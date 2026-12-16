import Foundation
import Testing
@testable import Keyflip

@Test func declineWrapperAndStaticTextRoles() {
    for role in ["AXGroup", "AXWebArea", "AXStaticText", "AXWindow", "?"] {
        #expect(!FieldAccess.supportsTextInput(role: role))
    }
    for role in ["AXTextField", "AXTextArea", "AXComboBox"] {
        #expect(FieldAccess.supportsTextInput(role: role))
    }
}

@Test func requireExactCaretPositionBeforeDeletion() {
    #expect(FieldAccess.confirmCaret(NSRange(location: 4, length: 0), at: 8,
                                    in: "wordword", expecting: "word") == .wrongPosition)
    #expect(FieldAccess.confirmCaret(NSRange(location: 4, length: 4), at: 8,
                                    in: "wordword", expecting: "word") == .selectionHeld)
}

@Test func requireMatchingTextBehindTheRestoredCaret() {
    #expect(FieldAccess.confirmCaret(NSRange(location: 8, length: 0), at: 8,
                                    in: "wordelse", expecting: "word") == .textChanged)
    #expect(FieldAccess.confirmCaret(NSRange(location: 8, length: 0), at: 8,
                                    in: "", expecting: "word") == .textChanged)
    #expect(FieldAccess.confirmCaret(NSRange(location: 8, length: 0), at: 8,
                                    in: "wordword", expecting: "word") == .collapsed)
}

@Test func verifyCaretTextUsingUTF16Offsets() {
    let value = "🙂 привет "
    #expect(FieldAccess.confirmCaret(NSRange(location: value.utf16.count, length: 0),
                                    at: value.utf16.count, in: value,
                                    expecting: "привет ") == .collapsed)
}

@Test func redactSensitiveContentFromDiagnostics() {
    let token = UUID().uuidString
    let secret = "private-\(token)\nmessage"
    let description = DebugLog.describeText(secret)
    #expect(!description.contains(token))
    #expect(!description.contains("message"))
    #expect(description.contains(String(secret.utf16.count)))
}
