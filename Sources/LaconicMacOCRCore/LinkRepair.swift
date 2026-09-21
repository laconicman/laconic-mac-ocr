/// Spellings of a URL that OCR could have misread as the one given.
public enum LinkRepair {
    /// The characters OCR confuses, most frequent first.
    static let swaps: [(String, [String])] = [
        ("O", ["0"]), ("0", ["O", "o"]), ("o", ["0"]),
        ("l", ["1", "I"]), ("1", ["l"]), ("I", ["l", "1"]),
        ("rn", ["m"]), ("m", ["rn"]),
    ]

    /// Every spelling one swap away, in the host and path only, likeliest swaps first.
    public static func variants(of url: String, limit: Int = 24) -> [String] {
        guard let schemeEnd = url.range(of: "://")?.upperBound else { return [] }
        var out: [String] = []
        for (from, replacements) in swaps {
            var search = schemeEnd..<url.endIndex
            while let found = url.range(of: from, range: search) {
                for to in replacements { out.append(url.replacingCharacters(in: found, with: to)) }
                search = found.upperBound..<url.endIndex
            }
        }
        var seen = Set<String>()
        return Array(out.filter { seen.insert($0).inserted }.prefix(limit))
    }
}
