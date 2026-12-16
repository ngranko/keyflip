import AppKit
import Testing
@testable import Keyflip

@MainActor
struct MenuKeyboardTests {
    @Test func skipBlockedChoicesAndFreeThePreviousLayoutForTheOtherSlot() throws {
        let suite = "KeyflipMenuTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let pair = Pair(settings: SettingsStore(defaults: defaults), catalog: ScriptedCatalog(enabled: ["a", "b", "c"]))
        let view = PairColumnsView(pair: pair)
        _ = view.becomeFirstResponder()
        for key in [Key.down, .right, .right, .space] { view.keyDown(with: press(key)) }
        #expect(pair.slotA == "c")
        #expect(pair.slotB == "b")
        for key in [Key.left, .left, .enter] { view.keyDown(with: press(key)) }
        #expect(pair.slotA == "c")
        #expect(pair.slotB == "a")
    }

    @Test func disablingTheFocusedLayoutPreventsKeyboardActivation() {
        var presses = 0
        let row = LayoutRow(title: "Layout", on: false, disabled: false) { presses += 1 }
        let view = MenuControlsView()
        view.registerControls([row])
        _ = view.becomeFirstResponder()
        view.keyDown(with: press(.enter))
        #expect(presses == 1)
        row.set(on: false, disabled: true)
        view.keyDown(with: press(.enter))
        #expect(presses == 1)
    }

    @Test func exitingAnOldControlDoesNotClearTheNewFocus() {
        var selections: [Int] = []
        let first = HoverView(frame: .zero) { selections.append(1) }
        let second = HoverView(frame: .zero) { selections.append(2) }
        let view = MenuControlsView()
        view.registerControls([first, second])
        first.mouseEntered(with: crossBoundary(.mouseEntered))
        second.mouseEntered(with: crossBoundary(.mouseEntered))
        first.mouseExited(with: crossBoundary(.mouseExited))
        view.keyDown(with: press(.space))
        #expect(selections == [2])
    }

    private func crossBoundary(_ type: NSEvent.EventType) -> NSEvent {
        NSEvent.enterExitEvent(with: type, location: .zero, modifierFlags: [], timestamp: 0,
                              windowNumber: 0, context: nil, eventNumber: 0,
                              trackingNumber: 0, userData: nil)!
    }

    private enum Key: UInt16 {
        case enter = 36, space = 49, left = 123, right = 124, down = 125
    }

    private func press(_ key: Key) -> NSEvent {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                        timestamp: 0, windowNumber: 0, context: nil, characters: "",
                        charactersIgnoringModifiers: "", isARepeat: false, keyCode: key.rawValue)!
    }
}
