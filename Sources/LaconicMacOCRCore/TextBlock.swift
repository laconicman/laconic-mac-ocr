import Foundation

/// A unit of recognised text to search for links: one slide stage, or one text file.
public struct TextBlock: Sendable, Equatable {
    /// A slide deck's stem, or a text file's name.
    public let source: String
    /// Seconds into the video; nil for plain text.
    public let time: Double?
    /// The slide's title, or the file's name.
    public let context: String
    public let lines: [String]

    public init(source: String, time: Double?, context: String, lines: [String]) {
        self.source = source
        self.time = time
        self.context = context
        self.lines = lines
    }

    /// `<stem>.slides.json` gives one block per slide stage — only `slides[].start`, `.title` and
    /// `.lines[].text` are read, so any schema version works. Any other file is one block of plain
    /// text, one line per line.
    public static func load(_ url: URL) throws -> [TextBlock] {
        let name = url.lastPathComponent
        if name.hasSuffix(".slides.json") {
            let stem = String(name.dropLast(".slides.json".count))
            let deck = try JSONDecoder().decode(DeckText.self, from: Data(contentsOf: url))
            return deck.slides.map {
                TextBlock(source: stem, time: $0.start, context: $0.title, lines: $0.lines.map(\.text))
            }
        }
        let text = try String(contentsOf: url, encoding: .utf8)
        return [TextBlock(source: name, time: nil, context: name,
                          lines: text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init))]
    }

    private struct DeckText: Decodable {
        struct SlideText: Decodable {
            struct LineText: Decodable { let text: String }
            let start: Double
            let title: String
            let lines: [LineText]
        }
        let slides: [SlideText]
    }
}
