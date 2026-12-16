import AppKit
import LayoutConversion

final class PairColumnsView: MenuControlsView {
    private let pair: Pair
    private var rows: [(id: String, left: LayoutRow, right: LayoutRow)] = []

    init(pair: Pair) {
        self.pair = pair
        let height = CGFloat(max(1, pair.enabledLayouts.count)) * 22 + 18
        super.init(frame: NSRect(x: 0, y: 0, width: 300, height: height))
        autoresizingMask = [.width]
        for layout in pair.enabledLayouts {
            let left = makeRow(layout, slot: "A", pick: pair.chooseSlotA)
            let right = makeRow(layout, slot: "B", pick: pair.chooseSlotB)
            rows.append((layout.id, left, right))
        }
        registerControls(rows.flatMap { [$0.left, $0.right] })
        refresh()
    }

    required init?(coder: NSCoder) { nil }

    private func makeRow(_ layout: InputSourceInfo, slot: String, pick: @escaping (String) -> Void) -> LayoutRow {
        let row = LayoutRow(title: layout.name, on: false, disabled: false) { [weak self] in
            pick(layout.id)
            self?.refresh()
        }
        row.setAccessibilityLabel("Layout \(slot): \(layout.name)")
        row.toolTip = pair.supportsLayout(layout.id) ? layout.name : "Unsupported layout: \(layout.name)"
        addSubview(row)
        return row
    }

    private func refresh() {
        for (id, left, right) in rows {
            let unsupported = !pair.supportsLayout(id)
            left.set(on: id == pair.slotA, disabled: unsupported || id == pair.slotB)
            right.set(on: id == pair.slotB, disabled: unsupported || id == pair.slotA)
        }
    }

    private var columns: [NSRect] {
        let width = (bounds.width - 22) / 2
        return [8, width + 14].map { NSRect(x: $0, y: 8, width: width, height: bounds.height - 10) }
    }

    override func layout() {
        super.layout()
        let boxes = columns
        for (index, row) in rows.enumerated() {
            let y = bounds.height - 6 - CGFloat(index + 1) * 22
            row.left.frame = NSRect(x: boxes[0].minX + 4, y: y, width: boxes[0].width - 8, height: 22)
            row.right.frame = row.left.frame.offsetBy(dx: boxes[1].minX - boxes[0].minX, dy: 0)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        for box in columns {
            NSColor.labelColor.withAlphaComponent(0.05).setFill()
            NSBezierPath(roundedRect: box, xRadius: 8, yRadius: 8).fill()
            if rows.isEmpty {
                ("No layouts" as NSString).draw(in: box.insetBy(dx: 5, dy: 5), withAttributes: [.foregroundColor: NSColor.secondaryLabelColor])
            }
        }
    }
}
