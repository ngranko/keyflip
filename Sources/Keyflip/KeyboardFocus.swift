import AppKit
import CoreGraphics
import os

/// The process the window server routes keystrokes to. Raycast types into a
/// non-activating panel while the app behind it stays frontmost, so on
/// 2026-12-16 a trigger in Raycast resolved to Slack, waited on Slack's
/// Accessibility activation and was dropped.
final class KeyboardFocus: @unchecked Sendable {
    static let shared = KeyboardFocus()

    private let target = OSAllocatedUnfairLock(initialState: pid_t(0))
    private var port: CFMachPort?

    /// Listen-only, so it can never hold input (ADR 0009), and separate from
    /// the main tap because the target fields are filled in only once an event
    /// has been routed, after the session tap has seen it.
    @MainActor func watch() {
        guard port == nil else { return }
        let mask: CGEventMask = (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.flagsChanged.rawValue)
            | (1 << CGEventType.leftMouseDown.rawValue)
        guard let created = CGEvent.tapCreate(
            tap: .cgAnnotatedSessionEventTap, place: .tailAppendEventTap, options: .listenOnly,
            eventsOfInterest: mask, callback: { _, type, event, info in
                if let info { Unmanaged<KeyboardFocus>.fromOpaque(info).takeUnretainedValue().note(type, event) }
                return Unmanaged.passUnretained(event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return }
        port = created
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, created, 0), .commonModes)
        CGEvent.tapEnable(tap: created, enable: true)
    }

    private func note(_ type: CGEventType, _ event: CGEvent) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let port { CGEvent.tapEnable(tap: port, enable: true) }
            return
        }
        let pid = pid_t(truncatingIfNeeded: event.getIntegerValueField(.eventTargetUnixProcessID))
        if pid > 0 { target.withLock { $0 = pid } }
    }

    /// Where the keyboard goes, or the frontmost app when nothing says.
    func applicationPID() -> pid_t? {
        let pid = target.withLock { $0 }
        if pid > 0, NSRunningApplication(processIdentifier: pid) != nil { return pid }
        return NSWorkspace.shared.frontmostApplication?.processIdentifier
    }
}
