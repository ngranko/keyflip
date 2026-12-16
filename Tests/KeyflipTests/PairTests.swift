import Foundation
import LayoutConversion
import Testing
@testable import Keyflip

final class ScriptedCatalog: LayoutCatalog {
    var enabled: [InputSourceInfo]
    var installed: [InputSourceInfo]
    var unloadable: Set<String> = []

    init(enabled: [String], installed: [String] = []) {
        self.enabled = enabled.map(Self.makeInfo)
        self.installed = installed.map(Self.makeInfo)
    }

    private static func makeInfo(_ id: String) -> InputSourceInfo {
        InputSourceInfo(id: id, name: id, layoutData: Data())
    }

    func enabledLayouts() -> [InputSourceInfo] { enabled }

    func loadMap(for info: InputSourceInfo) -> LayoutMap? {
        guard !unloadable.contains(info.id) else { return nil }
        return LayoutMap(id: info.id, name: info.name, reverse: [:], forward: [:])
    }

    func findLayout(id: String) -> InputSourceInfo? {
        (enabled + installed).first { $0.id == id }
    }

    func watchChanges(_ handler: @escaping @Sendable () -> Void) -> AnyObject { NSObject() }
}

private let abc = "com.apple.keylayout.ABC"
private let rus = "com.apple.keylayout.RussianWin"
private let us = "com.apple.keylayout.US"

@MainActor
final class PairTests {
    private let suite = "KeyflipPairTests-\(UUID().uuidString)"

    deinit { UserDefaults.standard.removePersistentDomain(forName: suite) }

    private func makeSettings(slotA: String? = nil, slotB: String? = nil) -> SettingsStore {
        let settings = SettingsStore(defaults: UserDefaults(suiteName: suite)!)
        settings.slotA = slotA
        settings.slotB = slotB
        return settings
    }

    @Test func aSlotWhoseLayoutWillNotLoadIsNotReady() {
        let catalog = ScriptedCatalog(enabled: [abc, rus])
        catalog.unloadable = [rus]
        let pair = Pair(settings: makeSettings(slotA: abc, slotB: rus), catalog: catalog)
        #expect(pair.conversionMaps == nil)
    }

    @Test func twoSlotsPointingAtTheSameLayoutAreReseeded() {
        let settings = makeSettings(slotA: abc, slotB: abc)
        let pair = Pair(settings: settings, catalog: ScriptedCatalog(enabled: [abc, rus]))
        #expect(pair.conversionMaps?.slotA.id == abc)
        #expect(pair.conversionMaps?.slotB.id == rus)
    }

    @Test func choosingASlotChangesTheConversionPair() {
        let pair = Pair(
            settings: makeSettings(slotA: abc, slotB: rus),
            catalog: ScriptedCatalog(enabled: [abc, rus], installed: [us])
        )
        pair.chooseSlotA(us)
        pair.chooseSlotB(us)
        #expect(pair.conversionMaps?.slotA.id == us)
        #expect(pair.conversionMaps?.slotB.id == rus)
    }

    @Test func aSlotTheUserDisabledIsStillLoaded() {
        let pair = Pair(
            settings: makeSettings(slotA: us, slotB: rus),
            catalog: ScriptedCatalog(enabled: [abc, rus], installed: [us])
        )
        #expect(pair.conversionMaps?.slotA.id == us)
    }

    @Test func anEmptyPairSeedsLatinAndCyrillicWhenBothAreThere() {
        let settings = makeSettings()
        let pair = Pair(settings: settings, catalog: ScriptedCatalog(enabled: [us, abc, rus]))
        #expect(pair.conversionMaps?.slotA.id == abc)
        #expect(pair.conversionMaps?.slotB.id == rus)
    }

    @Test func anEmptyPairFallsBackToTheFirstTwoEnabledLayouts() {
        let settings = makeSettings()
        let german = "com.apple.keylayout.German"
        _ = Pair(settings: settings, catalog: ScriptedCatalog(enabled: [us, german]))
        #expect(settings.slotA == us)
        #expect(settings.slotB == german)
    }

    @Test func aSingleEnabledLayoutSeedsNothing() {
        let settings = makeSettings()
        let pair = Pair(settings: settings, catalog: ScriptedCatalog(enabled: [us]))
        #expect(settings.slotA == nil)
        #expect(pair.conversionMaps == nil)
    }

    @Test func reloadingPicksUpALayoutEnabledSinceLaunch() {
        let catalog = ScriptedCatalog(enabled: [abc, rus])
        let pair = Pair(settings: makeSettings(slotA: abc, slotB: rus), catalog: catalog)
        #expect(!pair.supportsLayout(us))
        catalog.enabled.append(InputSourceInfo(id: us, name: us, layoutData: Data()))
        pair.reloadFromSystem()
        #expect(pair.supportsLayout(us))
    }
}
