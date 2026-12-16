import Carbon
import Combine
import Foundation

public struct InputSourceInfo: Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var layoutData: Data

    public init(id: String, name: String, layoutData: Data) {
        self.id = id
        self.name = name
        self.layoutData = layoutData
    }
}

public enum InputSources {
    public static func enabledKeyboardLayouts() -> [InputSourceInfo] {
        let filter: [CFString: Any] = [
            kTISPropertyInputSourceType: kTISTypeKeyboardLayout as Any,
            kTISPropertyInputSourceIsSelectCapable: kCFBooleanTrue!,
        ]
        return list(filter).compactMap(readLayout)
    }

    public static func layout(id: String) -> InputSourceInfo? {
        findSource(id).flatMap(readLayout)
    }

    public static func currentID() -> String? {
        TISCopyCurrentKeyboardInputSource()?.takeRetainedValue().readID()
    }

    public static func currentLayoutID() -> String? {
        TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue().readID()
    }

    @discardableResult
    public static func select(_ id: String) -> Bool {
        guard let source = findSource(id) else { return false }
        return TISSelectInputSource(source) == noErr
    }

    public static func map(for info: InputSourceInfo) -> LayoutMap? {
        LayoutMapBuilder.build(id: info.id, name: info.name, layoutData: info.layoutData)
    }

    public static func observeEnabledChanges(_ handler: @escaping @Sendable () -> Void) -> AnyObject {
        let name = Notification.Name(kTISNotifyEnabledKeyboardInputSourcesChanged as String)
        return DistributedNotificationCenter.default().publisher(for: name).sink { _ in handler() }
    }

    private static func findSource(_ id: String) -> TISInputSource? {
        let filter = [kTISPropertyInputSourceID: id] as [CFString: Any]
        // A saved slot may have been disabled since the last launch.
        return list(filter).first ?? list(filter, installed: true).first
    }

    private static func list(_ filter: [CFString: Any], installed: Bool = false) -> [TISInputSource] {
        guard let sources = TISCreateInputSourceList(filter as CFDictionary, installed) else { return [] }
        return sources.takeRetainedValue() as! [TISInputSource]
    }

    private static func readLayout(_ source: TISInputSource) -> InputSourceInfo? {
        guard let id = source.readID(), let data = source.read(kTISPropertyUnicodeKeyLayoutData) as? Data,
              !data.isEmpty else { return nil }
        return InputSourceInfo(id: id, name: source.read(kTISPropertyLocalizedName) as? String ?? id, layoutData: data)
    }
}

private extension TISInputSource {
    func readID() -> String? { read(kTISPropertyInputSourceID) as? String }

    func read(_ key: CFString) -> AnyObject? {
        guard let raw = TISGetInputSourceProperty(self, key) else { return nil }
        return Unmanaged<AnyObject>.fromOpaque(raw).takeUnretainedValue()
    }
}
