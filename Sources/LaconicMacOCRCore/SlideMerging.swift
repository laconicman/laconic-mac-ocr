import Foundation

/// When two neighbouring stretches are one slide.
enum SlideMerging {
    /// Merges neighbours whose words mostly coincide — one is a build-up of the other, or the same
    /// slide on both sides of a camera cut — and keeps the fuller. Never when the other one has a
    /// link line the fuller lacks: a link revealed in one stage only must survive.
    static func mergeRepeats(_ slides: [Slide]) -> [Slide] {
        var kept: [Slide] = []
        for slide in slides {
            if let last = kept.last {
                let a = last.words, b = slide.words
                let smaller = Double(max(1, min(a.count, b.count)))
                let (fuller, other) = slide.characterCount > last.characterCount ? (slide, last) : (last, slide)
                if Double(a.intersection(b).count) / smaller >= 0.85,
                   linkLines(other).isSubset(of: linkLines(fuller)) {
                    var merged = fuller
                    merged.start = last.start
                    merged.end = slide.end
                    kept[kept.count - 1] = merged
                    continue
                }
            }
            kept.append(slide)
        }
        return kept
    }

    /// Lines that look as if they carry a link.
    static func linkLines(_ slide: Slide) -> Set<String> {
        Set(slide.lines.map(\.text).filter {
            $0.range(of: #"https?:|www\.|\.(ru|com|org|io|net|su|рф)\b"#, options: .regularExpression) != nil
        })
    }
}
