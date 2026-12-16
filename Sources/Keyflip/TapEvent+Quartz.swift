import CoreGraphics
import LayoutConversion

extension TapEvent {
    init?(type: CGEventType, event: CGEvent) {
        let kind: Kind
        switch type {
        case .keyDown: kind = .keyDown
        case .keyUp: kind = .keyUp
        case .flagsChanged: kind = .flagsChanged
        case .leftMouseDown, .rightMouseDown, .otherMouseDown: kind = .mouseDown
        default: return nil
        }
        self.init(
            kind: kind,
            keyCode: UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode)),
            flags: event.flags.rawValue,
            characters: kind == .keyDown ? event.typedCharacters : "",
            isRepeat: event.getIntegerValueField(.keyboardEventAutorepeat) != 0
        )
    }
}

private extension CGEvent {
    var typedCharacters: String {
        var length = 0
        keyboardGetUnicodeString(maxStringLength: 0, actualStringLength: &length, unicodeString: nil)
        guard length > 0, length <= 256 else { return "" }
        var buffer = [UniChar](repeating: 0, count: length)
        keyboardGetUnicodeString(maxStringLength: buffer.count, actualStringLength: &length, unicodeString: &buffer)
        guard length <= buffer.count else { return "" }
        return String(utf16CodeUnits: buffer, count: length)
    }
}
