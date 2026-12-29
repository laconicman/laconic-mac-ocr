import ArgumentParser
import CoreGraphics
import Foundation
import LaconicMacOCRCore

struct Image: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Read the text in image files — lines, or pixel boxes to tap.",
        discussion: """
        Boxes are x,y,w,h in whole-image pixels divided by --scale: --scale 3 turns a
        3× screenshot's boxes into points. --region reads only part of the image
        (fractions x,y,w,h, top-left origin) while boxes still report the whole image.
        """
    )

    @Argument(help: "Image files.")
    var files: [String]

    @Option(help: "Recognition languages in priority order, comma-separated (ru-RU,en-US). Default: detected.")
    var languages: String?

    @Option(name: .customLong("ignore-text"),
            help: "Drop lines that read this. Case, spacing and Latin/Cyrillic look-alikes are ignored. Repeatable.")
    var ignoreText: [String] = []

    @Option(help: "Read only this region: fractions x,y,w,h of the image, 0…1, top-left origin. Boxes still cover the whole image.")
    var region: String?

    @Option(help: "Print only lines containing this text, case-insensitive — one row per occurrence, boxed to the match itself. Exit 1 when any file has no match.")
    var find: String?

    @Flag(help: "Print x,y,w,h<TAB>text in pixels instead of the lines.")
    var boxes = false

    @Option(help: "Divisor for --boxes output — image pixels per point. 3 for a 3× screenshot.")
    var scale: Double = 1

    @Flag(help: "Print JSON instead: {schema, image, width, height, lines} per file — an array for several.")
    var json = false

    mutating func run() throws {
        guard !files.isEmpty else { throw ValidationError("no files given") }
        if json && (boxes || scale != 1) {
            throw ValidationError("--json does not combine with --boxes or --scale")
        }
        guard scale > 0 else { throw ValidationError("--scale must be positive") }
        let regionRect = try region.map(Self.parseRegion)
        let languageList = (languages ?? "")
            .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        if !languageList.isEmpty {
            let supported = Set(try TextRecognizer.supportedLanguages())
            let unknown = languageList.filter { !supported.contains($0) }
            guard unknown.isEmpty else {
                throw ValidationError("unsupported language: \(unknown.joined(separator: ", ")). This Mac supports: \(supported.sorted().joined(separator: ", "))")
            }
        }
        let recognizer = TextRecognizer(languages: languageList,
                                        keepsVerticalText: true, ignoring: ignoreText)
        var records: [ImageLines] = []
        var failed = false
        for path in files {
            let url = URL(fileURLWithPath: path)
            do {
                let image = try ImageScan.decode(at: url)
                let lines: [Line]
                if let find {
                    lines = try ImageScan.matches(in: image, recognizer: recognizer,
                                                  region: regionRect, find: find)
                } else {
                    lines = try ImageScan.lines(in: image, recognizer: recognizer,
                                                region: regionRect)
                }
                if find != nil && lines.isEmpty { failed = true }
                if json {
                    records.append(ImageLines(image: path, width: image.width,
                                              height: image.height, lines: lines))
                } else {
                    if files.count > 1 { print("== \(path)") }
                    for line in lines {
                        if boxes {
                            let b = ImageScan.boxPixels(line, imageWidth: image.width,
                                                        imageHeight: image.height, scale: scale)
                            print("\(b.x),\(b.y),\(b.width),\(b.height)\t\(line.text)")
                        } else {
                            print(line.text)
                        }
                    }
                }
            } catch {
                FileHandle.standardError.write(
                    Data("image: \(path): \(error)\n".utf8))
                failed = true
            }
        }
        if json {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            let data = records.count == 1
                ? try records[0].jsonData()
                : try encoder.encode(records)
            print(String(decoding: data, as: UTF8.self))
        }
        if failed { throw ExitCode(1) }
    }

    /// "x,y,w,h" fractions → a normalised `CGRect`; Core validates the range.
    static func parseRegion(_ spec: String) throws -> CGRect {
        let parts = spec.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .compactMap(Double.init)
        guard parts.count == 4, parts.allSatisfy({ (0...1).contains($0) }),
              parts[2] > 0, parts[3] > 0,
              parts[0] + parts[2] <= 1.000001,
              parts[1] + parts[3] <= 1.000001 else {
            throw ValidationError(
                "region must be x,y,w,h fractions of the image (0…1), e.g. 0,0,0.5,1")
        }
        return CGRect(x: parts[0], y: parts[1], width: parts[2], height: parts[3])
    }
}
