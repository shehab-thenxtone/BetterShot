import BetterShotCore
import CoreGraphics
import Foundation
import Vision

/// On-device text recognition with Vision (`VNRecognizeTextRequest`, accurate mode). Nothing leaves the Mac.
public struct VisionOCRProvider: OCRProvider {
    /// How many times a request is tried. Vision's first request after a new build or a cold start spends ~25 s
    /// loading its model, and a request that arrives while that is happening can fail with `CRImageReaderError`
    /// ("The operation couldn't be completed"); the same request succeeds a moment later.
    static let attempts = 3

    public init() {}

    public func recognize(in image: CGImage, languages: [OCRLanguage]) async throws(OCRError) -> [RecognizedLine] {
        let identifiers = languages.map(\.identifier)
        do {
            // Requests run one at a time (see `RecognitionQueue`), off the main actor: Vision's perform() is
            // synchronous and can take a while.
            return try await Self.queue.run {
                try Self.retrying(attempts: Self.attempts) { try Self.perform(on: image, languages: identifiers) }
            }
        } catch {
            throw .failed(error.localizedDescription)
        }
    }

    /// Loads Vision's text model now, so the slow first start happens at launch instead of during the user's first
    /// Capture Text. Errors are ignored: a real request retries on its own.
    public func prewarm() {
        Task.detached(priority: .utility) {
            _ = try? await Self.queue.run {
                try Self.retrying(attempts: Self.attempts) { try Self.perform(on: Self.warmUpImage, languages: ["en-US"]) }
            }
        }
    }

    // MARK: Private

    /// Vision requests wait their turn here. Two at once during the model's first load is what made them fail.
    private actor RecognitionQueue {
        func run<T: Sendable>(_ work: @Sendable () throws -> T) throws -> T { try work() }
    }

    private static let queue = RecognitionQueue()

    /// Runs `work`, trying again after a short pause if it throws, and rethrows the last error.
    static func retrying<T>(attempts: Int, pause: Duration = .milliseconds(500), _ work: () throws -> T) throws -> T {
        var lastError: (any Error)?
        for attempt in 0..<max(attempts, 1) {
            if attempt > 0 { Thread.sleep(forTimeInterval: Double(pause.components.seconds) + Double(pause.components.attoseconds) / 1e18) }
            do { return try work() } catch { lastError = error }
        }
        throw lastError ?? OCRError.failed("Text recognition failed.")
    }

    /// A small blank image. Recognizing it still loads the model, which is all a warm-up is for.
    private static var warmUpImage: CGImage {
        let context = CGContext(
            data: nil, width: 240, height: 80, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 240, height: 80))
        return context.makeImage()!
    }

    private static func perform(on image: CGImage, languages: [String]) throws -> [RecognizedLine] {
        let prepared = opaque(image)
        let found = try recognize(prepared, languages: languages, usesLanguageCorrection: true)
        if !found.isEmpty { return found }

        // Nothing found: look again letting Vision pick the language and skipping spelling correction, which can
        // throw away text that isn't prose (code, identifiers, names, other languages).
        return try recognize(prepared, languages: [], usesLanguageCorrection: false)
    }

    private static func recognize(_ image: CGImage, languages: [String], usesLanguageCorrection: Bool) throws -> [RecognizedLine] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        if languages.isEmpty {
            request.automaticallyDetectsLanguage = true
        } else {
            request.recognitionLanguages = languages
        }
        request.usesLanguageCorrection = usesLanguageCorrection
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])

        let size = CGSize(width: image.width, height: image.height)
        return (request.results ?? []).compactMap { line(from: $0, imageSize: size) }
    }

    /// The image drawn over white as plain 8-bit sRGB. Vision reads transparent pixels as black, so a capture with
    /// see-through areas (a window's rounded corners and shadow, a translucent panel) would otherwise lose its text
    /// without any error. An image that can't be redrawn is used as it is.
    private static func opaque(_ image: CGImage) -> CGImage {
        guard let context = CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return image }

        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(bounds)
        context.draw(image, in: bounds)
        return context.makeImage() ?? image
    }

    private static func line(from observation: VNRecognizedTextObservation, imageSize: CGSize) -> RecognizedLine? {
        guard let candidate = observation.topCandidates(1).first else { return nil }
        let text = candidate.string

        var words: [RecognizedWord] = []
        for range in text.ranges(of: /\S+/) {
            guard let box = try? candidate.boundingBox(for: range) else { continue }
            words.append(RecognizedWord(text: String(text[range]), rect: pixelRect(box.boundingBox, in: imageSize)))
        }
        return RecognizedLine(text: text, rect: pixelRect(observation.boundingBox, in: imageSize), words: words)
    }

    /// Vision reports 0...1 rects with a bottom-left origin; the rest of the app uses image pixels, top-left.
    private static func pixelRect(_ normalized: CGRect, in size: CGSize) -> CGRect {
        CGRect(
            x: normalized.minX * size.width,
            y: (1 - normalized.maxY) * size.height,
            width: normalized.width * size.width,
            height: normalized.height * size.height
        )
    }
}
