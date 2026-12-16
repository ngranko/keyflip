import ApplicationServices
import Foundation
import LayoutConversion
@testable import Keyflip

final class ScriptedField: FieldReader, FieldWriter {
    struct Output: Equatable {
        let deleting: Int
        let text: String
    }

    var state: FieldRead
    var onFocus: (() -> Void)?
    var onSelect: (() -> Void)?
    var onType: (() -> Void)?
    var acceptsSelection = true
    var caret: FieldAccess.CaretRestore = .collapsed
    var write: FieldAccess.WriteAttempt = .refused
    private(set) var posted: [Output] = []
    private(set) var replacements: [String] = []

    init(_ snapshot: FieldSnapshot) { state = .field(snapshot) }
    func read() -> FieldRead { state }

    func isFocused(_ snapshot: FieldSnapshot) -> Bool {
        onFocus?()
        guard case .field(let current) = state else { return false }
        return current.handle.matches(snapshot.handle)
    }

    func replace(_ snapshot: FieldSnapshot, range: NSRange, with text: String) -> FieldAccess.WriteAttempt {
        replacements.append(text)
        return write
    }

    func verify(_ snapshot: FieldSnapshot, range: NSRange, wrote text: String, over original: String) -> FieldAccess.WriteCheck {
        .unreadable
    }

    func select(_ snapshot: FieldSnapshot, range: NSRange, expecting text: String) -> Bool {
        onSelect?()
        return acceptsSelection
    }

    func restoreCaret(_ snapshot: FieldSnapshot, expecting text: String) -> FieldAccess.CaretRestore { caret }

    func typeKeys(deleting count: Int, with text: String) -> Bool {
        posted.append(Output(deleting: count, text: text))
        onType?()
        return true
    }
}

struct ImmediateWait: Wait {
    func after(_ delay: TimeInterval, then work: @escaping () -> Void) { work() }
}

func reading(
    app: String = "TestApp",
    role: String = "AXTextArea",
    value: String,
    caret: Int,
    selectionLength: Int = 0,
    selectedText: String = ""
) -> FieldReading {
    FieldReading(
        app: app,
        role: role,
        value: value,
        selectedRange: NSRange(location: caret, length: selectionLength),
        selectedText: selectedText
    )
}

func snapshot(_ reading: FieldReading, id: pid_t = 123) -> FieldSnapshot {
    FieldSnapshot(handle: .ax(AXUIElementCreateApplication(id)), reading: reading)
}
