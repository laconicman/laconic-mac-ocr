import Foundation

/// The small tab-separated files people edit by hand: corrections, titles.
public enum TSV {
    /// Rows of a TSV file: `#` lines are comments; the first remaining row is a header, skipped.
    public static func rows(of url: URL) throws -> [[String]] {
        let text = try String(contentsOf: url, encoding: .utf8)
        let rows = text.split(separator: "\n")
            .filter { !$0.hasPrefix("#") && !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            .map { $0.split(separator: "\t", omittingEmptySubsequences: false).map(String.init) }
        return Array(rows.dropFirst())
    }

    /// Corrections: `ocr_text`, `url`, `note`. A url of `-` means "not a link".
    public static func corrections(_ url: URL) throws -> [String: Correction] {
        var out: [String: Correction] = [:]
        for row in try rows(of: url) where row.count >= 2 {
            out[row[0]] = Correction(url: row[1] == "-" ? nil : row[1], note: row.count > 2 ? row[2] : "")
        }
        return out
    }

    /// Headings for `links.md`: `source`, `title`.
    public static func titles(_ url: URL) throws -> [String: String] {
        var out: [String: String] = [:]
        for row in try rows(of: url) where row.count >= 2 { out[row[0]] = row[1] }
        return out
    }

    /// One field: tabs and line breaks become spaces.
    static func field(_ s: String) -> String {
        s.replacingOccurrences(of: "\t", with: " ").replacingOccurrences(of: "\n", with: " ")
    }
}
