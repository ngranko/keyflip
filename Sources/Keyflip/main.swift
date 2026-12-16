import AppKit
import LayoutConversion

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = SettingsStore()
    private lazy var tap = EventTap(trigger: settings.trigger, interval: NSEvent.doubleClickInterval)
    private lazy var pair = Pair(settings: settings, catalog: SystemLayouts())
    private lazy var supervisor = TapSupervisor(tap: tap)
    private lazy var status = StatusItemController(settings: settings, pair: pair, tap: tap)
    private lazy var setup = SetupController(settings: settings, pair: pair, tap: tap) { [weak self] in
        self?.status.beginRecording()
    }
    private lazy var convert: ConvertController = {
        let reader = AXFieldReader()
        let writer = FieldRewriter(session: tap.session, reader: reader, writer: AXFieldWriter(session: tap.session), wait: MainActorWait())
        return ConvertController(settings: settings, tap: tap, pair: pair, reader: reader, rewriter: writer)
    }()

    func applicationDidFinishLaunching(_ notification: Notification) {
        SingleInstance.quitOtherInstances()
        Permissions.mayPromptAutomatically = settings.setupCompleted
        convert.start()
        supervisor.start()
        status.onShowSetup = { [weak self] in self?.setup.show() }
        if !settings.setupCompleted { setup.show() }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
