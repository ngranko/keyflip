import AppKit
import LayoutConversion

@MainActor
final class ConvertController {
    private let settings: SettingsStore
    private let tap: EventTap
    private let pair: Pair
    private let rewriter: FieldRewriter
    private let reader: FieldReader
    private let zed = ZedSelectionReader()
    private var waitingRevision: UInt64?

    init(settings: SettingsStore, tap: EventTap, pair: Pair, reader: FieldReader, rewriter: FieldRewriter) {
        self.settings = settings
        self.tap = tap
        self.pair = pair
        self.reader = reader
        self.rewriter = rewriter
    }

    func start() {
        ElectronAccessibility.prepareFrontmost()
        KeyboardFocus.shared.watch()
        tap.onTrigger = { [weak self] in self?.handleTrigger(revision: $0) }
        DebugLog.event("start tap=\(tap.modeDescription) trigger=\(settings.trigger.glyph) maps=\(pair.loadedMapCount)")
    }

    func handleTrigger(revision: UInt64, retryingFocus: Bool = false) {
        guard revision == tap.session.inputRevision, waitingRevision != revision,
              !zed.isReading, !rewriter.isSettling, pair.conversionMaps != nil else {
            return DebugLog.event("trigger skipped: stale, busy or missing pair")
        }
        // Permission might have been granted since launch.
        KeyboardFocus.shared.watch()
        let read = reader.read()
        guard tap.session.inputRevision == revision else { return }
        Permissions.promptIfAccessibilityLapsed(available: read.accessibilityAvailable)
        switch read {
        case .unavailable, .unsupported: tap.session.end(reason: .accessibilityUnavailable)
        case .markedText: tap.session.end(reason: .markedText)
        case .secure: tap.session.end(reason: .secureInput)
        case .noFocus:
            if retryingFocus || !waitForAccessibility(revision) { togglePair() }
        case .field(var snapshot):
            snapshot.inputRevision = revision
            convert(snapshot)
        }
    }

    private func waitForAccessibility(_ revision: UInt64) -> Bool {
        guard let pid = KeyboardFocus.shared.applicationPID() else { return false }
        let delay = ElectronAccessibility.remainingDelay(for: pid)
        guard delay > 0 else { return false }
        waitingRevision = revision
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.waitingRevision == revision else { return }
            self.waitingRevision = nil
            guard KeyboardFocus.shared.applicationPID() == pid else { return }
            self.handleTrigger(revision: revision, retryingFocus: true)
        }
        return true
    }

    private func convert(_ snapshot: FieldSnapshot) {
        let field = snapshot.reading
        DebugLog.event("field: app=\(field.app) role=\(field.role) sel=\(field.selectedRange)")
        guard ZedSelectionReader.supports(bundleID: snapshot.handle.application?.bundleIdentifier, role: field.role)
        else { return convertField(snapshot) }
        let probe = RewriteTransaction(snapshot: snapshot, session: tap.session, reader: reader, completion: { _ in })
        zed.read(isCurrent: probe.canContinue) { [weak self] result in
            guard let self else { return }
            switch result {
            case .skip: return
            case .currentLine: self.convertField(snapshot)
            case .selection(let text):
                self.apply(text, in: snapshot) { output, done in
                    self.rewriter.typeOverCopiedSelection(output, in: snapshot, then: done)
                }
            }
        }
    }

    private func convertField(_ snapshot: FieldSnapshot) {
        let verdict = TargetSelection.choose(in: snapshot.reading, session: tap.session) { note in
            switch note {
            case .caretDisagreed(_, _, let keep): DebugLog.event("caret mismatch: use mirror=\(keep)")
            case .fieldHidesStartOfRun: DebugLog.event("field shows partial word")
            case .noTarget: DebugLog.event("no target")
            }
        }
        guard snapshot.inputRevision == tap.session.inputRevision else { return }
        switch verdict {
        case .field(let target):
            apply(target.text, in: snapshot) { output, done in
                rewriter.rewrite(target, to: output, in: snapshot, then: done)
            }
        case .mirror(let text, let trailing):
            apply(text, in: snapshot) { output, done in
                rewriter.typeOverMirror((text, trailing), as: output, in: snapshot, then: done)
            }
        case .none, .unusable: togglePair()
        }
    }

    private func togglePair() {
        guard let ids = pair.ids else { return }
        let current = [InputSources.currentID(), InputSources.currentLayoutID()].compactMap { $0 }
        if let next = PairFollow.chooseDestination(from: current, in: ids) { follow(next) }
    }

    private func follow(_ destination: String) {
        DebugLog.event("follow \(destination) ok=\(InputSources.select(destination))")
    }

    private func apply(_ text: String, in snapshot: FieldSnapshot,
                       rewrite: (String, @escaping (RewriteOutcome) -> Void) -> Void) {
        guard let maps = pair.conversionMaps,
              let conversion = PairConversion.convert(target: text, slotA: maps.slotA, slotB: maps.slotB,
                                                       currentSourceID: InputSources.currentID()),
              snapshot.inputRevision == tap.session.inputRevision else { return }
        DebugLog.event("convert: \(conversion.fromSourceID) → \(conversion.destinationID) \(DebugLog.describeText(text))")
        if conversion.output == text { return follow(conversion.destinationID) }
        // Changing the input source mid-rewrite can interrupt synthesized keystrokes.
        rewrite(conversion.output) { [weak self] outcome in
            if outcome.shouldFollow { self?.follow(conversion.destinationID) }
        }
    }
}
