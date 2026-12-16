import Foundation

/// Watches raw events while the user is binding a new trigger: a double-tap of
/// any of the three modifiers, or modifier(s) plus one key. Esc cancels.
public final class Recorder: @unchecked Sendable {
    private let doubleTaps: [(ModifierKey, TriggerRecognizer)]

    public init(interval: TimeInterval) {
        doubleTaps = ModifierKey.allCases.map {
            ($0, TriggerRecognizer(trigger: .doubleTap($0), interval: interval))
        }
    }

    public enum Result: Equatable, Sendable {
        case none
        case cancel
        case captured(Trigger)
    }

    public func handle(_ event: TapEvent, at time: TimeInterval) -> Result {
        if event.kind == .mouseDown { return .cancel }
        if event.isRepeat { return .none }
        if event.kind == .keyDown, event.keyCode == 0x35 {
            return .cancel
        }
        for (mod, recognizer) in doubleTaps where recognizer.handle(event, at: time) == .fired {
            return .captured(.doubleTap(mod))
        }
        guard event.kind == .keyDown, !Self.isModifierKey(event.keyCode) else { return .none }
        let mods = event.independentFlags & Trigger.relevantModifiers
        guard mods != 0 else { return .none }
        return .captured(.chord(Chord(modifiers: mods, keyCode: event.keyCode)))
    }

    private static func isModifierKey(_ keyCode: UInt16) -> Bool {
        // Command, Option, Control, plus Shift, Caps Lock, and Fn.
        ModifierKey.allCases.flatMap(\.keyCodes).contains(keyCode)
            || [0x38, 0x3C, 0x39, 0x3F].contains(keyCode)
    }
}
