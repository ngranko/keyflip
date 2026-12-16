import Foundation

struct TapHealth {
    private var lastTimeout: TimeInterval?

    mutating func survivesTimeout(at now: TimeInterval, mayDeleteEvents: Bool) -> Bool {
        // Only a filtering tap can hold input. Allow one timeout per minute for wake from sleep.
        guard mayDeleteEvents else { return true }
        defer { lastTimeout = now }
        return lastTimeout.map { now - $0 >= 60 } ?? true
    }

    mutating func forget() { lastTimeout = nil }

    static func isSwallowingInput(systemIdle: TimeInterval, tapIdle: TimeInterval) -> Bool {
        systemIdle < 2 && tapIdle > 2
    }
}
