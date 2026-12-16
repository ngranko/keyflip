import Foundation
import LayoutConversion
import Testing
@testable import Keyflip

/// Slack's composer on the second line of a message: every selection offset
/// reads one unit behind the value that holds the text.
private let before = "первая\nghbdtn"
private let after = "первая\nпривет"

@MainActor
private func makeRewriter(
    showing original: FieldReading, typed: String = "", readsBack: String = after, caretAfter: Int = 12
) -> (FieldRewriter, ScriptedField) {
    let session = TypingSession()
    for character in typed {
        session.handle(TapEvent(kind: .keyDown, keyCode: 0, flags: 0, characters: String(character)))
    }
    let writer = ScriptedField(snapshot(original))
    writer.onType = { [weak writer] in writer?.state = .field(snapshot(reading(value: readsBack, caret: caretAfter))) }
    return (FieldRewriter(session: session, reader: writer, writer: writer, wait: ImmediateWait()), writer)
}

@MainActor
@Test func aSelectionReportedBehindItsTextStillFollows() {
    let original = reading(value: before, caret: 6, selectionLength: 6, selectedText: "ghbdtn")
    let (rewriter, writer) = makeRewriter(showing: original)
    var followed: Bool?
    rewriter.rewrite(Target(text: "ghbdtn", range: original.selectedRange), to: "привет",
                     in: snapshot(original)) { followed = $0.shouldFollow }
    #expect(followed == true)
    #expect(writer.posted == [.init(deleting: 0, text: "привет")])
}

@MainActor
@Test func aCaretReportedBehindTheTypedRunStillFollows() {
    let original = reading(value: before, caret: 12)
    let (rewriter, writer) = makeRewriter(showing: original, typed: "ghbdtn")
    var followed: Bool?
    rewriter.typeOverMirror((text: "ghbdtn", trailing: ""), as: "привет",
                            in: snapshot(original)) { followed = $0.shouldFollow }
    #expect(followed == true)
    #expect(writer.posted == [.init(deleting: 6, text: "привет")])
}

/// Google Sheets in Zen: the cell editor's value is shorter than the selection
/// it reports, before the rewrite and after it.
@MainActor
@Test(arguments: [("ghbd", "прив", 6, true), ("ghbd", "прив", 0, false), ("", "", 0, false)])
func requireEvidenceBeforeFollowingASelectionInATruncatedField(_ before: String, after: String, caretAfter: Int, follows: Bool) {
    let original = reading(value: before, caret: 0, selectionLength: 6, selectedText: "ghbdtn")
    let (rewriter, _) = makeRewriter(showing: original, readsBack: after, caretAfter: caretAfter)
    var followed: Bool?
    rewriter.rewrite(Target(text: "ghbdtn", range: original.selectedRange), to: "привет",
                     in: snapshot(original)) { followed = $0.shouldFollow }
    #expect(followed == follows)
}
