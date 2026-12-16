import CoreGraphics
import Foundation

enum KeyboardOutput {
    static let marker: Int64 = 0x4B59_464C_5000
    static let limit = 4096

    static func copySelection() -> Bool {
        guard let source = CGEventSource(stateID: .privateState) else { return false }
        return postKey(0x08, from: source, flags: .maskCommand)
    }

    static func replace(deleting count: Int, with text: String) -> Bool {
        guard (0...limit).contains(count), text.utf16.count <= limit else { return false }
        // Inheriting Option would turn each backspace into delete-word.
        guard let source = CGEventSource(stateID: .privateState) else { return false }
        for _ in 0..<count {
            guard postKey(0x33, from: source) else { return false }
        }
        return chunkUnicode(text).allSatisfy { postKey(0, from: source, text: $0) }
    }

    private static func postKey(_ code: CGKeyCode, from source: CGEventSource,
                                flags: CGEventFlags = [], text: ArraySlice<UInt16> = []) -> Bool {
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: false) else { return false }
        // Some apps insert twice if the release carries the same text.
        if !text.isEmpty { down.keyboardSetUnicodeString(stringLength: text.count, unicodeString: Array(text)) }
        for event in [down, up] {
            event.flags = flags
            event.setIntegerValueField(.eventSourceUserData, value: marker)
            event.post(tap: .cgSessionEventTap)
        }
        return true
    }

    static func chunkUnicode(_ text: String) -> [ArraySlice<UInt16>] {
        let units = Array(text.utf16)
        var chunks: [ArraySlice<UInt16>] = []
        var start = 0
        while start < units.count {
            var end = min(start + 16, units.count)
            if end < units.count, (0xD800...0xDBFF).contains(units[end - 1]) { end -= 1 }
            chunks.append(units[start..<end])
            start = end
        }
        return chunks
    }
}
