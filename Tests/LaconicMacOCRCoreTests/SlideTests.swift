import Foundation
import Testing
@testable import LaconicMacOCRCore

@Suite("Slides", .serialized)     // Vision blocks its thread; too many at once deadlock
struct SlideTests {
    func slide(_ texts: [String], start: Double = 0) -> Slide {
        Slide(start: start, end: start + 4, frame: start + 4,
              lines: texts.map { Line(text: $0, confidence: 1, box: [0, 0, 0.5, 0.05]) })
    }

    @Test func theTitleSkipsStrayMarks() {
        let s = slide(["D", "ИСП", "Лекция 1", "Введение в статический анализ"])
        #expect(s.title == "Лекция 1")
        #expect(s.body.map(\.text) == ["D", "ИСП", "Введение в статический анализ"])
    }

    @Test func stemDropsTheExtensionAndATrailingQualityTag() {
        #expect(SlideDeck.stem(forVideo: URL(fileURLWithPath: "/v/lecture-8-l7-360p.mp4")) == "lecture-8-l7")
        #expect(SlideDeck.stem(forVideo: URL(fileURLWithPath: "/v/talk.mov")) == "talk")
        #expect(SlideDeck.stem(forVideo: URL(fileURLWithPath: "/v/a-1080p-cut.mp4")) == "a-1080p-cut")
    }

    @Test func aBuildUpMergesIntoItsFullestStage() {
        let merged = SlideMerging.mergeRepeats([
            slide(["Кольца защиты", "User Applications", "Device Drivers"], start: 30),
            slide(["Кольца защиты", "User Applications", "Device Drivers", "Kernel"], start: 36),
        ])
        #expect(merged.count == 1)
        #expect(merged[0].start == 30)
        #expect(merged[0].lines.count == 4)
    }

    @Test func aStageWithALinkTheFullerLacksIsKept() {
        let merged = SlideMerging.mergeRepeats([
            slide(["Ссылки на исследования", "Реверс-инжиниринг драйверов", "https://example.org/drivers"], start: 30),
            slide(["Ссылки на исследования", "Реверс-инжиниринг драйверов", "Описание проблем со сторонними драйверами"], start: 36),
        ])
        #expect(merged.count == 2)
    }

    @Test func readingViewFoldsStagesButKeepsNumberedPartsApart() {
        let deck = SlideDeck(video: "v.mp4", duration: 100, step: 2, threshold: 6, textThreshold: 2, slides: [
            slide(["Анализ указателей (1/2)", "первая часть"], start: 0),
            slide(["Анализ указателей (2/2)", "вторая часть"], start: 10),
            slide(["Кольца защиты", "Ring 0"], start: 20),
            slide(["Кольца защиты", "Ring 0", "Ring 3"], start: 30),
        ])
        let md = SlideMarkdown.render(deck, stem: "v")
        #expect(md.components(separatedBy: "\n## ").count - 1 == 3)
        #expect(md.contains("Кольца защиты _(2 stages)_"))
        #expect(md.contains("Ring 3"))
    }

    @Test func timecodes() {
        #expect(Timecode.string(5) == "00:05")
        #expect(Timecode.string(754.3) == "12:34")
        #expect(Timecode.string(3754) == "1:02:34")
    }

    @Test func timecodesParseBack() {
        #expect(Timecode.seconds("12:34") == 754)
        #expect(Timecode.seconds("1:02:34") == 3754)
        #expect(Timecode.seconds("754.5") == 754.5)
        #expect(Timecode.seconds("12:3x") == nil)
        #expect(Timecode.seconds("1:2:3:4") == nil)
    }
}
