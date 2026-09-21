import ArgumentParser

@main
struct LaconicMacOCR: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "laconic-mac-ocr",
        abstract: "On-device OCR with Apple Vision: the slides out of a video.",
        discussion: "Nothing leaves the Mac. Images and PDFs are next; until then, mac-ocr reads them.",
        version: "0.1.0",
        subcommands: [Slides.self, Frame.self]
    )
}
