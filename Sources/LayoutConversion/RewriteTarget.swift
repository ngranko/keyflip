import Foundation

public enum RewriteTarget {
    public static func includeTrailingSpace(_ target: Target, output: String, in reading: FieldReading) -> (Target, String) {
        let caret = reading.selectedRange.location
        let value = reading.value as NSString
        guard reading.selectedRange.length == 0, reading.selectedText.isEmpty,
              target.range.location >= 0, target.range.length >= 0,
              target.range.upperBound <= caret, caret <= value.length else { return (target, output) }
        let trailing = value.substring(with: NSRange(location: target.range.upperBound, length: caret - target.range.upperBound))
        guard trailing.allSatisfy(\.isWhitespace) else { return (target, output) }
        return (Target(text: target.text + trailing,
                       range: NSRange(location: target.range.location, length: caret - target.range.location)), output + trailing)
    }

    /// Slack's multi-line composer counts a selection without the line breaks
    /// its own AXValue holds, so the reported range sits a unit behind the
    /// text it names for every line above it. The text is the better witness:
    /// take the first place at or after the report where the value holds it.
    /// Nil when the value does not hold it at all, and so cannot vouch for it.
    public static func anchor(_ target: Target, in value: String) -> NSRange? {
        let value = value as NSString
        let start = target.range.location
        guard !target.text.isEmpty, start >= 0, start <= value.length else { return nil }
        let found = value.range(of: target.text, options: .literal,
                                range: NSRange(location: start, length: value.length - start))
        return found.location == NSNotFound ? nil : found
    }
}
