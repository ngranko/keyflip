import AppKit
import LayoutConversion

struct FieldHandle {
    let element: AXUIElement?
    static func ax(_ element: AXUIElement) -> FieldHandle { FieldHandle(element: element) }
    static var none: FieldHandle { FieldHandle(element: nil) }

    // Non-activating panels can receive keys while another app stays frontmost.
    var application: NSRunningApplication? {
        var pid: pid_t = 0
        guard let element, AXUIElementGetPid(element, &pid) == .success else { return nil }
        return NSRunningApplication(processIdentifier: pid)
    }

    func matches(_ other: FieldHandle) -> Bool {
        guard let element, let other = other.element else { return false }
        return CFEqual(element, other)
    }
}

struct FieldSnapshot {
    var handle: FieldHandle
    var reading: FieldReading
    var inputRevision: UInt64? = nil
}

enum FieldRead {
    case field(FieldSnapshot), noFocus, markedText, secure, unavailable, unsupported

    var accessibilityAvailable: Bool {
        if case .unavailable = self { return false }
        return true
    }
}

protocol FieldReader {
    func read() -> FieldRead
    func isFocused(_ snapshot: FieldSnapshot) -> Bool
}

struct AXFieldReader: FieldReader {
    func read() -> FieldRead {
        AXBudget.run {
            let result = FieldAccess.read()
            return AXBudget.expired ? .unsupported : result
        }
    }

    func isFocused(_ snapshot: FieldSnapshot) -> Bool { AXBudget.run { FieldAccess.isFocused(snapshot) } }
}
