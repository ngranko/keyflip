import AppKit

@MainActor
enum Permissions {
    private static var promptedForThisLapse = false
    static var mayPromptAutomatically = true
    static var accessibilityTrusted: Bool { AXIsProcessTrusted() }
    static var bundlePath: String { Bundle.main.bundlePath }

    // Rebuilding a signed app can revoke access while an existing tap still receives triggers.
    static func promptIfAccessibilityLapsed(available: Bool) {
        if available { promptedForThisLapse = false; return }
        guard mayPromptAutomatically, !promptedForThisLapse else { return }
        promptedForThisLapse = true
        prompt()
    }

    static func requestFromUser() {
        prompt()
        let path = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        if let url = URL(string: path) { NSWorkspace.shared.open(url) }
    }

    private static func prompt() {
        DebugLog.event("ax: prompt trusted=\(accessibilityTrusted) path=\(bundlePath)")
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }
}
