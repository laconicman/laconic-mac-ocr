import CoreGraphics
import Vision

/// Reads the lines of text in an image with Apple Vision, on-device.
///
/// Docs: https://developer.apple.com/documentation/vision/vnrecognizetextrequest
public struct TextRecognizer: Sendable {
    /// BCP-47 codes in priority order, e.g. `["ru-RU", "en-US"]`. Empty: Vision detects the language.
    public let languages: [String]

    /// Vertical text is dropped unless this is set. On slides it is decoration — a rotated band
    /// with the organisation's name along one edge (measured on the FSTEC lectures: 0.02 of the
    /// width, up to 0.85 of the height). Slide text is never three times taller than wide; a lone
    /// digit is about square.
    public let keepsVerticalText: Bool

    private let ignoredKeys: Set<String>

    /// - Parameter ignoring: lines to drop, such as a logo that is on every slide. A line matches
    ///   when it reads the same after case, spacing and Latin/Cyrillic look-alikes are ignored.
    public init(languages: [String] = [], keepsVerticalText: Bool = false, ignoring: [String] = []) {
        self.languages = languages
        self.keepsVerticalText = keepsVerticalText
        ignoredKeys = Set(ignoring.map(OCRText.matchKey))
    }

    /// The recognition languages this Mac supports.
    public static func supportedLanguages() throws -> [String] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        return try request.supportedRecognitionLanguages()
    }

    public func lines(in image: CGImage) throws -> [Line] {
        try observed(in: image).map(\.line).sorted(by: Self.readingOrder)
    }

    /// One `Line` per case-insensitive occurrence of `find` in the
    /// recognised text — `--find`'s output. The box is the word or
    /// words containing the match (`VNRecognizedText.boundingBox(for:)`
    /// is word-precise at `.accurate`, so two hits inside one word
    /// answer the same box and collapse to one row), the line's box
    /// when Vision returns nil; text and confidence stay the line's.
    /// Same reading order as `lines`.
    public func matches(in image: CGImage, find: String) throws -> [Line] {
        var out: [Line] = []
        for observed in try observed(in: image) {
            var rest = observed.line.text.startIndex..<observed.line.text.endIndex
            while let hit = observed.line.text.range(
                of: find, options: .caseInsensitive, range: rest) {
                let box: [Double]
                if let b = try? observed.candidate.boundingBox(for: hit)?.boundingBox {
                    // Normalised, origin bottom-left — Line.box's flip.
                    box = [b.minX, 1 - b.maxY, b.width, b.height]
                } else {
                    box = observed.line.box
                }
                let line = Line(text: observed.line.text,
                                confidence: observed.line.confidence, box: box)
                // Identical text and box — the same word answered
                // twice; one row carries all the information.
                if !out.contains(where: { $0.text == line.text
                                          && $0.box == line.box }) {
                    out.append(line)
                }
                rest = hit.upperBound..<observed.line.text.endIndex
            }
        }
        return out.sorted(by: Self.readingOrder)
    }

    /// Top-to-bottom rows (to 1% of the height), then left to right.
    private static func readingOrder(_ a: Line, _ b: Line) -> Bool {
        let rowA = (a.box[1] * 100).rounded(), rowB = (b.box[1] * 100).rounded()
        return rowA != rowB ? rowA < rowB : a.box[0] < b.box[0]
    }

    /// A recognised line plus the Vision text `boundingBox(for:)`
    /// answers range queries on — kept private: `VNRecognizedText`
    /// isn't `Sendable`.
    private struct Observed {
        let line: Line
        let candidate: VNRecognizedText
    }

    private func observed(in image: CGImage) throws -> [Observed] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        if languages.isEmpty {
            request.automaticallyDetectsLanguage = true
        } else {
            request.recognitionLanguages = languages
        }
        request.usesLanguageCorrection = false      // URLs and identifiers must not be "corrected"
        try VNImageRequestHandler(cgImage: image).perform([request])

        return (request.results ?? []).compactMap { observation in
            guard let candidate = observation.topCandidates(1).first else { return nil }
            let b = observation.boundingBox           // normalised, origin bottom-left
            if !keepsVerticalText, b.height > 3 * b.width { return nil }
            if ignoredKeys.contains(OCRText.matchKey(candidate.string)) { return nil }
            return Observed(
                line: Line(text: candidate.string, confidence: candidate.confidence,
                           box: [b.minX, 1 - b.maxY, b.width, b.height]),
                candidate: candidate)
        }
    }
}
