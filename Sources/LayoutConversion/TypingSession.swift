import Foundation

public final class TypingSession: @unchecked Sendable {
    private let lock = NSLock()
    private var mirror = ""
    private var revision: UInt64 = 0
    private var lastReset: SessionResetReason?
    private let onReset: @Sendable (SessionReset) -> Void

    public var inputRevision: UInt64 { lock.withLock { revision } }
    public var isLive: Bool { !typed.isEmpty }
    public var typed: String { lock.withLock { mirror } }
    public var lastRun: (text: String, trailing: String)? { Self.lastRun(in: typed) }

    public init(onReset: @escaping @Sendable (SessionReset) -> Void = { _ in }) {
        self.onReset = onReset
    }

    static func lastRun(in mirror: String) -> (text: String, trailing: String)? {
        let text = mirror as NSString
        guard let range = LastWord.range(in: mirror, caretUTF16: text.length) else { return nil }
        return (text.substring(with: range), text.substring(from: range.upperBound))
    }

    public func end(reason: SessionResetReason = .explicit) {
        update {
            revision &+= 1
            return reason
        }
    }

    public func discardMirror(ifCurrent expected: UInt64? = nil) {
        update { expected == nil || expected == revision ? .mirrorDiscarded : nil }
    }

    // The tap can receive new input while the main thread posts a replacement.
    public func replaceTail(_ count: Int, with text: String, ifCurrent expected: UInt64? = nil) {
        update {
            guard expected == nil || expected == revision else { return nil }
            guard (0...mirror.count).contains(count) else { return .mirrorMismatch }
            mirror.removeLast(count)
            append(text)
            return nil
        }
    }

    public func handle(_ event: TapEvent) {
        guard event.kind == .mouseDown || event.kind == .keyDown else { return }
        update {
            revision &+= 1
            if event.kind == .mouseDown { return .mouseDown }
            return handleKeyDown(event)
        }
    }

    private func update(_ change: () -> SessionResetReason?) {
        let report: SessionReset? = lock.withLock {
            guard let reason = change(), !mirror.isEmpty || lastReset != reason else { return nil }
            let reset = SessionReset(reason: reason, wasLive: !mirror.isEmpty,
                                     mirroredUTF16: mirror.utf16.count, revision: revision)
            mirror = ""
            lastReset = reason
            return reset
        }
        // Logging can read this session and must run outside its lock.
        if let report { onReset(report) }
    }

    private func append(_ text: String) {
        mirror += text
        if mirror.count > 256 { mirror = String(mirror.suffix(256)) }
        lastReset = nil
    }

    private func handleKeyDown(_ event: TapEvent) -> SessionResetReason? {
        let flags = event.flags & Trigger.relevantModifiers
        if event.keyCode == 0x33 {
            guard flags == 0 else { return .modifiedDeletion }
            if !mirror.isEmpty { mirror.removeLast() }
            return mirror.isEmpty ? .backspaceExhausted : nil
        }
        if flags & (ModifierKey.command.flagBit | ModifierKey.control.flagBit) != 0 { return .shortcut }
        switch event.keyCode {
        case 0x75: return .forwardDelete
        case 0x7B...0x7E, 0x73, 0x77, 0x74, 0x79: return .caretMovement
        case 0x24, 0x4C, 0x30, 0x35: return .commitOrCancel
        default: break
        }
        guard !event.characters.isEmpty else { return .emptyKeyText }
        guard event.characters.unicodeScalars.allSatisfy({
            !CharacterSet.controlCharacters.contains($0) && !(0xF700...0xF8FF).contains($0.value)
        }) else { return .nonTextKey }
        append(event.characters)
        return nil
    }
}
