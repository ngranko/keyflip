import LayoutConversion
import Foundation

protocol FieldWriter {
    func replace(_ snapshot: FieldSnapshot, range: NSRange, with newText: String) -> FieldAccess.WriteAttempt

    func verify(_ snapshot: FieldSnapshot, range: NSRange, wrote newText: String, over original: String) -> FieldAccess.WriteCheck

    func select(_ snapshot: FieldSnapshot, range: NSRange, expecting text: String) -> Bool
    func restoreCaret(_ snapshot: FieldSnapshot, expecting text: String) -> FieldAccess.CaretRestore
    func typeKeys(deleting count: Int, with text: String) -> Bool
}

struct AXFieldWriter: FieldWriter {
    let session: TypingSession

    func replace(_ snapshot: FieldSnapshot, range: NSRange, with newText: String) -> FieldAccess.WriteAttempt {
        AXBudget.run {
            FieldAccess.replace(snapshot, range: range, with: newText) {
                snapshot.inputRevision == session.inputRevision
            }
        }
    }

    func verify(_ snapshot: FieldSnapshot, range: NSRange, wrote newText: String, over original: String) -> FieldAccess.WriteCheck {
        AXBudget.run { FieldAccess.verify(snapshot, range: range, wrote: newText, over: original) }
    }

    func select(_ snapshot: FieldSnapshot, range: NSRange, expecting text: String) -> Bool {
        AXBudget.run { FieldAccess.select(snapshot, range: range, expecting: text) }
    }

    func restoreCaret(_ snapshot: FieldSnapshot, expecting text: String) -> FieldAccess.CaretRestore {
        AXBudget.run { FieldAccess.restoreCaret(snapshot, expecting: text) }
    }

    func typeKeys(deleting count: Int, with text: String) -> Bool {
        KeyboardOutput.replace(deleting: count, with: text)
    }
}

@MainActor
protocol Wait {
    func after(_ delay: TimeInterval, then work: @escaping () -> Void)
}

struct MainActorWait: Wait {
    func after(_ delay: TimeInterval, then work: @escaping () -> Void) {
        Task {
            try? await Task.sleep(for: .seconds(delay))
            work()
        }
    }
}
