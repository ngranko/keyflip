import Foundation
import LayoutConversion
@testable import Keyflip

final class EditorModel: FieldReader, FieldWriter {
    var current: FieldSnapshot
    var acceptsAX = true
    var leavesCaretAtStart = false
    var refusedCaretMoves = 0
    var dropNextInsertion = false
    var insertWithoutReplacing = false
    var delaysSelection = false
    private var deliveries: [() -> Void] = []

    init(_ text: String) { current = snapshot(reading(value: text, caret: text.utf16.count)) }
    func read() -> FieldRead { .field(current) }
    func isFocused(_ snapshot: FieldSnapshot) -> Bool { current.handle.matches(snapshot.handle) }
    func deliver() { let pending = deliveries; deliveries = []; pending.forEach { $0() } }

    func replace(_ snapshot: FieldSnapshot, range: NSRange, with text: String) -> FieldAccess.WriteAttempt {
        guard acceptsAX else { return .refused }
        deliveries.append { self.apply(text, to: range) }
        return .wrote
    }

    func verify(_ snapshot: FieldSnapshot, range: NSRange, wrote text: String, over original: String) -> FieldAccess.WriteCheck {
        WriteVerification.classify(value: current.reading.value, selection: current.reading.selectedRange,
                                   before: snapshot.reading.value, range: range, wrote: text, over: original)
    }

    func select(_ snapshot: FieldSnapshot, range: NSRange, expecting text: String) -> Bool {
        let value = current.reading.value as NSString
        guard range.upperBound <= value.length, value.substring(with: range) == text else { return false }
        if delaysSelection {
            deliveries.append {
                self.current.reading.selectedRange = range
                self.current.reading.selectedText = text
            }
            return false
        }
        current.reading.selectedRange = range
        current.reading.selectedText = text
        return true
    }

    func restoreCaret(_ snapshot: FieldSnapshot, expecting text: String) -> FieldAccess.CaretRestore {
        if refusedCaretMoves > 0 { refusedCaretMoves -= 1; return .wrongPosition }
        current.reading.selectedRange = NSRange(location: snapshot.reading.selectedRange.upperBound, length: 0)
        current.reading.selectedText = ""
        return FieldAccess.confirmCaret(current.reading.selectedRange, at: snapshot.reading.selectedRange.upperBound,
                                        in: current.reading.value, expecting: text)
    }

    func typeKeys(deleting count: Int, with text: String) -> Bool {
        deliveries.append {
            let selection = self.current.reading.selectedRange
            let remaining = max(0, count - (selection.length > 0 ? 1 : 0))
            let prefix = (self.current.reading.value as NSString).substring(to: selection.location)
            let start = prefix.dropLast(remaining).utf16.count
            let range = NSRange(location: start, length: selection.upperBound - start)
            self.apply(self.dropNextInsertion ? "" : text, to: range)
            self.dropNextInsertion = false
        }
        return true
    }

    private func apply(_ text: String, to range: NSRange) {
        let range = insertWithoutReplacing ? NSRange(location: range.location, length: 0) : range
        current.reading.value = (current.reading.value as NSString).replacingCharacters(in: range, with: text)
        current.reading.selectedRange = NSRange(location: range.location + (leavesCaretAtStart ? 0 : text.utf16.count), length: 0)
        current.reading.selectedText = ""
    }
}

@MainActor
final class ManualWait: Wait {
    private var callbacks: [() -> Void] = []
    func after(_ delay: TimeInterval, then work: @escaping () -> Void) { callbacks.append(work) }
    func advance() { if !callbacks.isEmpty { callbacks.removeFirst()() } }
    func drain(delivering deliver: () -> Void = {}) {
        while !callbacks.isEmpty {
            deliver()
            advance()
        }
        deliver()
    }
}

@MainActor
final class EditorScenario {
    let editor: EditorModel
    let session = TypingSession()
    let wait = ManualWait()
    let rewriter: FieldRewriter
    var results: [RewriteOutcome] = []

    init(_ text: String, typed: String? = nil, refusals: WriteRefusals = WriteRefusals()) {
        editor = EditorModel(text)
        rewriter = FieldRewriter(session: session, reader: editor, writer: editor, wait: wait, refusals: refusals)
        session.handle(TapEvent(kind: .keyDown, keyCode: 0, flags: 0, characters: typed ?? text))
    }

    func rewrite(_ text: String, to output: String) {
        let range = (editor.current.reading.value as NSString).range(of: text)
        rewriter.rewrite(Target(text: text, range: range), to: output, in: editor.current) {
            self.results.append($0)
        }
    }

    func settle() { wait.drain(delivering: editor.deliver) }
    func deliver() { editor.deliver(); wait.advance() }
}
