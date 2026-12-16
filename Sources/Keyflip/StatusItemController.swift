import AppKit
import LayoutConversion

@MainActor
final class StatusItemController: NSObject, NSMenuDelegate, NSWindowDelegate {
    let statusItem: NSStatusItem
    let settings: SettingsStore
    let pair: Pair
    let tap: EventTap
    var recordPanel: NSPanel?
    private var menuIsOpen = false
    var pillsView: PillsView?
    var onShowSetup: (() -> Void)?

    // A stable identity preserves positioning in macOS and menu bar managers.
    private static let autosaveName = "Keyflip"

    init(settings: SettingsStore, pair: Pair, tap: EventTap) {
        self.settings = settings
        self.pair = pair
        self.tap = tap
        Self.adoptLegacyPosition()
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.statusItem.autosaveName = Self.autosaveName
        super.init()
        configureButton()
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    private static func adoptLegacyPosition() {
        let defaults = UserDefaults.standard
        let legacy = "NSStatusItem Preferred Position Item-0"
        let current = "NSStatusItem Preferred Position \(autosaveName)"
        guard defaults.object(forKey: current) == nil,
              let position = defaults.object(forKey: legacy) as? Double
        else { return }
        defaults.set(position, forKey: current)
        defaults.removeObject(forKey: legacy)
    }

    private func configureButton() {
        guard let button = statusItem.button else { return }
        let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
        let image = NSImage(systemSymbolName: "arrow.left.arrow.right", accessibilityDescription: "Keyflip")
        button.image = image?.withSymbolConfiguration(config)
        button.image?.isTemplate = true
        button.toolTip = "Keyflip"
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        if menuIsOpen { return }
        pair.reloadFromSystem()
        rebuild(menu)
    }

    func menuWillOpen(_ menu: NSMenu) {
        guard menu === statusItem.menu else { return }
        menuIsOpen = true
        tap.session.end(reason: .menuOpened)
        cancelRecording()
    }

    func menuDidClose(_ menu: NSMenu) {
        guard menu === statusItem.menu else { return }
        menuIsOpen = false
    }

    private func rebuild(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.autoenablesItems = false
        if !Permissions.accessibilityTrusted {
            let grant = addAction("Enable Accessibility…", #selector(requestAccessibility), to: menu)
            grant.toolTip = Permissions.bundlePath
            menu.addItem(.separator())
        } else if !tap.isActive {
            addAction("Keyflip is inactive — Retry", #selector(retryTap), to: menu)
            menu.addItem(.separator())
        }
        addSettings(to: menu)
        menu.addItem(.separator())
        addAction("Set up Keyflip…", #selector(showSetup), to: menu)
        addAction("Copy diagnostic report", #selector(copyDiagnostics), to: menu)
        addAction("Show debug log…", #selector(showDebugLog), to: menu)
        addAction("Quit Keyflip", #selector(quitApplication), to: menu, key: "q")
    }

    @discardableResult
    private func addAction(_ title: String, _ action: Selector, to menu: NSMenu, key: String = "") -> NSMenuItem {
        let item = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    private func addSettings(to menu: NSMenu) {
        menu.addItem(Self.header("Pair"))
        if pair.conversionMaps == nil { addAction("Choose two supported layouts…", #selector(showSetup), to: menu) }
        host(PairColumnsView(pair: pair), in: menu)
        menu.addItem(.separator())
        let pills = PillsView(triggerGlyph: settings.trigger.glyph, onSetTrigger: { [weak self] in self?.setTrigger() },
                              onToggleLogin: { [weak self] in self?.toggleLogin() })
        pillsView = pills
        host(pills, in: menu)
    }

    private func host(_ view: MenuControlsView, in menu: NSMenu) {
        let item = NSMenuItem()
        item.view = view
        item.isEnabled = view.acceptsFirstResponder
        menu.addItem(item)
    }

    @objc func retryTap() {
        tap.rearm()
        if !tap.start() {
            DebugLog.event("manual tap retry refused")
            UserFeedback.showMonitoringFailure()
        }
    }

    @objc func setTrigger() {
        statusItem.menu?.cancelTracking()
        DispatchQueue.main.async { [weak self] in self?.beginRecording() }
    }

    @objc func toggleLogin() {
        defer { pillsView?.refreshLogin() }
        switch LaunchAtLogin.toggle() {
        case .changed: break
        case .requiresApproval: LaunchAtLogin.openSettings()
        case .failed(let domain, let code):
            DebugLog.event("login item failed domain=\(domain) code=\(code)")
            UserFeedback.show(title: "Could not change launch at login",
                              message: "Move Keyflip to Applications, then try again. You can also check System Settings → General → Login Items. Error: \(domain) \(code).")
        }
    }

    @objc func showSetup() {
        statusItem.menu?.cancelTracking()
        DispatchQueue.main.async { [weak self] in self?.onShowSetup?() }
    }

    @objc private func copyDiagnostics() {
        let report = DiagnosticReport.capture(settings: settings, pair: pair, tap: tap)
        NSPasteboard.general.clearContents()
        if !NSPasteboard.general.setString(report.render(log: DebugLog.snapshot()), forType: .string) {
            UserFeedback.show(title: "Could not copy diagnostics", message: "Try again, or copy the contents of Show debug log instead.")
        }
    }

    // A separate action avoids AppKit adding its standard Quit icon and
    // reserving an image column for every item in this section.
    @objc private func quitApplication() {
        NSApp.terminate(nil)
    }

    static func header(_ title: String) -> NSMenuItem {
        if #available(macOS 14.0, *) {
            return .sectionHeader(title: title)
        }
        let header = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        header.isEnabled = false
        return header
    }

    @objc private func requestAccessibility() {
        statusItem.menu?.cancelTracking()
        Permissions.requestFromUser()
    }

    @objc private func showDebugLog() {
        statusItem.menu?.cancelTracking()
        DebugLogWindow.show()
    }
}
