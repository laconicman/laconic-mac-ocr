import Foundation

/// Finds what looks like a link in recognised text.
public enum LinkFinder {
    // ICU patterns (NSRegularExpression is documented thread-safe): the bare-domain one needs a
    // lookbehind, which Swift's Regex doesn't offer.
    static let schemeURL = try! NSRegularExpression(pattern: #"(?i)(?:https?://|www\.)[^\s<>"«»]+"#)
    static let bareURL = try! NSRegularExpression(pattern:
        #"(?i)(?<![\w@./:-])(?:[a-z0-9-]+\.)+(?:ru|com|org|io|net|su|info|dev|me|edu|gov|de|fr|uk|jp|cn|ai|tech|pro|xyz)(?:/[^\s<>"«»]*)?(?![\w.-])"#)

    /// Every URL on every line, with a scheme or without (`github.com/…`). A URL that runs to the
    /// end of its line, followed by a line that is one unbroken URL-ish token, is also offered
    /// rejoined — slides wrap long URLs and OCR returns each visual line separately.
    public static func candidates(in block: TextBlock) -> [LinkCandidate] {
        var out: [LinkCandidate] = []
        for (i, text) in block.lines.enumerated() {
            var found: [(Range<String.Index>, Bool)] = []
            let withScheme = ranges(of: schemeURL, in: text)
            found += withScheme.map { ($0, false) }
            for range in ranges(of: bareURL, in: text) where !withScheme.contains(where: { $0.overlaps(range) }) {
                found.append((range, true))
            }
            for (range, bare) in found {
                let raw = trimTrailing(String(text[range]))
                guard raw.count >= 8, raw.contains(".") else { continue }
                var spellings = [raw]
                if text[range.upperBound...].trimmingCharacters(in: .whitespaces).isEmpty,
                   i + 1 < block.lines.count, let rest = continuation(block.lines[i + 1]) {
                    spellings.insert(trimTrailing(String(text[range]) + rest), at: 0)
                }
                out.append(LinkCandidate(source: block.source, time: block.time, context: block.context,
                                         ocrText: spellings[0], isBare: bare, spellings: spellings))
            }
        }
        return out
    }

    /// Drops punctuation that ends a sentence rather than a URL; keeps `)` when it closes a `(`
    /// inside the URL (`…/Foo_(bar)`).
    static func trimTrailing(_ s: String) -> String {
        var s = s
        while let c = s.last,
              ".,;:!?'\"»|]}".contains(c)
                || (c == ")" && s.filter({ $0 == "(" }).count < s.filter({ $0 == ")" }).count) {
            s.removeLast()
        }
        return s
    }

    /// The rest of a wrapped URL: one token, no Cyrillic, some URL punctuation, not a new URL.
    static func continuation(_ line: String) -> String? {
        let t = line.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty, !t.contains(" "),
              t.range(of: #"\p{Cyrillic}"#, options: .regularExpression) == nil,
              t.range(of: #"[-/_.=?&%#]"#, options: .regularExpression) != nil,
              !t.lowercased().hasPrefix("http") else { return nil }
        return t
    }

    static func ranges(of pattern: NSRegularExpression, in text: String) -> [Range<String.Index>] {
        pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range, in: text) }
    }
}
