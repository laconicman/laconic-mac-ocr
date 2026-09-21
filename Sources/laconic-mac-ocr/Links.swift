import ArgumentParser
import Foundation
import LaconicMacOCRCore

struct Links: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Find the links in recognised text and check each one: links.tsv and links.md.",
        discussion: """
        Inputs are <stem>.slides.json files from `slides`, or plain text files. Every link is
        requested over HTTP (headers only). A link OCR misread by one character (0/O, 1/l/I, rn/m)
        is repaired when the repaired page loads. What OCR garbled worse goes in --corrections,
        keyed by the exact text in the ocr_text column, and is re-applied on every run.
        """
    )

    @Argument(help: "<stem>.slides.json files, or plain text files.")
    var inputs: [String]

    @Option(help: "Output directory.")
    var out = "."

    @Option(help: "TSV of hand corrections: ocr_text, url, note. A url of - means \"not a link\".")
    var corrections: String?

    @Option(help: "TSV of headings for links.md: source, title.")
    var titles: String?

    mutating func run() async throws {
        let files = inputs.map { URL(fileURLWithPath: $0) }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        var blocks: [TextBlock] = []
        for file in files { blocks += try TextBlock.load(file) }
        var sources: [String] = []
        for block in blocks where !sources.contains(block.source) { sources.append(block.source) }

        let candidates = blocks.flatMap(LinkFinder.candidates(in:))
        let fixes = try corrections.map { try TSV.corrections(URL(fileURLWithPath: $0)) } ?? [:]
        let headings = try titles.map { try TSV.titles(URL(fileURLWithPath: $0)) } ?? [:]
        let records = await LinkRecovery(checker: HTTPLinkChecker(), corrections: fixes).recover(candidates)

        let directory = URL(fileURLWithPath: out)
        try LinksReport.tsv(records).write(to: directory.appendingPathComponent("links.tsv"), atomically: true, encoding: .utf8)
        try LinksReport.markdown(records, sources: sources, titles: headings)
            .write(to: directory.appendingPathComponent("links.md"), atomically: true, encoding: .utf8)
        print("\(records.count) links from \(candidates.count) candidates → \(directory.path)/links.{tsv,md}")
    }
}
