/// The reading view of a ``SlideDeck``: `<stem>.slides.md`.
public enum SlideMarkdown {
    /// Neighbouring stretches with the same title are one slide shown in stages — an animated
    /// diagram, a bullet build-up — so the reading view shows its fullest stage once. Titles are
    /// compared on letters and digits only, so "(1/2)" and "(2/2)" stay apart. The JSON keeps
    /// every stage; nothing a later step needs is lost there.
    public static func render(_ deck: SlideDeck, stem: String) -> String {
        var groups: [[Slide]] = []
        for slide in deck.slides {
            if let last = groups.last?.last, key(last) == key(slide) {
                groups[groups.count - 1].append(slide)
            } else {
                groups.append([slide])
            }
        }
        var md = "# Slides · \(stem)\n\n"
        md += "_Read from `\(deck.video)` by laconic-mac-ocr (Apple Vision, on-device). "
        md += "\(groups.count) slides; times are the video's. OCR can misread characters "
        md += "(`0`/`O`, `l`/`I`) — the video is the authority. "
        md += "`\(stem).slides.json` has every stage of every slide._\n"
        for group in groups {
            guard let first = group.first, let last = group.last,
                  let fullest = group.max(by: { $0.characterCount < $1.characterCount }) else { continue }
            let stages = group.count > 1 ? " _(\(group.count) stages)_" : ""
            md += "\n## \(Timecode.string(first.start))–\(Timecode.string(last.end)) · \(fullest.title)\(stages)\n\n"
            for line in fullest.body { md += line.text + "  \n" }
        }
        return md
    }

    static func key(_ slide: Slide) -> String {
        String(slide.title.lowercased().filter { $0.isLetter || $0.isNumber })
    }
}
