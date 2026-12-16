import ApplicationServices
import Carbon
import Foundation

// A stalled main thread must not delay teardown (ADR 0009).
final class TapSupervisor: @unchecked Sendable {
    private let tap: EventTap
    private let queue = DispatchQueue(label: "local.Keyflip.tapsupervisor", qos: .utility)
    private var timer: DispatchSourceTimer?
    private var wasTrusted = true
    private var loggedRefusal = false

    init(tap: EventTap) { self.tap = tap }

    func start() {
        check()
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 1.5, repeating: 1.5)
        timer.setEventHandler { [weak self] in self?.check() }
        self.timer = timer
        timer.resume()
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.accessibility.api"), object: nil, queue: nil
        ) { [weak self] _ in
            guard let self else { return }
            queue.async { self.check(rebuild: true) }
        }
    }

    private func check(rebuild: Bool = false) {
        let trusted = AXIsProcessTrusted()
        DispatchQueue.main.async { Permissions.promptIfAccessibilityLapsed(available: trusted) }
        // Trust can report true long after revocation. Force a new tap to prove the grant.
        if tap.isActive, rebuild || !trusted { tap.stop() }
        defer { wasTrusted = trusted }
        guard trusted else { return }
        if !wasTrusted { tap.rearm() }
        if tap.isActive, !IsSecureEventInputEnabled() {
            let idle = CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .keyDown)
            if TapHealth.isSwallowingInput(systemIdle: idle, tapIdle: tap.secondsSinceKeyDown) {
                tap.giveUp("keys reaching the system but not the tap")
            }
        }
        guard !tap.isActive else { return }
        if tap.start() {
            loggedRefusal = false
            DebugLog.event("tap active (\(tap.modeDescription))")
        } else if !loggedRefusal {
            loggedRefusal = true
            DebugLog.event("no tap: \(tap.isRetired ? "retired after timing out" : "refused, grant missing")")
        }
    }
}
