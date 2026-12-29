import Foundation
import Testing
@testable import LaconicMacOCRCore

/// End to end through Apple Vision, on slides and a video made by `TestMedia`.
@Suite("Recognition", .serialized)     // Vision blocks its thread; too many at once deadlock
struct RecognitionTests {
    let russianAndEnglish = TextRecognizer(languages: ["ru-RU", "en-US"])

    @Test func readsRussianAndAURLVerbatim() throws {
        let lines = try russianAndEnglish.lines(in: TestMedia.slide([
            ("Ссылки на исследования", 54),
            ("https://example.org/fuzzing-basics", 36),
        ])).map(\.text)
        #expect(lines.contains("Ссылки на исследования"))
        #expect(lines.contains("https://example.org/fuzzing-basics"))
    }

    @Test func dropsTheVerticalBandUnlessAskedToKeepIt() throws {
        let image = TestMedia.slide([("Анализ указателей", 54)], verticalBand: "Институт системного программирования РАН")
        let kept = try TextRecognizer(languages: ["ru-RU"], keepsVerticalText: true).lines(in: image)
        try #require(kept.contains { $0.text.contains("Институт") }, "Vision should read the band when asked to")
        let dropped = try TextRecognizer(languages: ["ru-RU"]).lines(in: image)
        #expect(!dropped.contains { $0.text.contains("Институт") })
        #expect(dropped.contains { $0.text == "Анализ указателей" })
    }

    /// The logo is typed with Latin P, A, H — the way OCR reads «РАН» back.
    @Test func ignoresALogoHoweverItsLettersAreRead() throws {
        let image = TestMedia.slide([("Безопасная компиляция", 54), ("ИСП PAH", 40)])
        let plain = try russianAndEnglish.lines(in: image)
        try #require(plain.contains { OCRText.matchKey($0.text) == OCRText.matchKey("ИСП РАН") })
        let filtered = try TextRecognizer(languages: ["ru-RU", "en-US"], ignoring: ["ИСП РАН"]).lines(in: image)
        #expect(!filtered.contains { OCRText.matchKey($0.text) == OCRText.matchKey("ИСП РАН") })
    }

    @Test func splitsAVideoIntoItsSlides() async throws {
        let size = CGSize(width: 640, height: 360)              // the FSTEC lectures' 360p
        let titles = ["Введение в фаззинг", "Статический анализ кода", "Ссылки на исследования"]
        let images = titles.map { TestMedia.slide([($0, 30), ("Первый пункт слайда", 20), ("Второй пункт слайда", 20)], size: size) }
        let video = FileManager.default.temporaryDirectory.appendingPathComponent("slides-\(UUID()).mp4")
        defer { try? FileManager.default.removeItem(at: video) }
        try await TestMedia.video(of: images, seconds: 6, to: video)

        let deck = try await SlideExtractor(recognizer: russianAndEnglish).extract(from: video)
        #expect(deck.slides.map(\.title) == titles)
        #expect(deck.slides.map(\.start) == [1, 7, 13])
        #expect(deck.schema == SlideDeck.currentSchema)

        let second = try await FrameGrabber.image(from: video, at: 8)
        #expect(try russianAndEnglish.lines(in: second).first?.text == titles[1])
    }
}
