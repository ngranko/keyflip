import AppKit

final class PillsView: MenuControlsView {
    let login: PillButton
    let trigger: PillButton

    init(triggerGlyph: String, onSetTrigger: @escaping () -> Void, onToggleLogin: @escaping () -> Void) {
        login = PillButton(title: "", subtitle: "Launch at login", action: onToggleLogin)
        trigger = PillButton(title: triggerGlyph, subtitle: "Set trigger…", action: onSetTrigger)
        super.init(frame: NSRect(x: 0, y: 0, width: 300, height: 48))
        autoresizingMask = [.width]
        addSubview(trigger)
        addSubview(login)
        registerControls([trigger, login])
        refreshLogin()
    }

    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        let width = (bounds.width - 24) / 2
        trigger.frame = NSRect(x: 8, y: 4, width: width, height: 40)
        login.frame = trigger.frame.offsetBy(dx: width + 8, dy: 0)
    }

    func refreshLogin() {
        login.setTitle(LaunchAtLogin.needsApproval ? "Approval needed…" : (LaunchAtLogin.isEnabled ? "On" : "Off"))
    }
}

final class PillButton: HoverView {
    private lazy var titleField = addLabel("", font: .systemFont(ofSize: 12, weight: .semibold),
                                           frame: NSRect(x: 10, y: 18, width: 120, height: 15))

    init(title: String, subtitle: String, action: @escaping () -> Void) {
        super.init(frame: NSRect(x: 0, y: 0, width: 140, height: 40), action: action)
        setAccessibilityLabel(subtitle)
        setTitle(title)
        let label = addLabel(subtitle, font: .systemFont(ofSize: 11), frame: NSRect(x: 10, y: 4, width: 120, height: 14))
        label.textColor = .secondaryLabelColor
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 7, yRadius: 7)
        let color = hovering ? NSColor.controlAccentColor.withAlphaComponent(0.12) : NSColor.labelColor.withAlphaComponent(0.05)
        color.setFill()
        path.fill()
        NSColor.separatorColor.setStroke()
        path.stroke()
        super.draw(dirtyRect)
    }

    func setTitle(_ title: String) {
        titleField.stringValue = title
        setAccessibilityValue(title)
    }
}
