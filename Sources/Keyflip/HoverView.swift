import AppKit

class HoverView: NSView {
    var onHover: (() -> Void)?
    var onHoverExit: (() -> Void)?
    var acceptsHover: Bool { true }
    private(set) var keyboardFocused = false
    private(set) var hovering = false
    private let action: () -> Void
    private var tracking: NSTrackingArea?

    init(frame: NSRect, action: @escaping () -> Void) {
        self.action = action
        super.init(frame: frame)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }

    required init?(coder: NSCoder) { nil }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseEntered(with event: NSEvent) {
        guard acceptsHover else { return }
        hovering = true
        onHover?()
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) { clearHover() }

    func clearHover() {
        hovering = false
        onHoverExit?()
        needsDisplay = true
    }

    func setKeyboardFocus(_ focused: Bool) {
        keyboardFocused = focused
        needsDisplay = true
    }

    // Drawing with dynamic NSColors keeps menu controls in sync with light and dark appearances.
    override func draw(_ dirtyRect: NSRect) {
        guard keyboardFocused else { return }
        NSColor.keyboardFocusIndicatorColor.setStroke()
        let outline = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 4, yRadius: 4)
        outline.lineWidth = 2
        outline.stroke()
    }

    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { _ = accessibilityPerformPress() }
    }

    override func accessibilityPerformPress() -> Bool {
        guard acceptsHover else { return false }
        action()
        return true
    }

    override func accessibilityChildren() -> [Any]? { [] }

    func addLabel(_ text: String, font: NSFont, frame: NSRect) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = font
        label.lineBreakMode = .byTruncatingTail
        label.frame = frame
        label.autoresizingMask = [.width]
        addSubview(label)
        return label
    }
}
