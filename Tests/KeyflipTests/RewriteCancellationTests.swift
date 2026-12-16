import Foundation
import LayoutConversion
import Testing
@testable import Keyflip

@MainActor
private final class RewriteScenario {
    var original = snapshot(reading(value: "ghbdtn", caret: 6))
    let session = TypingSession()
    let wait = ManualWait()
    let field: ScriptedField
    let rewriter: FieldRewriter
    var results: [RewriteOutcome] = []

    init() {
        field = ScriptedField(original)
        rewriter = FieldRewriter(session: session, reader: field, writer: field, wait: wait)
        session.handle(.init(kind: .keyDown, keyCode: 0, flags: 0, characters: "ghbdtn"))
    }

    func start() {
        rewriter.rewrite(Target(text: "ghbdtn", range: NSRange(location: 0, length: 6)),
                         to: "привет", in: original) { self.results.append($0) }
    }
}

@MainActor
@Test(arguments: [true, false])
func stopBeforeEditingWhenTypingChangesDuringOrBeforeFocusCheck(duringCheck: Bool) {
    let scenario = RewriteScenario()
    scenario.original.inputRevision = scenario.session.inputRevision
    let type = { [session = scenario.session] in
        session.handle(TapEvent(kind: .keyDown, keyCode: 0, flags: 0, characters: "x"))
    }
    if duringCheck { scenario.field.onFocus = type } else { type() }
    scenario.start()
    scenario.wait.drain()
    #expect(scenario.field.replacements.isEmpty && scenario.field.posted.isEmpty)
    #expect(scenario.results == [.failed])
}

@MainActor
@Test func refuseToEditASecureField() {
    let scenario = RewriteScenario()
    scenario.field.state = .secure
    scenario.start()
    #expect(scenario.field.replacements.isEmpty && scenario.field.posted.isEmpty)
    #expect(scenario.results == [.failed])
}

@MainActor
@Test func stopRecoveryWithoutFallingBackToAnOldSnapshot() {
    let scenario = RewriteScenario()
    scenario.field.write = .declined
    scenario.field.state = .field(snapshot(reading(value: "gh", caret: 6)))
    scenario.start()
    scenario.wait.drain()
    #expect(scenario.field.posted.isEmpty)
    #expect(scenario.results == [.failed])
}

@MainActor
@Test func doNotRepairIntoAnotherFieldInTheSameApp() {
    let scenario = RewriteScenario()
    scenario.start()
    scenario.field.state = .field(snapshot(reading(value: "", caret: 0), id: 456))
    scenario.wait.drain()
    #expect(scenario.field.posted == [.init(deleting: 0, text: "привет")])
    #expect(scenario.results.map(\.shouldFollow) == [false])
}

@MainActor
@Test func stopWhenFocusDisappearsWhileSelecting() {
    let scenario = RewriteScenario()
    scenario.field.onSelect = { [weak field = scenario.field] in field?.state = .noFocus }
    scenario.start()
    scenario.wait.drain()
    #expect(scenario.field.posted.isEmpty)
    #expect(scenario.results == [.failed])
}

@MainActor
@Test func cancelPendingDeletionAfterAClick() {
    let scenario = RewriteScenario()
    scenario.field.acceptsSelection = false
    scenario.start()
    scenario.session.handle(.init(kind: .mouseDown, keyCode: 0, flags: 0))
    scenario.wait.drain()
    #expect(scenario.results == [.failed])
    #expect(scenario.field.posted.isEmpty)
}

@MainActor
@Test(arguments: [
    (FieldAccess.CaretRestore.collapsed, true), (.collapsed, false), (.selectionHeld, true),
    (.wrongPosition, true), (.textChanged, true), (.unreadable, true)
])
func deleteOnlyAtAConfirmedCaretWithFreshTyping(_ caret: FieldAccess.CaretRestore, fresh: Bool) {
    let scenario = RewriteScenario()
    scenario.field.acceptsSelection = false
    scenario.field.caret = caret
    if !fresh { scenario.session.end() }
    scenario.field.onType = { [weak field = scenario.field] in
        field?.state = .field(snapshot(reading(value: "привет", caret: 6)))
    }
    scenario.start()
    scenario.wait.drain()
    if fresh && caret == .collapsed {
        #expect(scenario.results == [.applied])
        #expect(scenario.field.posted == [.init(deleting: 6, text: "привет")])
    } else {
        #expect(scenario.results == [.failed])
        #expect(scenario.field.posted.isEmpty)
    }
}

@MainActor
@Test func neverRepeatAnUnreadableWrite() {
    let scenario = RewriteScenario()
    scenario.field.write = .wrote
    scenario.start()
    scenario.wait.drain()
    #expect(scenario.results == [.unknown])
    #expect(scenario.field.replacements == ["привет"] && scenario.field.posted.isEmpty)
}

@MainActor
@Test func rewriteFreshTypingInATerminalWithNoReadableValue() {
    let original = snapshot(reading(app: "cmux", value: "", caret: 0))
    let session = TypingSession()
    session.handle(.init(kind: .keyDown, keyCode: 0, flags: 0, characters: "ghbdtn "))
    let verdict = TargetSelection.choose(in: original.reading, session: session) { _ in }
    guard case .mirror(let text, let trailing) = verdict else {
        Issue.record("Fresh terminal typing must reach the mirror rewrite")
        return
    }
    let field = ScriptedField(original)
    let rewriter = FieldRewriter(session: session, reader: field, writer: field, wait: ImmediateWait())
    var result: RewriteOutcome?
    rewriter.typeOverMirror((text, trailing), as: "привет", in: original) { result = $0 }
    #expect(result?.shouldFollow == true)
    #expect(field.posted == [.init(deleting: 7, text: "привет ")])
    #expect(session.typed == "привет ")
}
