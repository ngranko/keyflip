import Foundation

enum KeyLanding {
    case landed, unverifiable, vanished, disagrees

    static func judge(field value: String, wasShowing previous: String, expected text: String,
                      mirror: String, replacing range: NSRange? = nil) -> KeyLanding {
        if let range, !previous.isEmpty {
            guard let slice = Range(range, in: previous) else { return .disagrees }
            if value == previous.replacingCharacters(in: slice, with: text) { return .landed }
            // A repair is safe only when the exact deletion survived, including both neighbours.
            if mirror.hasSuffix(text), value == previous.replacingCharacters(in: slice, with: "") { return .vanished }
            return .disagrees
        }
        if !text.isEmpty, value.contains(text) { return .landed }
        if previous.isEmpty || (!value.isEmpty && text.contains(value)) { return .unverifiable }
        return value.allSatisfy(\.isWhitespace) && mirror.hasSuffix(text) ? .vanished : .disagrees
    }
}
