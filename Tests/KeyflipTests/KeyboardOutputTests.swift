import Testing
@testable import Keyflip

@Test func unicodeChunksPreserveSurrogatesAndEveryCodeUnit() {
    let text = String(repeating: "abcdefghijklmno🦊", count: 200)
    let received = KeyboardOutput.chunkUnicode(text).map { String(decoding: $0, as: UTF16.self) }.joined()
    #expect(received == text)
}
