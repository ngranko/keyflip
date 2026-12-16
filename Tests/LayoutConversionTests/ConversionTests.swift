import LayoutConversion
import Testing

private func makeLayout(_ id: String, _ characters: String) -> LayoutMap {
    var map = LayoutMap(id: id, name: id, reverse: [:], forward: [:])
    for (index, character) in characters.enumerated() {
        let key = KeyStroke(key: UInt16(index / 2), mods: index.isMultiple(of: 2) ? 0 : KeyStroke.shiftMods)
        map.reverse[String(character)] = key
        map.forward[key] = String(character)
    }
    return map
}

private let latin = makeLayout("latin", "aAnNjJ'\"/?1!-_")
private let cyrillic = makeLayout("cyrillic", "фФтТоОэЭ.,1!хХ")

@Test func chooseDirectionByVotesEvenWhenTheCurrentSourceDisagrees() {
    let result = PairConversion.convert(target: "ффa", slotA: latin, slotB: cyrillic, currentSourceID: latin.id)
    #expect(result == Conversion(fromSourceID: cyrillic.id, destinationID: latin.id, output: "aaa"))
}

@Test func breakTiesOnlyWithAParticipatingSource() {
    for id in [latin.id, cyrillic.id, "other"] {
        let result = PairConversion.convert(target: "aф", slotA: latin, slotB: cyrillic, currentSourceID: id)
        switch id {
        case latin.id: #expect(result?.output == "фф")
        case cyrillic.id: #expect(result?.output == "aa")
        default: #expect(result == nil)
        }
    }
}

@Test(arguments: [
    ("A?!", "Ф,!"), ("a👋¶—", "ф👋¶—"), ("’njn", "этот"), ("'njn", "этот"),
])
func convertPhysicalKeysAndPreserveUnmappedText(_ input: String, expected: String) {
    let result = PairConversion.convert(target: input, slotA: latin, slotB: cyrillic, currentSourceID: nil)
    #expect(result?.output == expected)
}
