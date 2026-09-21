/// One line of recognised text, as Vision returned it.
public struct Line: Codable, Sendable, Equatable {
    public let text: String

    /// Vision's confidence, 0…1 — a three-level signal in practice, not a fine one. Over 8,445
    /// lines of lecture slides (accurate recognition, language correction off) it took exactly
    /// three values: 0.3, 0.5 and 1. Don't threshold it finely.
    public let confidence: Float

    /// x, y, width, height, normalised to the image, origin top-left.
    public let box: [Double]

    public init(text: String, confidence: Float, box: [Double]) {
        self.text = text
        self.confidence = confidence
        self.box = box
    }
}
