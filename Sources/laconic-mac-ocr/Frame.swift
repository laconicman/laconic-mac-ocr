import ArgumentParser
import Foundation
import LaconicMacOCRCore

struct Frame: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Save the frame shown at a time as a PNG — to read a slide before correcting OCR.",
        discussion: "Times are as links.md and the slides files print them: 12:34, 1:02:34, or seconds."
    )

    @Argument(help: "The video.")
    var video: String

    @Option(help: "When: 12:34, 1:02:34, or seconds.")
    var at: String

    @Option(help: "The PNG to write. Default: <stem>@<mm-ss>.png in the current directory.")
    var out: String?

    mutating func run() async throws {
        guard let seconds = Timecode.seconds(at) else { throw ValidationError("not a time: \(at)") }
        let source = URL(fileURLWithPath: video)
        let image = try await FrameGrabber.image(from: source, at: seconds)
        guard let png = FrameGrabber.png(image) else { throw ValidationError("could not encode the frame as PNG") }
        let name = "\(SlideDeck.stem(forVideo: source))@\(Timecode.string(seconds).replacingOccurrences(of: ":", with: "-")).png"
        let destination = URL(fileURLWithPath: out ?? name)
        try png.write(to: destination)
        print(destination.path)
    }
}
