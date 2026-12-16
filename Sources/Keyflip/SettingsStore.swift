import Foundation
import LayoutConversion

final class SettingsStore {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.removeObject(forKey: "axWriteRefused")
    }

    var setupCompleted: Bool {
        get { defaults.bool(forKey: "setupCompleted") }
        set { defaults.set(newValue, forKey: "setupCompleted") }
    }

    var slotA: String? {
        get { defaults.string(forKey: "slotA") }
        set { defaults.set(newValue, forKey: "slotA") }
    }

    var slotB: String? {
        get { defaults.string(forKey: "slotB") }
        set { defaults.set(newValue, forKey: "slotB") }
    }

    var trigger: Trigger {
        get {
            guard let data = defaults.data(forKey: "trigger") else { return .default }
            return (try? JSONDecoder().decode(Trigger.self, from: data)) ?? .default
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) { defaults.set(data, forKey: "trigger") }
        }
    }

    func pairIDs() -> (String, String)? {
        guard let a = slotA, let b = slotB, a != b else { return nil }
        return (a, b)
    }

    func seedIfNeeded(layouts: [InputSourceInfo]) {
        guard pairIDs() == nil, layouts.count >= 2 else { return }
        let preferred = ["com.apple.keylayout.ABC", "com.apple.keylayout.RussianWin"]
        let ids = layouts.map(\.id)
        let selected = preferred.allSatisfy(ids.contains) ? preferred : ids
        slotA = selected[0]
        slotB = selected[1]
    }
}
