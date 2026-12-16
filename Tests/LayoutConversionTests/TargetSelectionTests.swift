import Foundation
import LayoutConversion
import Testing

private func choose(_ value: String, caret: Int, length: Int = 0, selected: String = "", typed: String = "") -> TargetVerdict {
    let field = FieldReading(app: "Editor", role: "AXTextArea", value: value,
                             selectedRange: NSRange(location: caret, length: length), selectedText: selected)
    let session = TypingSession()
    if !typed.isEmpty { session.handle(.init(kind: .keyDown, keyCode: 0, flags: 0, characters: typed)) }
    return TargetSelection.choose(in: field, session: session) { _ in }
}

@Test func preferExplicitSelectionOverFreshTyping() {
    let verdict = choose("привет мир", caret: 0, length: 6, selected: "привет", typed: "агдд")
    #expect(verdict == .field(Target(text: "привет", range: NSRange(location: 0, length: 6))))
}

@Test(arguments: [5, 99])
func recoverSelectionFromAvailableFieldText(length: Int) {
    let verdict = choose("hello world", caret: 6, length: length)
    #expect(verdict == .field(Target(text: "world", range: NSRange(location: 6, length: 5))))
}

@Test func leaveOldWordsAloneWithoutFreshText() {
    #expect(choose("hello", caret: 5) == .none)
    #expect(choose("hello  ", caret: 7, typed: "  ") == .none)
}

@Test(arguments: [
    ("focal-length-data-агдд", 22, "агдд", "агдд", 18),
    ("hello world", 8, "hello wo", "wo", 6),
    ("🙂 hello,  ", 11, "🙂 hello,  ", "hello,", 3),
    ("ghjgf", 5, "earlier ghjgf", "ghjgf", 0),
])
func targetOnlyTheFreshRunBeforeTheCaret(_ value: String, caret: Int, typed: String, word: String, start: Int) {
    let verdict = choose(value, caret: caret, typed: typed)
    #expect(verdict == .field(Target(text: word, range: NSRange(location: start, length: word.utf16.count))))
}

@Test func rejectAContradictoryField() {
    #expect(choose("hello world", caret: 11, typed: "xyz") == .unusable)
}

@Test(arguments: [3, 15])
func trustTypingWhenOnlyTheCaretDisagrees(caret: Int) {
    let verdict = choose("привет ghbdtn", caret: caret, typed: "ghbdtn")
    #expect(verdict == .mirror(text: "ghbdtn", trailing: ""))
}

@Test func convertTheWholeTypedWordWhenTheEditorExposesOnlyItsSuffix() {
    #expect(choose("(", caret: 1, typed: "Ищщдуфт(") == .mirror(text: "Ищщдуфт(", trailing: ""))
}

@Test func allowWholeFieldWritesOnlyWhenNoOtherTextWouldBeAffected() {
    let range = NSRange(location: 1, length: 4)
    #expect(range.spansEverything(in: " word\n"))
    #expect(!range.spansEverything(in: "xword "))
    #expect(!range.spansEverything(in: " word!"))
    #expect(!range.spansEverything(in: "word"))
}
