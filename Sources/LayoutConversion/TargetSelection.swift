import Foundation

public struct Target: Equatable, Sendable {
    public var text: String
    public var range: NSRange

    public init(text: String, range: NSRange) {
        self.text = text
        self.range = range
    }
}

public enum TargetVerdict: Equatable, Sendable {
    case field(Target)
    case mirror(text: String, trailing: String)
    case none
    case unusable
}

public enum TargetNote: Equatable, Sendable {
    case caretDisagreed(field: String, mirror: String, keptMirror: Bool)
    case fieldHidesStartOfRun(mirror: String)
    case noTarget(sessionLive: Bool)
}

public enum TargetSelection {
    public static func choose(in reading: FieldReading, session: TypingSession,
                              note: (TargetNote) -> Void) -> TargetVerdict {
        let selection = reading.selectedRange
        guard selection.location >= 0, selection.length >= 0,
              selection.location <= Int.max - selection.length else { return .unusable }
        if !reading.selectedText.isEmpty {
            return .field(Target(text: reading.selectedText, range: selection))
        }
        if selection.length > 0 {
            let range = selection.clamped(in: reading.value)
            guard range.length > 0, let slice = Range(range, in: reading.value) else { return .unusable }
            return .field(Target(text: String(reading.value[slice]), range: range))
        }
        return chooseWord(in: reading.value, caret: selection.location, mirror: session.typed, note: note)
    }

    private static func chooseWord(in value: String, caret: Int, mirror: String,
                                   note: (TargetNote) -> Void) -> TargetVerdict {
        guard let run = TypingSession.lastRun(in: mirror) else {
            note(.noTarget(sessionLive: !mirror.isEmpty))
            return .none
        }
        let keys = TargetVerdict.mirror(text: run.text, trailing: run.trailing)
        if value.isEmpty { return keys }
        if let clash = LastWord.caretDisagreement(with: mirror, in: value, caretUTF16: caret) {
            let matches = value.hasSuffix(mirror)
            note(.caretDisagreed(field: clash.field, mirror: clash.mirror, keptMirror: matches))
            return matches ? keys : .unusable
        }
        guard caret > 0 else { return .unusable }
        // Monaco's hidden textarea can resync mid-word and show only its suffix.
        if LastWord.hidesStartOfRun(from: mirror, in: value, caretUTF16: caret) {
            note(.fieldHidesStartOfRun(mirror: mirror))
            return keys
        }
        guard let word = LastWord.range(in: value, caretUTF16: caret, sessionUTF16: mirror.utf16.count)
        else { return .unusable }
        return .field(Target(text: (value as NSString).substring(with: word), range: word))
    }
}
