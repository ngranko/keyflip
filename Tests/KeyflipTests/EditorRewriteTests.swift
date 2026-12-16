import Foundation
import LayoutConversion
import Testing
@testable import Keyflip

@MainActor
@Test func confirmedWritesPreserveSpaceCaretAndMirrorAcrossRepeatedConversions() {
    let scenario = EditorScenario("prefix ghbdtn  ")
    scenario.rewrite("ghbdtn", to: "привет")
    #expect(scenario.results.isEmpty)
    scenario.settle()
    #expect(scenario.results == [.applied])
    #expect(scenario.editor.current.reading.value == "prefix привет  ")
    #expect(scenario.session.typed == "prefix привет  ")
    #expect(scenario.editor.current.reading.selectedRange.location == 15)
    scenario.rewrite("привет", to: "ghbdtn")
    scenario.settle()
    #expect(scenario.editor.current.reading.value == "prefix ghbdtn  ")
    #expect(scenario.session.typed == "prefix ghbdtn  ")
}

@MainActor
@Test func aDelayedKeyReplacementMustActuallyReplaceTheOriginal() {
    let scenario = EditorScenario("ghbdtn")
    scenario.editor.acceptsAX = false
    scenario.editor.insertWithoutReplacing = true
    scenario.rewrite("ghbdtn", to: "привет")
    scenario.settle()
    #expect(scenario.editor.current.reading.value == "приветghbdtn")
    #expect(scenario.results == [.unknown])
    #expect(scenario.session.typed.isEmpty)
}

@MainActor
@Test func aReadbackThatTrailsTheKeysIsAskedAgainBeforeGivingUp() {
    let scenario = EditorScenario("ghbdtn")
    scenario.editor.acceptsAX = false
    scenario.rewrite("ghbdtn", to: "привет")
    scenario.wait.advance()
    #expect(scenario.results.isEmpty)
    scenario.settle()
    #expect(scenario.results == [.applied])
}

@MainActor
@Test func repairIsConfirmedOnlyAfterItsOwnDelivery() {
    let scenario = EditorScenario("ghbdtn")
    scenario.editor.acceptsAX = false
    scenario.editor.dropNextInsertion = true
    scenario.rewrite("ghbdtn", to: "привет")
    scenario.deliver()
    #expect(scenario.editor.current.reading.value.isEmpty)
    #expect(scenario.results.isEmpty)
    scenario.settle()
    #expect(scenario.results == [.applied])
    #expect(scenario.editor.current.reading.value == "привет")
}

@MainActor
@Test func repeatedTriggerCannotInterleaveWithPendingEditorDelivery() {
    let scenario = EditorScenario("ghbdtn")
    scenario.rewrite("ghbdtn", to: "привет")
    scenario.rewrite("ghbdtn", to: "привет")
    #expect(scenario.results == [.failed])
    scenario.settle()
    #expect(scenario.results == [.failed, .applied])
    #expect(scenario.editor.current.reading.value == "привет")
}

@MainActor
@Test(arguments: [true, false])
func delayedRewritesMoveCaretToEndBeforeContinuedTyping(usesAX: Bool) {
    let scenario = EditorScenario("🙂 ghbdtn suffix")
    scenario.editor.acceptsAX = usesAX
    scenario.editor.leavesCaretAtStart = true
    scenario.rewrite("ghbdtn", to: "привет🙂")
    scenario.settle()
    #expect(scenario.results == [.applied])
    #expect(scenario.editor.current.reading.selectedRange == NSRange(location: 11, length: 0))
}

@MainActor
@Test func delayedCaretRestorationRetriesWithoutRewritingText() {
    let scenario = EditorScenario("ghbdtn  ")
    scenario.editor.leavesCaretAtStart = true
    scenario.editor.refusedCaretMoves = 2
    scenario.rewrite("ghbdtn", to: "привет")
    scenario.deliver()
    #expect(scenario.results.isEmpty)
    scenario.settle()
    #expect(scenario.results == [.applied])
    #expect(scenario.editor.current.reading.selectedRange == NSRange(location: 8, length: 0))
    #expect(scenario.editor.current.reading.value == "привет  ")
}

@MainActor
@Test func userTypingCancelsPendingCaretRestoration() {
    let scenario = EditorScenario("ghbdtn")
    scenario.editor.leavesCaretAtStart = true
    scenario.editor.refusedCaretMoves = 1
    scenario.rewrite("ghbdtn", to: "привет")
    scenario.deliver()
    scenario.session.handle(TapEvent(kind: .keyDown, keyCode: 0, flags: 0, characters: "x"))
    scenario.settle()
    #expect(scenario.results == [.failed])
    #expect(scenario.editor.current.reading.selectedRange.location == 0)
}

@MainActor
@Test func refusedCaretRestorationDoesNotRetypeConfirmedText() {
    let scenario = EditorScenario("ghbdtn")
    scenario.editor.leavesCaretAtStart = true
    scenario.editor.refusedCaretMoves = 20
    scenario.rewrite("ghbdtn", to: "привет")
    scenario.deliver()
    scenario.settle()
    #expect(scenario.results == [.unknown])
    #expect(scenario.editor.current.reading.value == "привет")
    #expect(scenario.session.typed.isEmpty)
}

@MainActor
@Test func waitForAnInsertionThatArrivesAfterDeletion() {
    let scenario = EditorScenario("prefix ghbdtn")
    scenario.editor.acceptsAX = false
    scenario.editor.dropNextInsertion = true
    scenario.rewrite("ghbdtn", to: "привет")
    scenario.deliver()
    #expect(scenario.editor.current.reading.value == "prefix ")
    scenario.editor.current.reading = reading(value: "prefix привет", caret: 13)
    scenario.settle()
    #expect(scenario.editor.current.reading.value == "prefix привет")
    #expect(scenario.results == [.applied])
}
