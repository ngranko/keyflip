import AppKit
import LayoutConversion
import os

final class EventTap: @unchecked Sendable {
    @MainActor var onTrigger: ((UInt64) -> Void)?
    let session = TypingSession { reset in
        DebugLog.event("session cleared reason=\(reset.reason.rawValue) wasLive=\(reset.wasLive) " +
                       "mirroredUTF16=\(reset.mirroredUTF16) revision=\(reset.revision)")
    }

    private let recognizer: TriggerRecognizer
    private var port: TapPort!
    private let lock = NSLock()
    private let lastKeyDown = OSAllocatedUnfairLock(initialState: TimeInterval(0))
    private let missedEvent = OSAllocatedUnfairLock(initialState: false)
    private var recording: (recorder: Recorder, expiry: TimeInterval, report: (Recorder.Result) -> Void)?

    var isActive: Bool { port.isActive }
    var isRetired: Bool { port.isRetired }
    var secondsSinceKeyDown: TimeInterval { ProcessInfo.processInfo.systemUptime - lastKeyDown.withLock { $0 } }

    var modeDescription: String {
        switch port.mode {
        case .listenOnly: return "listen only"
        case .defaultTap: return "may delete"
        default: return "none"
        }
    }

    init(trigger: Trigger, interval: TimeInterval) {
        recognizer = TriggerRecognizer(trigger: trigger, interval: interval)
        let events: [CGEventType] = [.keyDown, .keyUp, .flagsChanged, .leftMouseDown, .rightMouseDown, .otherMouseDown]
        let mask = events.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        port = TapPort(mask: mask, observationGap: { [weak self] in self?.invalidate(.tapBusy) }) { [weak self] type, event in
            guard let self else { return Unmanaged.passUnretained(event) }
            return self.handle(type, event) ? nil : Unmanaged.passUnretained(event)
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.invalidate(.appActivated)
            if NSWorkspace.shared.frontmostApplication?.processIdentifier != ProcessInfo.processInfo.processIdentifier {
                self?.stopRecording(reporting: .cancel)
            }
            ElectronAccessibility.prepareFrontmost()
        }
    }

    // A missed release must not leave the next key swallowed or complete an old double tap.
    private func invalidate(_ reason: SessionResetReason) {
        missedEvent.withLock { $0 = true }
        session.end(reason: reason)
    }

    @discardableResult
    func start() -> Bool {
        lock.withLock {
            invalidate(.tapStarted)
            lastKeyDown.withLock { $0 = ProcessInfo.processInfo.systemUptime }
            return port.start(neededMode())
        }
    }

    func giveUp(_ reason: String) {
        invalidate(.tapRetired)
        port.giveUp(reason)
    }

    func stop() {
        lock.withLock {
            port.stop()
            invalidate(.tapStopped)
            endRecording(.cancel)
        }
    }

    func rearm() { port.rearm() }

    func setTrigger(_ trigger: Trigger) {
        lock.withLock {
            recognizer.trigger = trigger
            matchModeToWork()
        }
    }

    // Prefer a passive tap. Chords and recording must consume their key events.
    private func neededMode() -> CGEventTapOptions {
        if case .doubleTap = recognizer.trigger, recording == nil, CGPreflightListenEventAccess() { return .listenOnly }
        return .defaultTap
    }

    private func matchModeToWork() {
        let wanted = neededMode()
        guard let mode = port.mode, mode != wanted else { return }
        invalidate(.tapStopped)
        port.replace(with: wanted)
    }

    func startRecording(interval: TimeInterval, onResult: @escaping (Recorder.Result) -> Void) {
        lock.withLock {
            recognizer.reset()
            recording = (Recorder(interval: interval), ProcessInfo.processInfo.systemUptime + 60, onResult)
            matchModeToWork()
        }
    }

    func stopRecording(reporting result: Recorder.Result = .none) {
        lock.withLock {
            guard recording != nil else { return }
            endRecording(result)
            matchModeToWork()
        }
    }

    private func endRecording(_ result: Recorder.Result) {
        guard let recording else { return }
        self.recording = nil
        guard result != .none else { return }
        // Replacing a tap from its own callback would stop the run loop serving it.
        DispatchQueue.main.async { [weak self] in
            self?.lock.withLock { self?.matchModeToWork() }
            recording.report(result)
        }
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .keyDown { lastKeyDown.withLock { $0 = ProcessInfo.processInfo.systemUptime } }
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            invalidate(.tapDisabled)
            port.recoverFromDisable(type)
            return false
        }
        guard event.getIntegerValueField(.eventSourceUserData) != KeyboardOutput.marker,
              let input = TapEvent(type: type, event: event) else { return false }
        // Never block a system event behind tap teardown (ADR 0009).
        guard lock.try() else { invalidate(.tapBusy); return false }
        defer { lock.unlock() }
        missedEvent.withLock { missed in
            if missed { recognizer.reset() }
            missed = false
        }
        return shouldConsume(input, at: Double(event.timestamp) / 1e9)
    }

    private func shouldConsume(_ input: TapEvent, at time: TimeInterval) -> Bool {
        if let recording {
            guard ProcessInfo.processInfo.systemUptime < recording.expiry else { endRecording(.cancel); return false }
            let result = recording.recorder.handle(input, at: time)
            if result != .none { endRecording(result) }
            return input.kind != .mouseDown
        }
        switch recognizer.handle(input, at: time) {
        case .consumed: return true
        case .none:
            session.handle(input)
            return false
        case .fired:
            let revision = session.inputRevision
            DebugLog.event("trigger fired session=\(session.isLive)")
            DispatchQueue.main.async { [weak self] in self?.onTrigger?(revision) }
            return input.kind == .keyDown
        }
    }
}
