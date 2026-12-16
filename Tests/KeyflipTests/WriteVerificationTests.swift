import Foundation
import Testing
@testable import Keyflip

@MainActor
@Test(arguments: [true, false])
func acceptBrowserAutocompleteOnlyWhenTheSuffixIsSelected(selected: Bool) {
    let scenario = EditorScenario("еуые")
    scenario.rewrite("еуые", to: "test")
    scenario.editor.deliver()
    let field = reading(value: "test.example", caret: selected ? 4 : 12, selectionLength: selected ? 8 : 0,
                        selectedText: selected ? ".example" : "")
    scenario.editor.current.reading = field
    scenario.settle()
    #expect(scenario.results == [selected ? .applied : .failed])
    #expect(scenario.editor.current.reading.selectedRange == field.selectedRange)
    #expect(scenario.editor.current.reading.value == field.value)
}

@MainActor
@Test(arguments: ["", "hi "])
func recoverWhenTheEditorOnlyErasesTheTarget(prefix: String) {
    let scenario = EditorScenario(prefix + "еуые ")
    scenario.rewrite("еуые", to: "test")
    scenario.editor.deliver()
    scenario.editor.current.reading = reading(value: prefix, caret: prefix.utf16.count)
    scenario.settle()
    #expect(scenario.results == [.applied])
    #expect(scenario.editor.current.reading.value == prefix + "test ")
}

@MainActor
@Test func recoverAnIgnoredWriteWithoutDuplicatingText() {
    let scenario = EditorScenario("ghbdtn")
    scenario.rewrite("ghbdtn", to: "привет")
    scenario.editor.deliver()
    scenario.editor.current.reading = reading(value: "ghbdtn", caret: 6)
    scenario.settle()
    #expect(scenario.results == [.applied])
    #expect(scenario.editor.current.reading.value == "привет")
}
