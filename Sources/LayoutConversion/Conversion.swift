import Foundation

public struct Conversion: Equatable, Sendable {
    public var fromSourceID: String
    public var destinationID: String
    public var output: String

    public init(fromSourceID: String, destinationID: String, output: String) {
        self.fromSourceID = fromSourceID
        self.destinationID = destinationID
        self.output = output
    }
}

public enum PairFollow {
    // An IME may report two different sources. Give the first slot priority.
    public static func chooseDestination(from current: [String], in pair: (String, String)) -> String? {
        if current.contains(pair.0) { return pair.1 }
        return current.contains(pair.1) ? pair.0 : nil
    }
}

public enum PairConversion {
    static let typographic = ["‘": "'", "’": "'", "“": "\"", "”": "\""]

    private static func findStroke(_ ch: String, on map: LayoutMap) -> KeyStroke? {
        map.reverse[ch] ?? typographic[ch].flatMap { map.reverse[$0] }
    }

    public static func convert(target: String, slotA: LayoutMap, slotB: LayoutMap,
                               currentSourceID: String?) -> Conversion? {
        var votes = 0
        for ch in target.map(String.init) {
            if findStroke(ch, on: slotA) != nil { votes += 1 }
            if findStroke(ch, on: slotB) != nil { votes -= 1 }
        }
        guard votes != 0 || currentSourceID == slotA.id || currentSourceID == slotB.id else { return nil }
        let useA = votes > 0 || (votes == 0 && currentSourceID == slotA.id)
        let (from, to) = useA ? (slotA, slotB) : (slotB, slotA)
        let output = target.reduce(into: "") { result, character in
            let ch = String(character)
            result += findStroke(ch, on: from).flatMap { to.forward[$0] } ?? ch
        }
        return Conversion(fromSourceID: from.id, destinationID: to.id, output: output)
    }
}
