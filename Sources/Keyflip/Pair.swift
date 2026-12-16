import Foundation
import LayoutConversion

@MainActor
final class Pair {
    private let settings: SettingsStore
    private let catalog: LayoutCatalog
    private var maps: [String: LayoutMap] = [:]
    private var observer: AnyObject?

    private(set) var enabledLayouts: [InputSourceInfo] = []

    init(settings: SettingsStore, catalog: LayoutCatalog) {
        self.settings = settings
        self.catalog = catalog
        reloadFromSystem()
        observer = catalog.watchChanges { [weak self] in
            DispatchQueue.main.async { self?.reloadFromSystem() }
        }
    }

    var slotA: String? { settings.slotA }
    var slotB: String? { settings.slotB }
    var ids: (String, String)? { settings.pairIDs() }

    var loadedMapCount: Int { maps.count }

    var conversionMaps: (slotA: LayoutMap, slotB: LayoutMap)? {
        guard let ids, let a = maps[ids.0], let b = maps[ids.1] else { return nil }
        return (slotA: a, slotB: b)
    }

    func supportsLayout(_ id: String) -> Bool { maps[id] != nil }

    func chooseSlotA(_ id: String) {
        guard id != slotB else { return }
        settings.slotA = id
        reloadFromSystem()
    }

    func chooseSlotB(_ id: String) {
        guard id != slotA else { return }
        settings.slotB = id
        reloadFromSystem()
    }

    func reloadFromSystem() {
        let enabled = catalog.enabledLayouts()
        settings.seedIfNeeded(layouts: enabled)
        enabledLayouts = enabled
        var next: [String: LayoutMap] = [:]
        for info in enabled {
            next[info.id] = catalog.loadMap(for: info)
        }
        // A slot can point at a source the user has since disabled. Keep it
        // usable rather than silently dropping half the pair.
        for id in [settings.slotA, settings.slotB].compactMap({ $0 }) where next[id] == nil {
            next[id] = catalog.findLayout(id: id).flatMap(catalog.loadMap(for:))
        }
        maps = next
    }
}
