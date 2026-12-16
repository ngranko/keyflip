import Foundation

enum LastWord {
    static func range(in text: String, caretUTF16: Int, sessionUTF16: Int? = nil) -> NSRange? {
        let caret = min(max(0, caretUTF16), text.utf16.count)
        guard caret > 0 else { return nil }
        let start = max(0, caret - max(0, sessionUTF16 ?? caret))
        // Reject offsets that split a composed character at either end of the session.
        guard let interval = Range(NSRange(location: start, length: caret - start), in: text) else { return nil }
        let prefix = text[interval]
        guard let last = prefix.lastIndex(where: { !$0.isWhitespace }) else { return nil }
        let lower = prefix[..<last].lastIndex(where: \.isWhitespace).map(text.index(after:)) ?? prefix.startIndex
        return NSRange(lower...last, in: text)
    }

    static func substring(in text: String, caretUTF16: Int, sessionUTF16: Int? = nil) -> String? {
        range(in: text, caretUTF16: caretUTF16, sessionUTF16: sessionUTF16).map { (text as NSString).substring(with: $0) }
    }

    static func caretDisagreement(with mirror: String, in text: String, caretUTF16 caret: Int)
        -> (field: String, mirror: String)? {
        guard !mirror.isEmpty, !text.isEmpty, caret > 0 else { return nil }
        guard caret <= text.utf16.count else { return ("", mirror) }
        let overlap = min(mirror.utf16.count, caret)
        let field = (text as NSString).substring(with: NSRange(location: caret - overlap, length: overlap))
        let tail = (mirror as NSString).substring(from: mirror.utf16.count - overlap)
        guard field != tail else { return nil }
        // AppKit substitutes quotes without changing offsets. Other substitutions can change deletion counts.
        let straight = field.map { PairConversion.typographic[String($0)] ?? String($0) }.joined()
        return straight == tail ? nil : (field, tail)
    }

    static func hidesStartOfRun(from mirror: String, in text: String, caretUTF16: Int) -> Bool {
        guard let visible = range(in: text, caretUTF16: caretUTF16), visible.location == 0,
              let whole = substring(in: mirror, caretUTF16: mirror.utf16.count) else { return false }
        let shown = (text as NSString).substring(with: visible)
        return whole.count > shown.count && whole.hasSuffix(shown)
    }
}
