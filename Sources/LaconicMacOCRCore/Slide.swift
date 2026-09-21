/// One stable stretch of a video, read as text.
///
/// A stretch is what the picture shows between two changes. A slide that builds up bullet by
/// bullet is several stretches — its *stages*; ``SlideDeck`` keeps each one.
public struct Slide: Codable, Sendable {
    /// The stretch's first sample, in seconds of the video.
    public var start: Double

    /// The stretch's last sample.
    public var end: Double

    /// The sample that was read: the stretch's last, where a build-up shows the most.
    public var frame: Double

    /// The first line with six or more letters or digits — this skips stray marks above the
    /// heading. Empty when no line qualifies.
    public let title: String

    /// Every line, title included, in reading order.
    public var lines: [Line]

    public init(start: Double, end: Double, frame: Double, lines: [Line]) {
        self.start = start
        self.end = end
        self.frame = frame
        self.lines = lines
        title = lines.first { $0.text.filter { $0.isLetter || $0.isNumber }.count >= 6 }?.text ?? ""
    }

    /// The lines without the title.
    public var body: [Line] {
        guard let i = lines.firstIndex(where: { $0.text == title }) else { return lines }
        return Array(lines[..<i] + lines[(i + 1)...])
    }

    var characterCount: Int { lines.reduce(0) { $0 + $1.text.count } }

    /// Lower-cased words of two or more letters or digits.
    var words: Set<String> {
        Set(lines.flatMap { $0.text.lowercased().split { !$0.isLetter && !$0.isNumber } }
            .filter { $0.count >= 2 }.map(String.init))
    }
}
