import AppKit

final class LayoutRow: HoverView {
    private let tick = NSTextField(labelWithString: "")
    override var acceptsHover: Bool { isAccessibilityEnabled() }

    init(title: String, on: Bool, disabled: Bool, action: @escaping () -> Void) {
        super.init(frame: NSRect(x: 0, y: 0, width: 140, height: 22), action: action)
        tick.font = .menuFont(ofSize: 11)
        tick.alignment = .center
        tick.frame = NSRect(x: 4, y: 4, width: 14, height: 14)
        addSubview(tick)
        _ = addLabel(title, font: .menuFont(ofSize: 13), frame: NSRect(x: 22, y: 3, width: 114, height: 16))
        setAccessibilityRole(.checkBox)
        set(on: on, disabled: disabled)
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        if hovering && acceptsHover {
            NSColor.controlAccentColor.setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 4, yRadius: 4).fill()
        }
        super.draw(dirtyRect)
    }

    func set(on: Bool, disabled: Bool) {
        tick.stringValue = on ? "✓" : " "
        setAccessibilityValue(on ? 1 : 0)
        setAccessibilityEnabled(!disabled)
        alphaValue = disabled ? 0.4 : 1
        if disabled { clearHover() }
    }
}
