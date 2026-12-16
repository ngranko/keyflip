import Foundation

public enum ModifierKey: String, Codable, Sendable, CaseIterable {
    case option
    case control
    case command

    public var keyCodes: [UInt16] {
        switch self {
        case .option: return [0x3A, 0x3D]
        case .control: return [0x3B, 0x3E]
        case .command: return [0x37, 0x36]
        }
    }

    public var flagBit: UInt64 {
        switch self {
        case .option: return 1 << 19
        case .control: return 1 << 18
        case .command: return 1 << 20
        }
    }

    public var glyph: String {
        switch self {
        case .option: return "⌥"
        case .control: return "⌃"
        case .command: return "⌘"
        }
    }
}

public struct Chord: Equatable, Codable, Sendable {
    public var modifiers: UInt64
    public var keyCode: UInt16

    public init(modifiers: UInt64, keyCode: UInt16) {
        self.modifiers = modifiers
        self.keyCode = keyCode
    }
}

public enum Trigger: Equatable, Codable, Sendable {
    case doubleTap(ModifierKey)
    case chord(Chord)

    public static let `default` = Trigger.doubleTap(.option)

    public var glyph: String {
        switch self {
        case .doubleTap(let mod):
            return "\(mod.glyph)\(mod.glyph)"
        case .chord(let chord):
            return Self.modifierGlyphs(chord.modifiers) + Self.keyLabel(chord.keyCode)
        }
    }

    /// Shift has no `ModifierKey` case — a trigger cannot be a double-tap of
    /// it, because Shift alone is how the next character is capitalised — but
    /// a chord may still name it.
    private static let shiftFlag: UInt64 = 1 << 17

    /// Every bit a trigger may name, in the order macOS writes them.
    private static let namedModifiers: [(bit: UInt64, glyph: String)] = [
        (ModifierKey.control.flagBit, ModifierKey.control.glyph),
        (ModifierKey.option.flagBit, ModifierKey.option.glyph),
        (shiftFlag, "⇧"),
        (ModifierKey.command.flagBit, ModifierKey.command.glyph),
    ]

    /// Caps Lock, Fn, and the numeric-pad bit must not reject a match.
    public static let relevantModifiers: UInt64 = namedModifiers.reduce(0) { $0 | $1.bit }

    public static func modifierGlyphs(_ flags: UInt64) -> String {
        namedModifiers.filter { flags & $0.bit != 0 }.map(\.glyph).joined()
    }

    public static func keyLabel(_ keyCode: UInt16) -> String {
        KeyCodeNames.name(keyCode) ?? "•"
    }
}

public struct TapEvent: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case keyDown
        case keyUp
        case flagsChanged
        case mouseDown
    }

    public var kind: Kind
    public var keyCode: UInt16
    public var flags: UInt64
    /// What the system resolved this keystroke to, when it resolved to text.
    public var characters: String
    public var isRepeat: Bool

    public init(kind: Kind, keyCode: UInt16, flags: UInt64, characters: String = "", isRepeat: Bool = false) {
        self.kind = kind
        self.keyCode = keyCode
        self.flags = flags
        self.characters = characters
        self.isRepeat = isRepeat
    }

    public var independentFlags: UInt64 {
        flags & 0xFFFF0000
    }
}

public enum TriggerMatch: Equatable, Sendable {
    case none
    case fired
    case consumed
}

public final class TriggerRecognizer: @unchecked Sendable {
    public var trigger: Trigger { didSet { reset() } }
    public var interval: TimeInterval
    private var holdingChord = false
    private var flags: UInt64 = 0
    private var pressed: TimeInterval?
    private var released: TimeInterval?

    public init(trigger: Trigger = .default, interval: TimeInterval) {
        self.trigger = trigger
        self.interval = interval
    }

    public func reset() {
        holdingChord = false
        flags = 0
        pressed = nil
        released = nil
    }

    public func handle(_ event: TapEvent, at time: TimeInterval) -> TriggerMatch {
        switch trigger {
        case .doubleTap(let key): return handleTap(key.flagBit, event, at: time)
        case .chord(let chord): return handleChord(chord, event)
        }
    }

    private func handleChord(_ chord: Chord, _ event: TapEvent) -> TriggerMatch {
        guard event.keyCode == chord.keyCode else { return .none }
        if holdingChord {
            if event.kind == .keyUp { holdingChord = false; return .consumed }
            return event.kind == .keyDown ? .consumed : .none
        }
        guard event.kind == .keyDown, !event.isRepeat,
              (event.flags ^ chord.modifiers) & Trigger.relevantModifiers == 0 else { return .none }
        holdingChord = true
        return .fired
    }

    private func handleTap(_ bit: UInt64, _ event: TapEvent, at time: TimeInterval) -> TriggerMatch {
        guard event.kind != .keyUp else { return .none }
        let next = event.flags & Trigger.relevantModifiers
        defer { flags = next }
        guard event.kind == .flagsChanged, (flags | next) & ~bit == 0 else {
            pressed = nil
            released = nil
            return .none
        }
        // Quartz can duplicate flags changes or omit the physical key code.
        guard next != flags else { return .none }
        if next == bit {
            pressed = time
            return .none
        }
        defer { pressed = nil }
        guard let pressed, time >= pressed, time - pressed <= interval else {
            released = nil
            return .none
        }
        let fires = released.map { pressed >= $0 && pressed - $0 <= interval } ?? false
        released = fires ? nil : time
        return fires ? .fired : .none
    }
}

enum KeyCodeNames {
    private static let map: [UInt16: String] = [
        0x00: "A", 0x01: "S", 0x02: "D", 0x03: "F", 0x04: "H", 0x05: "G",
        0x06: "Z", 0x07: "X", 0x08: "C", 0x09: "V", 0x0B: "B", 0x0C: "Q",
        0x0D: "W", 0x0E: "E", 0x0F: "R", 0x10: "Y", 0x11: "T", 0x12: "1",
        0x13: "2", 0x14: "3", 0x15: "4", 0x16: "6", 0x17: "5", 0x18: "=",
        0x19: "9", 0x1A: "7", 0x1B: "-", 0x1C: "8", 0x1D: "0", 0x1E: "]",
        0x1F: "O", 0x20: "U", 0x21: "[", 0x22: "I", 0x23: "P", 0x25: "L",
        0x26: "J", 0x27: "'", 0x28: "K", 0x29: ";", 0x2A: "\\", 0x2B: ",",
        0x2C: "/", 0x2D: "N", 0x2E: "M", 0x2F: ".", 0x32: "`", 0x31: "Space",
        0x24: "↩", 0x30: "⇥", 0x33: "⌫", 0x35: "Esc",
    ]

    static func name(_ keyCode: UInt16) -> String? {
        map[keyCode]
    }
}
