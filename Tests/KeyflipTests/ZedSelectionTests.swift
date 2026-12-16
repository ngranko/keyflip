import AppKit
import Foundation
import LayoutConversion
import Testing
@testable import Keyflip

private func encodeSelection(_ text: String, entireLine: Bool = false) -> Data {
    Data("[{\"len\":\(text.utf8.count),\"is_entire_line\":\(entireLine)}]".utf8)
}

@MainActor
@Test func acceptOnlyASingleExplicitZedSelection() {
    let text = "привет🙂"
    #expect(ZedSelectionReader.validateSelection(text, metadata: encodeSelection(text)) == .selection(text))
    #expect(ZedSelectionReader.validateSelection(text, metadata: encodeSelection(text, entireLine: true)) == .currentLine)
    for invalid in ["[]", "[{},{}]", "[{\"len\":1,\"is_entire_line\":false}]", "invalid"] {
        #expect(ZedSelectionReader.validateSelection(text, metadata: Data(invalid.utf8)) == .skip)
    }
    let multiple = Data(#"[{"len":1,"is_entire_line":false},{"len":1,"is_entire_line":false}]"#.utf8)
    #expect(ZedSelectionReader.validateSelection("xy", metadata: multiple) == .skip)
    let long = String(repeating: "x", count: 4097)
    #expect(ZedSelectionReader.validateSelection(long, metadata: encodeSelection(long)) == .skip)
    #expect(ZedSelectionReader.validateSelection("", metadata: encodeSelection("")) == .skip)
}

@MainActor
@Test func restoreEveryClipboardFormatAfterReadingZedSelection() {
    let clipboard = NSPasteboard.withUniqueName()
    defer { clipboard.releaseGlobally() }
    clipboard.setString("previous", forType: .string)
    let custom = NSPasteboard.PasteboardType("test-custom")
    clipboard.setData(Data([1, 2, 3]), forType: custom)
    let wait = ManualWait()
    let reader = ZedSelectionReader(clipboard: clipboard, wait: wait) {
        clipboard.clearContents()
        clipboard.setString("ghbdtn", forType: .string)
        clipboard.setData(encodeSelection("ghbdtn"), forType: .init("zed-metadata"))
        return true
    }
    var result: ZedSelectionReader.Result?
    reader.read(isCurrent: { true }) { result = $0 }
    wait.drain()
    #expect(result == .selection("ghbdtn"))
    #expect(clipboard.string(forType: .string) == "previous")
    #expect(clipboard.data(forType: custom) == Data([1, 2, 3]))
}

@MainActor
@Test func cancelledCopyCannotRewriteOrClobberANewerClipboard() {
    let clipboard = NSPasteboard.withUniqueName()
    defer { clipboard.releaseGlobally() }
    let wait = ManualWait()
    var current = true
    let reader = ZedSelectionReader(clipboard: clipboard, wait: wait) { true }
    var results: [ZedSelectionReader.Result] = []
    reader.read(isCurrent: { current }) { results.append($0) }
    current = false
    clipboard.clearContents()
    clipboard.setString("new user copy", forType: .string)
    wait.drain()
    #expect(results.count == 1 && results[0] == .skip)
    #expect(clipboard.string(forType: .string) == "new user copy")
}

@MainActor
@Test func unchangedClipboardIsNeverMistakenForANewSelection() {
    let clipboard = NSPasteboard.withUniqueName()
    defer { clipboard.releaseGlobally() }
    clipboard.setString("old", forType: .string)
    clipboard.setData(encodeSelection("old"), forType: .init("zed-metadata"))
    let wait = ManualWait()
    let reader = ZedSelectionReader(clipboard: clipboard, wait: wait) { true }
    var results: [ZedSelectionReader.Result] = []
    reader.read(isCurrent: { true }) { results.append($0) }
    wait.drain()
    #expect(results.count == 1 && results[0] == .skip)
    #expect(clipboard.string(forType: .string) == "old")
}

@MainActor
@Test(arguments: [false, true])
func copiedSelectionUsesNoDeletionAndStillCancelsWhenInputChanges(cancel: Bool) {
    let original = snapshot(reading(app: "Zed", role: "AXWindow", value: "", caret: 0))
    let session = LayoutConversion.TypingSession()
    let writer = ScriptedField(original)
    let wait = ManualWait()
    let rewriter = FieldRewriter(session: session, reader: writer,
                                 writer: writer, wait: wait)
    var outcome: RewriteOutcome?
    rewriter.typeOverCopiedSelection("привет", in: original) { outcome = $0 }
    #expect(writer.posted == [.init(deleting: 0, text: "привет")])
    if cancel { session.end() }
    wait.drain()
    #expect(outcome == (cancel ? .failed : .posted))
}
