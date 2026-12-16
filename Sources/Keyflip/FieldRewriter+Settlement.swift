import Foundation
import LayoutConversion

extension FieldRewriter {
    struct PostedKeys {
        let edit: Edit
        let range: NSRange?
        let reported: Int?
        let allowUnverified: Bool

        func matchesReportedCaret(_ field: FieldReading) -> Bool {
            guard let reported, reported >= 0 else { return false }
            return field.selectedText.isEmpty &&
                field.selectedRange == NSRange(location: reported + edit.output.utf16.count, length: 0)
        }
    }

    func audit(_ keys: PostedKeys, remaining: Int = 5, sawLoss: Bool = false, canRepair: Bool = true) {
        guard case .field(let fresh) = reader.read(), transaction?.owns(fresh) == true else { return finish(.unknown) }
        let field = fresh.reading
        let edit = keys.edit
        let result = judge(keys, in: field)
        switch result {
        case .landed:
            guard let range = keys.range, !keys.matchesReportedCaret(field),
                  field.selectedRange != NSRange(location: range.location + edit.output.utf16.count, length: 0)
            else { return finish(.applied) }
            settleCaret(edit, after: range)
        case .unverifiable: finish(keys.allowUnverified && field.value.isEmpty ? .posted : .unknown)
        // An editor can publish the deletion before the insertion. Confirm the loss before repairing.
        case .disagrees,
             .vanished where !sawLoss:
            guard remaining > 0 else { return finish(.unknown) }
            after(0.1) { self.audit(keys, remaining: remaining - 1, sawLoss: result == .vanished, canRepair: canRepair) }
        case .vanished:
            guard canRepair else { return finish(.unknown) }
            guard canContinue(), writer.typeKeys(deleting: 0, with: edit.output) else { return finish(.unknown) }
            after(0.2) { self.audit(keys, remaining: remaining, canRepair: false) }
        }
    }

    private func judge(_ keys: PostedKeys, in field: FieldReading) -> KeyLanding {
        let edit = keys.edit
        let before = edit.reading.value
        if keys.range == nil, !before.isEmpty {
            // Sheets exposes a shorter value than its selection. Only a collapsed caret can confirm it.
            return keys.matchesReportedCaret(field) ? .landed : .disagrees
        }
        let result = KeyLanding.judge(field: field.value, wasShowing: before, expected: edit.output,
                                      mirror: session.typed, replacing: keys.range)
        if result == .vanished, let range = keys.range {
            guard field.selectedText.isEmpty, field.selectedRange == NSRange(location: range.location, length: 0)
            else { return .disagrees }
        }
        return result
    }

    func settleCaret(_ edit: Edit, after range: NSRange, remaining: Int = confirmAttempts) {
        guard canContinue() else { return finish(.failed) }
        var destination = edit.snapshot
        destination.reading.selectedRange = NSRange(location: range.location + edit.output.utf16.count, length: 0)
        let result = writer.restoreCaret(destination, expecting: edit.output)
        if result == .collapsed { return finish(.applied) }
        guard result != .textChanged, remaining > 0 else { return finish(.unknown) }
        after(0.03) { self.settleCaret(edit, after: range, remaining: remaining - 1) }
    }
}
