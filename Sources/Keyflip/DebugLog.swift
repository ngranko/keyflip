import AppKit

enum DebugLog {
    static let fileURL = URL.libraryDirectory.appending(path: "Logs/Keyflip.log")
    private static let store = Store()

    static func event(_ message: String) {
        store.append("\(Date().ISO8601Format(.iso8601(timeZone: .current, includingFractionalSeconds: true)))  \(message)")
    }

    static func snapshot() -> String { store.snapshot() }

    static func describeText(_ text: String) -> String { "<redacted; \(text.utf16.count) UTF-16 units>" }

    private final class Store: @unchecked Sendable {
        private let lock = NSLock()
        private var lines: [String] = []
        private let io = DispatchQueue(label: "local.Keyflip.debuglog", qos: .utility)

        // Only the running app may truncate the shared log. Tests keep diagnostics in memory.
        private lazy var file: RotatingLogFile? = {
            guard ProcessInfo.processInfo.processName == "Keyflip" else { return nil }
            try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            return try? RotatingLogFile(url: fileURL)
        }()

        func append(_ line: String) {
            lock.withLock {
                lines.append(line)
                if lines.count > 500 { lines.removeFirst() }
            }
            io.async { [self] in try? file?.append(line) }
        }

        func snapshot() -> String { lock.withLock { lines.joined(separator: "\n") } }
    }
}

@MainActor
final class DebugLogWindow: NSObject, NSWindowDelegate {
    private static let shared = DebugLogWindow()
    private let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 640, height: 360),
                                styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
    private let scroll = NSTextView.scrollableTextView()
    private var timer: Timer?

    static func show() {
        NSApp.activate(ignoringOtherApps: true)
        shared.panel.makeKeyAndOrderFront(nil)
        shared.refresh()
        // Coalesce bursts while visible. A closed window should add no work to the event tap.
        shared.timer?.invalidate()
        shared.timer = Timer.scheduledTimer(timeInterval: 0.25, target: shared,
                                           selector: #selector(refresh), userInfo: nil, repeats: true)
    }

    private override init() {
        super.init()
        panel.title = "Keyflip debug log"
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        let text = scroll.documentView as? NSTextView
        text?.isEditable = false
        text?.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        text?.textContainerInset = NSSize(width: 8, height: 8)
        let button = NSButton(title: "Reveal log file", target: self, action: #selector(reveal))
        button.setFrameOrigin(NSPoint(x: 12, y: 10))
        scroll.frame = NSRect(x: 0, y: 48, width: 640, height: 312)
        scroll.autoresizingMask = [.width, .height]
        panel.contentView?.addSubview(scroll)
        panel.contentView?.addSubview(button)
        panel.center()
    }

    func windowWillClose(_ notification: Notification) { timer?.invalidate() }

    @objc private func refresh() {
        let log = DebugLog.snapshot()
        guard let text = scroll.documentView as? NSTextView, text.string != log else { return }
        text.string = log
        text.scrollToEndOfDocument(nil)
    }

    @objc private func reveal() { NSWorkspace.shared.activateFileViewerSelecting([DebugLog.fileURL]) }
}

func axName(_ err: AXError) -> String {
    switch err {
    case .success: return "success"
    case .apiDisabled: return "apiDisabled"
    case .cannotComplete: return "cannotComplete"
    case .noValue: return "noValue"
    case .attributeUnsupported: return "attributeUnsupported"
    case .notImplemented: return "notImplemented"
    case .invalidUIElement: return "invalidUIElement"
    case .failure: return "failure"
    default: return "ax(\(err.rawValue))"
    }
}
