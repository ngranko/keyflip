import AppKit
import Foundation

@MainActor
final class ZedSelectionReader {
    private struct Selection: Decodable {
        let len: Int
        let is_entire_line: Bool
    }

    private let clipboard: NSPasteboard
    private let wait: Wait
    private let copy: () -> Bool
    private(set) var isReading = false

    init(clipboard: NSPasteboard = .general, wait: Wait = MainActorWait(),
         copy: @escaping () -> Bool = { KeyboardOutput.copySelection() }) {
        self.clipboard = clipboard
        self.wait = wait
        self.copy = copy
    }

    static func supports(bundleID: String?, role: String) -> Bool {
        role == "AXWindow" && ["dev.zed.Zed", "dev.zed.Zed-Preview", "dev.zed.Zed-Nightly"].contains(bundleID)
    }

    enum Result: Equatable {
        case selection(String), currentLine, skip
    }

    func read(isCurrent: @escaping () -> Bool, then complete: @escaping (Result) -> Void) {
        guard !isReading, isCurrent() else { return complete(.skip) }
        let revision = clipboard.changeCount
        let saved = preserveClipboard()
        guard isCurrent(), clipboard.changeCount == revision, copy() else { return complete(.skip) }
        isReading = true
        poll(after: revision, isCurrent: isCurrent) { [self] in
            defer { isReading = false }
            let copied = clipboard.changeCount
            guard copied != revision, isCurrent(), let metadata = clipboard.data(forType: .init("zed-metadata")),
                  let text = clipboard.string(forType: .string) else { return complete(.skip) }
            let result = Self.validateSelection(text, metadata: metadata)
            // A later copy belongs to the user, even if it arrived during a blocking focus check.
            guard isCurrent(), clipboard.changeCount == copied else { return complete(.skip) }
            clipboard.clearContents()
            if !saved.isEmpty { clipboard.writeObjects(saved) }
            complete(isCurrent() ? result : .skip)
        }
    }

    private func poll(after revision: Int, remaining: Int = 10, isCurrent: @escaping () -> Bool,
                      then complete: @escaping () -> Void) {
        wait.after(0.03) { [self] in
            guard clipboard.changeCount == revision, remaining > 1, isCurrent() else { return complete() }
            poll(after: revision, remaining: remaining - 1, isCurrent: isCurrent, then: complete)
        }
    }

    static func validateSelection(_ text: String, metadata: Data) -> Result {
        guard metadata.count <= AXBudget.textLimit,
              let selections = try? JSONDecoder().decode([Selection].self, from: metadata),
              selections.count == 1, let selection = selections.first,
              selection.len == text.utf8.count else { return .skip }
        // Only Zed's automatic line copy establishes that counted deletion is safe.
        if selection.is_entire_line { return .currentLine }
        guard !text.isEmpty, text.utf16.count <= KeyboardOutput.limit else { return .skip }
        return .selection(text)
    }

    private func preserveClipboard() -> [NSPasteboardItem] {
        (clipboard.pasteboardItems ?? []).map { original in
            let saved = NSPasteboardItem()
            for type in original.types {
                if let data = original.data(forType: type) { saved.setData(data, forType: type) }
            }
            return saved
        }
    }
}
