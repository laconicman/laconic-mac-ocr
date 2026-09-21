import ArgumentParser

@main
struct LaconicMacOCR: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "laconic-mac-ocr",
        abstract: "On-device OCR with Apple Vision: slides out of videos, and the links on them.",
        discussion: """
        Nothing leaves the Mac except the link checks, which request each link's headers.
        Images and PDFs are next; until then, mac-ocr reads them.
        """,
        version: "0.1.0",
        subcommands: [Slides.self, Links.self, Frame.self]
    )
}
