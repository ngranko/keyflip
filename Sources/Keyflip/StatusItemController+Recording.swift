import AppKit

extension StatusItemController {
    func beginRecording() {
        cancelRecording()
        // The recorder reads the same tap the trigger does; without it the
        // panel would sit there swallowing nothing.
        if !tap.isActive {
            if Permissions.accessibilityTrusted { retryTap() } else { Permissions.requestFromUser() }
            guard tap.isActive else { return }
        }
        let panel = RecordPanel.make(anchoredTo: statusItem.button)
        recordPanel = panel
        panel.delegate = self
        panel.onCancel = { [weak self] in self?.cancelRecording() }
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        tap.startRecording(interval: NSEvent.doubleClickInterval) { [weak self, weak panel] result in
            guard let self, let panel, self.recordPanel === panel else { return }
            if case .captured(let trigger) = result {
                self.settings.trigger = trigger
                self.tap.setTrigger(trigger)
                self.pillsView?.trigger.setTitle(trigger.glyph)
            }
            self.cancelRecording()
        }
    }

    func cancelRecording() {
        tap.stopRecording()
        recordPanel?.delegate = nil
        recordPanel?.close()
        recordPanel = nil
    }

    func windowDidResignKey(_ notification: Notification) { cancelRecording() }
    func windowWillClose(_ notification: Notification) { cancelRecording() }
}
