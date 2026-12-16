import AppKit

/// Two copies share one Accessibility grant, so both answer the trigger and
/// type the conversion twice: over a selection, the second copy appends it.
/// The newest launch wins, so a rebuilt app replaces the one already running.
enum SingleInstance {
    static func quitOtherInstances() {
        guard let id = Bundle.main.bundleIdentifier else { return }
        let me = ProcessInfo.processInfo.processIdentifier
        for other in NSRunningApplication.runningApplications(withBundleIdentifier: id)
        where other.processIdentifier != me {
            DebugLog.event("quitting other instance pid=\(other.processIdentifier) path=\(other.bundleURL?.path ?? "?")")
            other.terminate()
        }
    }
}
