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
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        if languages.isEmpty {
            request.automaticallyDetectsLanguage = true
        } else {
            request.recognitionLanguages = languages
        }
        request.usesLanguageCorrection = false      // URLs and identifiers must not be "corrected"
        try VNImageRequestHandler(cgImage: image).perform([request])

        let lines = (request.results ?? []).compactMap { observation -> Line? in
            guard let candidate = observation.topCandidates(1).first else { return nil }
            let b = observation.boundingBox           // normalised, origin bottom-left
            if !keepsVerticalText, b.height > 3 * b.width { return nil }
            if ignoredKeys.contains(OCRText.matchKey(candidate.string)) { return nil }
            return Line(text: candidate.string, confidence: candidate.confidence,
                        box: [b.minX, 1 - b.maxY, b.width, b.height])
        }
        // Reading order: rows top to bottom (to 1% of the height), then left to right.
        return lines.sorted { a, b in
            let rowA = (a.box[1] * 100).rounded(), rowB = (b.box[1] * 100).rounded()
            return rowA != rowB ? rowA < rowB : a.box[0] < b.box[0]
        }
    }
}
