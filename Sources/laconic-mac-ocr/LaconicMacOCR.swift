import ArgumentParser

@main
struct LaconicMacOCR: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "laconic-mac-ocr",
        abstract: "On-device OCR with Apple Vision: slides out of videos, the links on them, and text in images.",
        discussion: """
        Nothing leaves the Mac except the link checks, which request each link's headers.
        PDFs are next; until then, mac-ocr reads them.
        """,
        version: "0.2.0",
        subcommands: [Slides.self, Links.self, Frame.self, Image.self]
    )
}
