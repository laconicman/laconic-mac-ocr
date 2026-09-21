import ArgumentParser
import Foundation
import LaconicMacOCRCore

struct Slides: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Read a video's slides: <stem>.slides.json (every stage) and <stem>.slides.md (to read).",
        discussion: """
        <stem> is the video's name without its extension or a trailing -<height>p quality tag:
        lecture-8-360p.mp4 → lecture-8. Calibrate the thresholds with --debug, which prints each
        sample's whole-frame and in-text differences.
        """
    )

    @Argument(help: "Video files.")
    var videos: [String]

    @Option(help: "Output directory. Default: next to each video.")
    var out: String?

    @Option(help: "Seconds between sampled frames.")
    var step: Double = 2

    @Option(help: "Mean grey difference, 0…255, over the whole frame that starts a new stretch.")
    var threshold: Float = 6

    @Option(name: .customLong("text-threshold"),
            help: "Mean grey difference, 0…255, inside the text that makes it compare the words before and after.")
    var textThreshold: Float = 2

    @Option(name: .customLong("min-chars"), help: "A stretch with fewer recognised characters is not a slide.")
    var minChars = 25

    @Option(help: "Recognition languages in priority order, comma-separated (ru-RU,en-US). Default: detected.")
    var languages: String?

    @Option(name: .customLong("ignore-text"),
            help: "Drop lines that read this, such as a logo on every slide. Case, spacing and Latin/Cyrillic look-alikes are ignored. Repeatable.")
    var ignoreText: [String] = []

    @Flag(help: "Keep vertical text. Dropped by default: on slides it is a decorative side band.")
    var keepVertical = false

    @Flag(help: "Print each sample's frame difference and each stretch.")
    var debug = false

    mutating func run() async throws {
        let languageList = (languages ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        if !languageList.isEmpty {
            let supported = Set(try TextRecognizer.supportedLanguages())
            let unknown = languageList.filter { !supported.contains($0) }
            guard unknown.isEmpty else {
                throw ValidationError("unsupported language: \(unknown.joined(separator: ", ")). This Mac supports: \(supported.sorted().joined(separator: ", "))")
            }
        }
        let extractor = SlideExtractor(
            recognizer: TextRecognizer(languages: languageList, keepsVerticalText: keepVertical, ignoring: ignoreText),
            step: step, threshold: threshold, textThreshold: textThreshold, minCharacters: minChars)
        var trace: (@Sendable (String) -> Void)?
        if debug { trace = { line in print(line) } }
        for path in videos {
            let video = URL(fileURLWithPath: path)
            let deck = try await extractor.extract(from: video, trace: trace)
            let stem = SlideDeck.stem(forVideo: video)
            let directory = out.map { URL(fileURLWithPath: $0) } ?? video.deletingLastPathComponent()
            try deck.jsonData().write(to: directory.appendingPathComponent("\(stem).slides.json"))
            try SlideMarkdown.render(deck, stem: stem)
                .write(to: directory.appendingPathComponent("\(stem).slides.md"), atomically: true, encoding: .utf8)
            print("\(stem): \(deck.slides.count) slide stages from \(Int(deck.duration)) s → \(directory.path)/\(stem).slides.{json,md}")
        }
    }
}
