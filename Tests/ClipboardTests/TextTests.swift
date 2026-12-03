import AppKit
import Foundation
import Testing
@testable import Clipboard

@Suite("PreviewText")
struct PreviewTextTests {
    @Test func shortTextIsUnchanged() {
        #expect(PreviewText.make("hello", limit: 10) == "hello")
    }

    @Test func textAtTheLimitHasNoEllipsis() {
        #expect(PreviewText.make("0123456789", limit: 10) == "0123456789")
    }

    @Test func longTextIsCutWithEllipsis() {
        #expect(PreviewText.make("0123456789abc", limit: 10) == "0123456789\u{2026}")
    }

    @Test func lineBreaksBecomeSpaces() {
        #expect(PreviewText.make("one\ntwo\r\nthree", limit: 50) == "one two three")
    }

    @Test func blankLinesDoNotLeaveDoubleSpaces() {
        #expect(PreviewText.make("one\n\n\ntwo", limit: 50) == "one two")
    }

    @Test func whitespaceOnlyShowsAPlaceholder() {
        #expect(PreviewText.make("  \n  ") == "(whitespace)")
    }

    @Test func hugeTextOnlyReadsTheHead() {
        let huge = String(repeating: "a", count: 100_000)
        let preview = PreviewText.make(huge, limit: 20)
        #expect(preview == String(repeating: "a", count: 20) + "\u{2026}")
    }
}

@Suite("TextCombiner")
struct TextCombinerTests {
    @Test func plainTextJoinsWithNewlines() {
        #expect(TextCombiner.combine(["a", "b"]) == "a\nb")
    }

    @Test func oneJSONTextIsLeftAlone() {
        #expect(TextCombiner.combine(["{\"a\":1}"]) == "{\"a\":1}")
    }

    @Test func jsonObjectsMerge() throws {
        let merged = TextCombiner.combine(["{\"a\":1,\"list\":[1]}", "{\"b\":2,\"list\":[1,2]}"])
        let value = try JSONSerialization.jsonObject(with: Data(merged.utf8)) as? [String: Any]
        #expect(value?["a"] as? Int == 1)
        #expect(value?["b"] as? Int == 2)
        #expect(value?["list"] as? [Int] == [1, 2])
    }

    @Test func jsonArraysAppend() throws {
        let merged = TextCombiner.combine(["[1,2]", "[2,3]"])
        let value = try JSONSerialization.jsonObject(with: Data(merged.utf8)) as? [Int]
        #expect(value == [1, 2, 3])
    }

    @Test func mixedJSONAndTextJoinsAsText() {
        #expect(TextCombiner.combine(["{\"a\":1}", "hello"]) == "{\"a\":1}\nhello")
    }
}

@Suite("Paster chunks")
@MainActor
struct PasterChunkTests {
    @Test func runsOfTextJoinAndImagesStandAlone() throws {
        let png = try #require(Self.tinyPNG())
        let image = try #require(ClipItem(pngData: png))
        let items = [ClipItem(text: "a"), ClipItem(text: "b"), image, ClipItem(text: "c")]
        let chunks = Paster.chunks(for: items)
        #expect(chunks == [.text(["a", "b"]), .image(png), .text(["c"])])
    }

    @Test func runsOfFilesJoin() throws {
        let a = URL(fileURLWithPath: "/tmp/a"), b = URL(fileURLWithPath: "/tmp/b")
        let items = try [#require(ClipItem(fileURLs: [a])), #require(ClipItem(fileURLs: [b]))]
        let chunks = Paster.chunks(for: items)
        #expect(chunks == [.files([a, b])])
    }

    @Test func nonImageDataIsRejected() {
        #expect(ClipItem(pngData: Data("not an image".utf8)) == nil)
    }

    /// A 2x2 PNG made in memory, so no fixture file is needed.
    static func tinyPNG() -> Data? {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 2, pixelsHigh: 2, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        return rep?.representation(using: .png, properties: [:])
    }
}
