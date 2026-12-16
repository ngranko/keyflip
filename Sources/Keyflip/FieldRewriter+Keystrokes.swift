import Foundation
import LayoutConversion

extension FieldRewriter {
    func typeOverMirror(_ run: (text: String, trailing: String), as output: String, in snapshot: FieldSnapshot,
                        then completion: @escaping (RewriteOutcome) -> Void) {
        guard begin(in: snapshot, then: completion) else { return }
        let original = run.text + run.trailing
        let field = snapshot.reading
        guard field.selectedRange.length == 0, field.selectedText.isEmpty,
              session.lastRun.map({ $0.text + $0.trailing == original }) == true else { return finish(.failed) }
        let length = original.utf16.count
        let range = NSRange(location: field.value.utf16.count - length, length: length)
        let edit = Edit(snapshot: snapshot, target: Target(text: original, range: range), output: output + run.trailing)
        // Some editors count offsets without line breaks. Accept either caret after the rewrite.
        let reported = field.selectedRange.location - length
        post(edit, deleting: original.count, anchor: field.value.hasSuffix(original) ? range : nil,
             reported: reported, unverified: field.value.isEmpty)
    }

    func typeOverCopiedSelection(_ text: String, in snapshot: FieldSnapshot,
                                 then completion: @escaping (RewriteOutcome) -> Void) {
        guard begin(in: snapshot, then: completion) else { return }
        let target = Target(text: "", range: snapshot.reading.selectedRange)
        post(Edit(snapshot: snapshot, target: target, output: text), deleting: 0, anchor: nil, unverified: true)
    }

    func retype(_ edit: Edit, allowFastPath: Bool = false) {
        let range = edit.target.range
        let field = edit.reading
        // Only a known refusal can reach this point without queuing a selection first.
        if allowFastPath, field.selectedText.isEmpty, field.selectedRange == NSRange(location: range.upperBound, length: 0),
           matchesMirror(edit), let slice = Range(range, in: field.value), field.value[slice] == edit.target.text {
            return eraseAtCaret(edit)
        }
        guard canContinue() else { return finish(.failed) }
        if writer.select(edit.snapshot, range: range, expecting: edit.target.text) { return typeSelection(edit) }
        awaitSelection(edit)
    }

    private func awaitSelection(_ edit: Edit, remaining: Int = 11) {
        // Zen can deliver a queued selection during the backspaces even after 200 ms.
        after(0.05) { [self] in
            guard case .field(let fresh) = reader.read(), transaction?.owns(fresh) == true else { return finish(.failed) }
            let field = fresh.reading
            if !field.selectedText.isEmpty || field.selectedRange.length > 0 {
                guard field.selectedRange == edit.target.range, field.selectedText == edit.target.text
                else { return finish(.failed) }
                return typeSelection(edit)
            }
            if remaining > 1 { return awaitSelection(edit, remaining: remaining - 1) }
            eraseAtCaret(edit)
        }
    }

    private func matchesMirror(_ edit: Edit) -> Bool {
        guard let run = session.lastRun else { return false }
        return edit.target.text == run.text + run.trailing
    }

    private func eraseAtCaret(_ edit: Edit, remaining: Int = confirmAttempts) {
        guard matchesMirror(edit), canContinue() else { return finish(.failed) }
        let result = writer.restoreCaret(edit.snapshot, expecting: edit.target.text)
        if result == .collapsed {
            return post(edit, deleting: edit.target.text.count, anchor: edit.target.range)
        }
        guard remaining > 0, result != .textChanged else { return finish(.failed) }
        after(0.03) { self.eraseAtCaret(edit, remaining: remaining - 1) }
    }

    func typeSelection(_ edit: Edit) {
        post(edit, deleting: 0, anchor: RewriteTarget.anchor(edit.target, in: edit.reading.value),
             reported: edit.target.range.location)
    }

    private func post(_ edit: Edit, deleting count: Int, anchor: NSRange?, reported: Int? = nil, unverified: Bool = false) {
        guard canContinue(), writer.typeKeys(deleting: count, with: edit.output) else { return finish(.failed) }
        syncMirror(edit)
        DebugLog.event("keys posted erase=\(count) app=\(edit.reading.app)")
        let keys = PostedKeys(edit: edit, range: anchor, reported: reported, allowUnverified: unverified)
        after(0.2) { self.audit(keys) }
    }
}
