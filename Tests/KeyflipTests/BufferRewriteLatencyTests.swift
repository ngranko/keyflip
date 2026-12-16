import Foundation
import Testing
@testable import Keyflip

@MainActor
@Test(arguments: ["", "  "])
func bypassSlowSelectionOnlyForTheRecentlyRefusingField(trailing: String) {
    var time: TimeInterval = 0
    let refusals = WriteRefusals(lifetime: 10, now: { time })
    let prefix = "Earlier message при"
    let scenario = EditorScenario(prefix + "d🙂tn" + trailing, typed: "d🙂tn" + trailing, refusals: refusals)
    let editor = scenario.editor
    editor.acceptsAX = false
    editor.delaysSelection = true

    func convert(_ word: String, to output: String, immediate: Bool) {
        scenario.results.removeAll()
        scenario.rewrite(word, to: output)
        editor.deliver()
        #expect(editor.current.reading.value == prefix + (immediate ? output : word) + trailing)
        scenario.settle()
        #expect(scenario.results == [.applied])
        #expect(editor.current.reading.value == prefix + output + trailing)
        #expect(scenario.session.typed == output + trailing)
    }

    convert("d🙂tn", to: "в🙂ет", immediate: false)
    convert("в🙂ет", to: "d🙂tn", immediate: false)
    convert("d🙂tn", to: "в🙂ет", immediate: true)
    editor.current = snapshot(editor.current.reading, id: 456)
    convert("в🙂ет", to: "d🙂tn", immediate: false)
    time = 11
    editor.current = snapshot(editor.current.reading)
    convert("d🙂tn", to: "в🙂ет", immediate: false)
}
