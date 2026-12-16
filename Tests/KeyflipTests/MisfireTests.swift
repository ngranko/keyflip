import AppKit
import LayoutConversion
import Testing
@testable import Keyflip

@Suite @MainActor
struct MisfireTests {
    @Test(arguments: [
        ([0.0, 0.05, 0.15, 0.2], true), ([0, 2, 2.1, 2.2], false),
        ([0, 0.1, 0.2, 2], false), ([0, 0.1, 1, 1.1], false),
    ])
    func recognizeOnlyTwoShortTaps(_ times: [Double], fires: Bool) {
        let recognizer = TriggerRecognizer(interval: 0.5)
        let matches = times.enumerated().map { index, time in
            let flags = index.isMultiple(of: 2) ? ModifierKey.option.flagBit : 0
            return recognizer.handle(.init(kind: .flagsChanged, keyCode: 0, flags: flags), at: time)
        }
        #expect(matches == [.none, .none, .none, fires ? .fired : .none])
    }

    private func startTyping(_ text: String) -> TypingSession {
        let session = TypingSession()
        session.handle(.init(kind: .keyDown, keyCode: 0, flags: 0, characters: text))
        return session
    }

    @Test(arguments: [0, 20])
    func rejectBlindDeletionWhenFieldContradictsTyping(_ caret: Int) {
        let field = reading(value: "unrelated", caret: caret)
        let verdict = TargetSelection.choose(in: field, session: startTyping("abc")) { _ in }
        #expect(verdict == .unusable)
    }

    @Test func rejectBlindDeletionOverAnUnreadableSelection() {
        let field = reading(value: "", caret: 3, selectionLength: 5)
        let verdict = TargetSelection.choose(in: field, session: startTyping("abc")) { _ in }
        #expect(verdict == .unusable)
    }

    @Test func convertSmartQuotesInsertedByTheEditor() {
        let field = reading(value: "’тот", caret: 4)
        let verdict = TargetSelection.choose(in: field, session: startTyping("'тот")) { _ in }
        #expect(verdict == .field(Target(text: "’тот", range: NSRange(location: 0, length: 4))))
    }

    @Test func rejectDamageOutsideTheReplacement() {
        let check = WriteVerification.classify(value: "bad привет", selection: NSRange(location: 10, length: 0),
            before: "hey ghbdtn", range: NSRange(location: 4, length: 6), wrote: "привет", over: "ghbdtn")
        #expect(check == .mangled("bad привет"))
    }

    @Test func ignoreADifferentOccurrenceAfterSelectionLag() {
        let field = reading(value: "abc abc", caret: 7)
        let writer = ScriptedField(snapshot(field))
        writer.acceptsSelection = false
        writer.onSelect = { [weak writer] in
            writer?.state = .field(snapshot(reading(value: field.value, caret: 0, selectionLength: 3, selectedText: "abc")))
        }
        let rewriter = FieldRewriter(session: TypingSession(), reader: writer, writer: writer, wait: ImmediateWait())
        var outcome: RewriteOutcome?
        rewriter.rewrite(Target(text: "abc", range: NSRange(location: 4, length: 3)), to: "фис", in: snapshot(field)) { outcome = $0 }
        #expect(outcome == .failed)
        #expect(writer.posted.isEmpty)
    }

    @Test func preserveNewInputDuringKeyPosting() {
        let field = reading(value: "", caret: 0)
        let session = startTyping("abc")
        let writer = ScriptedField(snapshot(field))
        writer.onType = {
            session.end()
            session.handle(.init(kind: .keyDown, keyCode: 0, flags: 0, characters: "new"))
        }
        let rewriter = FieldRewriter(session: session, reader: writer, writer: writer, wait: ImmediateWait())
        var outcome: RewriteOutcome?
        rewriter.typeOverMirror(("abc", ""), as: "фис", in: snapshot(field)) { outcome = $0 }
        #expect(outcome == .failed)
        #expect(session.typed == "new")
    }

    @Test func repairOnlyTheDroppedWordInALongerMessage() {
        let scenario = EditorScenario("hello abc", typed: "abc")
        scenario.editor.acceptsAX = false
        scenario.editor.dropNextInsertion = true
        scenario.rewrite("abc", to: "фис")
        scenario.settle()
        #expect(scenario.results == [.applied])
        #expect(scenario.editor.current.reading.value == "hello фис")
    }

    @Test func preserveAnUnrelatedClipboardChangeDuringZedCopy() {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        board.setString("old", forType: .string)
        let reader = ZedSelectionReader(clipboard: board, wait: ImmediateWait()) {
            board.clearContents()
            board.setString("external", forType: .string)
            return true
        }
        var result: ZedSelectionReader.Result?
        reader.read(isCurrent: { true }) { result = $0 }
        #expect(result == .skip)
        #expect(board.string(forType: .string) == "external")
    }
}
