import ApplicationServices
import AppKit
import os

enum ElectronAccessibility {
    private static let activation = OSAllocatedUnfairLock(initialState: AccessibilityActivation())

    static func prepareFrontmost() {
        guard let app = NSWorkspace.shared.frontmostApplication else { return }
        AXBudget.run { enableIfNeeded(in: AXUIElementCreateApplication(app.processIdentifier)) }
    }

    static func remainingDelay(for pid: pid_t) -> TimeInterval {
        activation.withLock { $0.remainingDelay(for: pid, now: ProcessInfo.processInfo.systemUptime) }
    }

    static func enableIfNeeded(in app: AXUIElement) {
        // Chromium also activates native AX support when assistive clients read
        // the application role. Focus and title queries alone do not do this.
        _ = app.read(kAXRoleAttribute)
        var pid: pid_t = 0
        guard AXUIElementGetPid(app, &pid) == .success, remainingDelay(for: pid) == 0,
              let value = app.read("AXManualAccessibility"), CFGetTypeID(value) == CFBooleanGetTypeID(),
              !CFBooleanGetValue((value as! CFBoolean)) else { return }
        activation.withLock { [pid] in $0.begin(for: pid, now: ProcessInfo.processInfo.systemUptime) }
        let enabled = app.set("AXManualAccessibility", kCFBooleanTrue)
        if !enabled { activation.withLock { [pid] in $0.cancel(for: pid) } }
        DebugLog.event("ax enable manual accessibility \(enabled)")
    }
}

struct AccessibilityActivation {
    private var deadlines: [pid_t: TimeInterval] = [:]

    mutating func begin(for pid: pid_t, now: TimeInterval) {
        guard remainingDelay(for: pid, now: now) == 0 else { return }
        deadlines = deadlines.filter { $0.value > now }
        // Electron debounces activation for two seconds; another write restarts it.
        deadlines[pid] = now + 2.5
    }

    func remainingDelay(for pid: pid_t, now: TimeInterval) -> TimeInterval {
        max(0, (deadlines[pid] ?? now) - now)
    }

    mutating func cancel(for pid: pid_t) { deadlines.removeValue(forKey: pid) }
}
