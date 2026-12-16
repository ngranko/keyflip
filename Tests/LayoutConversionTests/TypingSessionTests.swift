import Foundation
import LayoutConversion
import Testing
import os

private let backspace = TapEvent(kind: .keyDown, keyCode: 0x33, flags: 0)

private func type(_ text: String, into session: TypingSession) {
    for character in text {
        session.handle(.init(kind: .keyDown, keyCode: 0, flags: 0, characters: String(character)))
    }
}

@Test(arguments: [
    TapEvent(kind: .mouseDown, keyCode: 0, flags: 0),
    TapEvent(kind: .keyDown, keyCode: 0x7B, flags: 0),
    TapEvent(kind: .keyDown, keyCode: 0x09, flags: ModifierKey.command.flagBit, characters: "v"),
    TapEvent(kind: .keyDown, keyCode: 0x33, flags: ModifierKey.option.flagBit),
    TapEvent(kind: .keyDown, keyCode: 0x24, flags: 0),
    TapEvent(kind: .keyDown, keyCode: 0x75, flags: 0),
    TapEvent(kind: .keyDown, keyCode: 0x60, flags: 0, characters: "\u{F708}"),
    TapEvent(kind: .keyDown, keyCode: 0, flags: 0),
])
func preventBlindDeletionAfterInterruptedTyping(_ interruption: TapEvent) {
    let session = TypingSession()
    type("old text", into: session)
    session.handle(interruption)
    #expect(session.lastRun == nil)
    type("new", into: session)
    #expect(session.lastRun?.text == "new")
}

@Test func backspaceRemovesOneCharacterWithoutExtendingIntoOlderText() {
    let session = TypingSession()
    type("a🙂", into: session)
    session.handle(backspace)
    #expect(session.lastRun?.text == "a")
    session.handle(backspace)
    session.handle(backspace)
    let field = FieldReading(app: "Editor", role: "AXTextField", value: "old",
                             selectedRange: NSRange(location: 3, length: 0), selectedText: "")
    #expect(TargetSelection.choose(in: field, session: session, note: { _ in }) == .none)
}

@Test func discardUnreliableTypingAfterAnOversizedReplacement() {
    let session = TypingSession()
    type("abc", into: session)
    session.replaceTail(4, with: "фис")
    #expect(session.lastRun == nil)
}

@Test func reportUnknownKeyTextWithoutRecordingCharacters() {
    let reports = OSAllocatedUnfairLock(initialState: [SessionReset]())
    let session = TypingSession { report in reports.withLock { $0.append(report) } }
    session.handle(TapEvent(kind: .keyDown, keyCode: 0, flags: 0, characters: "🙂ab"))
    session.handle(TapEvent(kind: .keyDown, keyCode: 0, flags: 0))
    let report = reports.withLock { $0.first }
    #expect(report?.reason == .emptyKeyText)
    #expect(report?.mirroredUTF16 == 4)
    #expect(!String(describing: report).contains("🙂ab"))
}
