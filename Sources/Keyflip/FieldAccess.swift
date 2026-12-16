import AppKit
import Carbon
import LayoutConversion

enum FieldAccess {
    private enum Focus {
        case element(AXUIElement), failed(FieldRead)
    }

    static func read() -> FieldRead {
        if IsSecureEventInputEnabled() { return .secure }
        switch findFocus() {
        case .failed(let reason): return reason
        case .element(let element):
            if let reason = element.rejectInput() { return reason }
            let role = element.read(kAXRoleAttribute) as? String ?? "?"
            let handle = FieldHandle.ax(element)
            // A window or static node may contain unrelated text. Only the typing session can describe it.
            var field = FieldReading(app: handle.application?.localizedName ?? "?", role: role, value: "",
                                     selectedRange: NSRange(location: 0, length: 0), selectedText: "")
            if supportsTextInput(role: role) {
                guard let value = element.readText() else { return .unsupported }
                field.value = value
                let range = element.readRange()
                field.selectedRange = range ?? NSRange(location: value.utf16.count, length: 0)
                guard field.selectedRange.isBounded else { return .unsupported }
                field.selectedText = element.readSelection(field.selectedRange)
                guard field.selectedText.utf16.count <= AXBudget.textLimit,
                      range != nil || value.isEmpty || !field.selectedText.isEmpty else { return .unsupported }
            }
            return .field(FieldSnapshot(handle: handle, reading: field))
        }
    }

    static func supportsTextInput(role: String) -> Bool {
        [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole].contains(role)
    }

    static func isFocused(_ snapshot: FieldSnapshot) -> Bool {
        guard !IsSecureEventInputEnabled(), case .element(let element) = findFocus(),
              snapshot.handle.matches(.ax(element)) else { return false }
        return element.rejectInput() == nil && !AXBudget.expired
    }

    static func castElement(_ value: CFTypeRef?) -> AXUIElement? {
        guard let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private static func findFocus() -> Focus {
        let system = AXUIElementCreateSystemWide()
        let (error, element) = system.findElement(kAXFocusedUIElementAttribute)
        if let element { return .element(element) }
        if error == .apiDisabled { return .failed(.unavailable) }
        guard !AXBudget.expired else { return .failed(.unsupported) }
        // Some apps only answer through their own application element.
        switch FocusedApplication.resolve(readSystem: { system.findElement(kAXFocusedApplicationAttribute) }) {
        case .unavailable: return .failed(.unavailable)
        case .missing: return .failed(.noFocus)
        case .found(let app):
            ElectronAccessibility.enableIfNeeded(in: app)
            let (error, element) = app.findElement(kAXFocusedUIElementAttribute)
            if let element { return .element(element) }
            DebugLog.event("ax focusedUIElement \(axName(error))")
            return .failed(error == .apiDisabled ? .unavailable : .noFocus)
        }
    }

    enum WriteAttempt: Equatable { case wrote, refused, declined }
    enum WriteCheck: Equatable { case applied, completed, unchanged, erased, unreadable, mangled(String) }
    enum CaretRestore: Equatable { case collapsed, selectionHeld, wrongPosition, textChanged, unreadable }

    static func replace(_ snapshot: FieldSnapshot, range: NSRange, with text: String,
                        isCurrent: () -> Bool = { true }) -> WriteAttempt {
        let before = snapshot.reading.value
        guard let element = snapshot.handle.element, range.length > 0, let slice = Range(range, in: before),
              element.readText() == before, isCurrent() else { return .declined }
        let original = String(before[slice])
        if !snapshot.reading.selectedText.isEmpty, snapshot.reading.selectedText != original { return .declined }
        // Forms may collapse a requested selection. A write there would insert a second word.
        if element.select(range, expecting: original), isCurrent(), element.set(kAXSelectedTextAttribute, text as CFString) {
            return .wrote
        }
        // Rebuilding a multi-line editor's AXValue can destroy formatting outside the target.
        guard range.spansEverything(in: before), element.readText() == before, isCurrent() else { return .declined }
        let updated = before.replacingCharacters(in: slice, with: text)
        return element.set(kAXValueAttribute, updated as CFString) ? .wrote : .refused
    }

    static func verify(_ snapshot: FieldSnapshot, range: NSRange, wrote text: String, over original: String) -> WriteCheck {
        guard let element = snapshot.handle.element, let value = element.readText() else { return .unreadable }
        let selection = element.readRange() ?? NSRange(location: NSNotFound, length: 0)
        return WriteVerification.classify(value: value, selection: selection, before: snapshot.reading.value,
                                          range: range, wrote: text, over: original)
    }

    static func select(_ snapshot: FieldSnapshot, range: NSRange, expecting text: String) -> Bool {
        guard let element = snapshot.handle.element else { return false }
        if snapshot.reading.selectedText == text {
            return element.matchesSelection(range, expecting: text, userSelected: true)
        }
        // Cursor can swallow the first selection after a refused write.
        return element.select(range, expecting: text) || element.select(range, expecting: text)
    }

    static func restoreCaret(_ snapshot: FieldSnapshot, expecting text: String) -> CaretRestore {
        guard let element = snapshot.handle.element else { return .unreadable }
        let caret = NSRange(location: snapshot.reading.selectedRange.upperBound, length: 0)
        guard let before = element.readText(),
              confirmCaret(caret, at: caret.location, in: before, expecting: text) == .collapsed else { return .textChanged }
        if element.readRange() == caret { return .collapsed }
        guard element.setRange(caret), let value = element.readText(), let now = element.readRange() else { return .unreadable }
        return confirmCaret(now, at: caret.location, in: value, expecting: text)
    }

    static func confirmCaret(_ range: NSRange, at location: Int, in value: String, expecting text: String) -> CaretRestore {
        guard range.length == 0 else { return .selectionHeld }
        guard range.location == location else { return .wrongPosition }
        let length = text.utf16.count
        guard length > 0, location >= length, location <= value.utf16.count,
              let slice = Range(NSRange(location: location - length, length: length), in: value),
              value[slice] == text else { return .textChanged }
        return .collapsed
    }
}
