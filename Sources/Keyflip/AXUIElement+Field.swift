import ApplicationServices
import Foundation

extension NSRange {
    var isBounded: Bool {
        (0...AXBudget.textLimit).contains(location) && (0...AXBudget.textLimit).contains(length)
    }

    var axValue: AXValue? {
        guard isBounded else { return nil }
        var range = CFRange(location: location, length: length)
        return AXValueCreate(.cfRange, &range)
    }
}

extension AXUIElement {
    func findElement(_ key: String) -> (AXError, AXUIElement?) {
        guard AXBudget.prepare(self) else { return (.cannotComplete, nil) }
        var raw: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(self, key as CFString, &raw)
        return (error, error == .success ? FieldAccess.castElement(raw) : nil)
    }

    func read(_ key: String) -> CFTypeRef? {
        guard AXBudget.prepare(self) else { return nil }
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self, key as CFString, &value) == .success else { return nil }
        return value
    }

    func set(_ key: String, _ value: CFTypeRef) -> Bool {
        AXBudget.prepare(self) && AXUIElementSetAttributeValue(self, key as CFString, value) == .success
    }

    func rejectInput() -> FieldRead? {
        if read(kAXSubroleAttribute) as? String == kAXSecureTextFieldSubrole { return .secure }
        if let marked = read("AXMarkedText") as? String, !marked.isEmpty { return .markedText }
        return nil
    }

    func readText() -> String? {
        let count = (read(kAXNumberOfCharactersAttribute) as? NSNumber)?.intValue ?? 0
        guard (0...AXBudget.textLimit).contains(count) else { return nil }
        let value = read(kAXValueAttribute) as? String ?? ""
        if value.isEmpty, count > 0 { return readText(in: NSRange(location: 0, length: count)) }
        return value.utf16.count <= AXBudget.textLimit ? value : nil
    }

    private func readText(in range: NSRange) -> String? {
        guard let ax = range.axValue, AXBudget.prepare(self) else { return nil }
        var raw: CFTypeRef?
        let key = kAXStringForRangeParameterizedAttribute as CFString
        guard AXUIElementCopyParameterizedAttributeValue(self, key, ax, &raw) == .success,
              let text = raw as? String, text.utf16.count <= AXBudget.textLimit else { return nil }
        return text
    }

    func readRange() -> NSRange? {
        guard let raw = read(kAXSelectedTextRangeAttribute), CFGetTypeID(raw) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        guard AXValueGetValue(raw as! AXValue, .cfRange, &range) else { return nil }
        return NSRange(location: range.location, length: range.length)
    }

    func setRange(_ range: NSRange) -> Bool {
        guard let value = range.axValue else { return false }
        return set(kAXSelectedTextRangeAttribute, value)
    }

    func readSelection(_ range: NSRange) -> String {
        if let text = read(kAXSelectedTextAttribute) as? String, !text.isEmpty { return text }
        return range.length > 0 ? readText(in: range) ?? "" : ""
    }

    func matchesSelection(_ range: NSRange, expecting text: String, userSelected: Bool = false) -> Bool {
        guard let current = readRange() else { return userSelected && read(kAXSelectedTextAttribute) as? String == text }
        guard current == range, range.length > 0 else { return false }
        let selected = readSelection(range)
        if !selected.isEmpty { return selected == text }
        guard let value = readText(), let slice = Range(range, in: value) else { return false }
        return value[slice] == text
    }

    func select(_ range: NSRange, expecting text: String) -> Bool {
        if readRange() != range, !setRange(range) { return false }
        return matchesSelection(range, expecting: text)
    }
}
