import Foundation

enum WriteVerification {
    static func classify(value: String, selection: NSRange, before: String, range: NSRange,
                         wrote text: String, over original: String) -> FieldAccess.WriteCheck {
        guard let slice = Range(range, in: before), before[slice] == original else { return .unreadable }
        let expected = before.replacingCharacters(in: slice, with: text)
        if value == expected { return .applied }
        if value == before { return .unchanged }
        if selection == NSRange(location: range.location, length: 0),
           value == before.replacingCharacters(in: slice, with: "") { return .erased }
        guard !value.isEmpty else { return .unreadable }
        // Address bars may select an inline completion after the entire replacement.
        if slice.upperBound == before.endIndex, value.hasPrefix(expected),
           selection.location == expected.utf16.count, selection.length == value.utf16.count - selection.location {
            return .completed
        }
        return .mangled(value)
    }
}
