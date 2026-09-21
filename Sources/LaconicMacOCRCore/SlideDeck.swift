import Foundation

/// A video's slides — what `laconic-mac-ocr slides` writes as `<stem>.slides.json`.
public struct SlideDeck: Codable, Sendable {
    /// Bumped whenever the JSON changes shape.
    public static let currentSchema = 1

    public let schema: Int
    /// The video's file name.
    public let video: String
    /// Seconds.
    public let duration: Double
    /// Seconds between sampled frames.
    public let step: Double
    /// The grey-level difference that started a new stretch.
    public let threshold: Float
    /// The change inside the text that made the extractor compare words.
    public let textThreshold: Float
    /// Every stage of every slide, in order.
    public let slides: [Slide]

    public init(video: String, duration: Double, step: Double, threshold: Float, textThreshold: Float,
                slides: [Slide]) {
        schema = Self.currentSchema
        self.video = video
        self.duration = duration
        self.step = step
        self.threshold = threshold
        self.textThreshold = textThreshold
        self.slides = slides
    }

    /// `lecture-8-l7-360p.mp4` → `lecture-8-l7`: the file name without its extension and without a
    /// trailing `-<height>p` quality tag, so every quality of one video shares one set of outputs.
    public static func stem(forVideo url: URL) -> String {
        url.deletingPathExtension().lastPathComponent
            .replacingOccurrences(of: #"-\d+p$"#, with: "", options: .regularExpression)
    }

    /// Pretty, key-sorted JSON with unescaped slashes, so URLs stay readable and diffs stay small.
    public func jsonData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }
}
