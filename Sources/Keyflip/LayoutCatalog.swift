import LayoutConversion

protocol LayoutCatalog {
    func enabledLayouts() -> [InputSourceInfo]
    func loadMap(for info: InputSourceInfo) -> LayoutMap?
    func findLayout(id: String) -> InputSourceInfo?
    func watchChanges(_ handler: @escaping @Sendable () -> Void) -> AnyObject
}

struct SystemLayouts: LayoutCatalog {
    func enabledLayouts() -> [InputSourceInfo] { InputSources.enabledKeyboardLayouts() }
    func loadMap(for info: InputSourceInfo) -> LayoutMap? { InputSources.map(for: info) }
    func findLayout(id: String) -> InputSourceInfo? { InputSources.layout(id: id) }
    func watchChanges(_ handler: @escaping @Sendable () -> Void) -> AnyObject { InputSources.observeEnabledChanges(handler) }
}
