import Foundation
import LayoutConversion

@MainActor
final class FieldRewriter {
    struct Edit {
        let snapshot: FieldSnapshot
        let target: Target
        let output: String
        var reading: FieldReading { snapshot.reading }
    }

    static let confirmAttempts = 5
    let session: TypingSession
    let reader: FieldReader
    let writer: FieldWriter
    private let wait: Wait
    private let refusals: WriteRefusals
    private(set) var transaction: RewriteTransaction?
    var isSettling: Bool { transaction != nil }

    init(session: TypingSession, reader: FieldReader, writer: FieldWriter,
         wait: Wait, refusals: WriteRefusals = WriteRefusals()) {
        self.session = session
        self.reader = reader
        self.writer = writer
        self.wait = wait
        self.refusals = refusals
    }

    func rewrite(_ target: Target, to output: String, in snapshot: FieldSnapshot,
                 then completion: @escaping (RewriteOutcome) -> Void) {
        guard begin(in: snapshot, then: completion) else { return }
        let (target, output) = RewriteTarget.includeTrailingSpace(target, output: output, in: snapshot.reading)
        let edit = Edit(snapshot: snapshot, target: target, output: output)
        if edit.reading.selectedText == target.text, output.utf16.count <= KeyboardOutput.limit {
            // A lost user selection must never turn into an insertion at a new caret.
            guard writer.select(snapshot, range: target.range, expecting: target.text) else { return finish(.failed) }
            return typeSelection(edit)
        }
        if refusals.shouldSkip(snapshot) { return retype(edit, allowFastPath: true) }
        guard canContinue() else { return finish(.failed) }
        switch writer.replace(snapshot, range: target.range, with: output) {
        case .wrote: confirm(edit)
        case .refused: recover(edit, refused: true)
        case .declined: recover(edit)
        }
    }

    private func confirm(_ edit: Edit, remaining: Int = confirmAttempts) {
        let check = writer.verify(edit.snapshot, range: edit.target.range, wrote: edit.output, over: edit.target.text)
        guard canContinue() else { return finish(.failed) }
        switch check {
        case .applied, .completed:
            refusals.noteSuccess(edit.snapshot)
            syncMirror(edit)
            // Collapsing a browser's inline completion would commit text the user never typed.
            if check == .completed { return finish(.applied) }
            settleCaret(edit, after: edit.target.range)
        case .unreadable: finish(.unknown)
        case _ where remaining > 0:
            after(0.03) { self.confirm(edit, remaining: remaining - 1) }
        case .erased:
            refusals.noteFailure(edit.snapshot)
            typeSelection(edit)
        case .unchanged, .mangled: recover(edit, refused: true)
        }
    }

    private func recover(_ edit: Edit, refused: Bool = false, remaining: Int = 10) {
        if refused { refusals.noteFailure(edit.snapshot) }
        guard canContinue() else { return finish(.failed) }
        if let fresh = usable(edit.snapshot, target: edit.target, logging: remaining == 10) {
            return retype(Edit(snapshot: fresh, target: edit.target, output: edit.output))
        }
        // Monaco can report a truncated value for over a second after refusing an AX write.
        guard remaining > 0 else { return finish(.failed) }
        after(0.15) { self.recover(edit, remaining: remaining - 1) }
    }

    func usable(_ snapshot: FieldSnapshot, target: Target, logging: Bool) -> FieldSnapshot? {
        guard case .field(let fresh) = reader.read(), fresh.handle.matches(snapshot.handle) else { return nil }
        let field = fresh.reading
        if logging { DebugLog.event("re-read: app=\(field.app) sel=\(field.selectedRange)") }
        if !field.selectedText.isEmpty || field.selectedRange.length > 0 {
            return field.selectedRange == target.range && field.selectedText == target.text ? fresh : nil
        }
        guard let range = Range(target.range, in: field.value), field.value[range] == target.text else { return nil }
        return fresh
    }

    func begin(in snapshot: FieldSnapshot, then completion: @escaping (RewriteOutcome) -> Void) -> Bool {
        guard !isSettling else { completion(.failed); return false }
        transaction = RewriteTransaction(snapshot: snapshot, session: session, reader: reader, completion: completion)
        guard canContinue() else { finish(.failed); return false }
        return true
    }

    func canContinue() -> Bool { transaction?.canContinue() == true }

    func finish(_ outcome: RewriteOutcome) {
        guard let current = transaction else { return }
        if outcome == .unknown { session.discardMirror(ifCurrent: current.revision) }
        transaction = nil
        current.finish(outcome)
    }

    func after(_ delay: TimeInterval, then work: @escaping () -> Void) {
        wait.after(delay) { [self] in
            guard canContinue() else { return finish(.failed) }
            work()
        }
    }

    func syncMirror(_ edit: Edit) {
        guard let transaction else { return }
        let original = edit.target.text
        if !original.isEmpty, session.typed.hasSuffix(original) {
            session.replaceTail(original.count, with: edit.output, ifCurrent: transaction.revision)
        } else {
            session.discardMirror(ifCurrent: transaction.revision)
        }
    }
}
