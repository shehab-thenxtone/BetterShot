import BetterShotCore
import CoreGraphics
import CoreText
import Foundation
import Testing
@testable import BetterShotServices

struct VisionOCRProviderTests {
    /// White canvas with `text` in large black type, so recognition is unambiguous.
    private func textImage(_ text: String, width: Int = 520, height: Int = 140, opaqueBackground: Bool = true) -> CGImage {
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        if opaqueBackground {
            context.setFillColor(CGColor(gray: 1, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }

        let font = CTFontCreateWithName("HelveticaNeue" as CFString, 64, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0, alpha: 1),
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
        context.textPosition = CGPoint(x: 24, y: 48)
        CTLineDraw(line, context)
        return context.makeImage()!
    }

    @Test func recognizesEnglishTextAndItsWords() async throws {
        let image = textImage("Hello World")
        let lines = try await VisionOCRProvider().recognize(in: image, languages: [.english])

        let text = TextAssembler.plainText(from: lines).lowercased()
        #expect(text.contains("hello"))
        #expect(text.contains("world"))

        let words = lines.flatMap(\.words)
        #expect(words.count >= 2)
        #expect(words[0].rect.minX < words[1].rect.minX) // left to right
    }

    @Test func rectanglesAreInImagePixelsWithATopLeftOrigin() async throws {
        let image = textImage("Hello World")
        let lines = try await VisionOCRProvider().recognize(in: image, languages: [.english])
        let line = try #require(lines.first)

        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height).insetBy(dx: -2, dy: -2)
        #expect(bounds.contains(line.rect))
        // The text baseline sits near the bottom third of a 140pt image, so in top-left coordinates the line
        // is in the lower half — not the upper half a bottom-left origin would give.
        #expect(line.rect.midY > CGFloat(image.height) / 2)
    }

    @Test func textOnATransparentBackgroundIsStillRead() async throws {
        // Vision reads transparent pixels as black, so black text on a see-through capture (a window with its
        // rounded corners and shadow) used to come back empty without any error.
        let image = textImage("Hello World", opaqueBackground: false)
        let lines = try await VisionOCRProvider().recognize(in: image, languages: [.english])

        let text = TextAssembler.plainText(from: lines).lowercased()
        #expect(text.contains("hello"))
        #expect(text.contains("world"))
    }

    private struct Flaky: Error {}

    @Test func aRequestThatFailsOnceIsTriedAgain() throws {
        var calls = 0
        let result = try VisionOCRProvider.retrying(attempts: 3, pause: .milliseconds(1)) { () throws -> String in
            calls += 1
            if calls < 2 { throw Flaky() }
            return "text"
        }
        #expect(result == "text")
        #expect(calls == 2)
    }

    @Test func aRequestThatKeepsFailingGivesUpWithItsError() {
        var calls = 0
        #expect(throws: Flaky.self) {
            try VisionOCRProvider.retrying(attempts: 3, pause: .milliseconds(1)) { () throws -> Int in
                calls += 1
                throw Flaky()
            }
        }
        #expect(calls == 3)
    }

    @Test func requestsFiredAtOnceAllSucceed() async throws {
        let image = textImage("Hello World")
        let provider = VisionOCRProvider()
        let texts = try await withThrowingTaskGroup(of: String.self) { group in
            for _ in 0..<4 { group.addTask { TextAssembler.plainText(from: try await provider.recognize(in: image, languages: [.english])) } }
            return try await group.reduce(into: []) { $0.append($1) }
        }
        #expect(texts.count == 4)
        #expect(texts.allSatisfy { $0.lowercased().contains("hello") })
    }

    @Test func aBlankImageHasNoText() async throws {
        let lines = try await VisionOCRProvider().recognize(in: textImage(""), languages: [.english])
        #expect(TextAssembler.plainText(from: lines).isEmpty)
    }
}
