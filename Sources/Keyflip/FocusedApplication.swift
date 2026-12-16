import AppKit
import ApplicationServices

enum FocusedApplication {
    enum Result {
        case found(AXUIElement)
        case unavailable
        case missing
    }

    static func resolve(
        readSystem: () -> (AXError, AXUIElement?),
        findFocusedPID: () -> pid_t? = { KeyboardFocus.shared.applicationPID() }
    ) -> Result {
        let (error, element) = readSystem()
        if error == .apiDisabled { return .unavailable }
        if error == .success, let element { return .found(element) }
        // The system AX object can lose the application as well as its field.
        // The keyboard's routing names the process independently of that lookup.
        guard let pid = findFocusedPID(), pid > 0 else { return .missing }
        let name = NSRunningApplication(processIdentifier: pid)?.localizedName ?? "?"
        DebugLog.event("ax focusedApplication \(axName(error)) → keyboard pid=\(pid) (\(name))")
        return .found(AXUIElementCreateApplication(pid))
    }
}
