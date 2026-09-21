/// `links.tsv` for tools and `links.md` for people.
public enum LinksReport {
    public static let columns = ["source", "time", "context", "url", "status", "state", "via", "ocr_text", "final_url", "note"]

    public static func tsv(_ records: [LinkRecord]) -> String {
        var out = columns.joined(separator: "\t") + "\n"
        for r in records {
            let fields = [r.candidate.source, r.candidate.time.map(Timecode.string) ?? "", r.candidate.context,
                          r.absoluteURL, r.outcome.status, r.outcome.state, r.via.rawValue, r.candidate.ocrText,
                          r.outcome.finalURL?.absoluteString ?? "", r.note]
            out += fields.map(TSV.field).joined(separator: "\t") + "\n"
        }
        return out
    }

    /// Links by source, in the order given; the ones that need a person at the end.
    /// - Parameter titles: headings by source; the source's name otherwise.
    public static func markdown(_ records: [LinkRecord], sources: [String], titles: [String: String] = [:]) -> String {
        let exists = ["ok", "blocked", "tls"]
        let good = records.filter { exists.contains($0.outcome.state) }
        let needLook = records.filter { !exists.contains($0.outcome.state) }
        func count(_ via: Via) -> Int { records.filter { $0.via == via }.count }

        var md = "# Links\n\n_Found by laconic-mac-ocr in recognised text, each checked over HTTP._\n\n"
        md += "| Links | Load | Exist, refused a check | Need a look |\n|---|---|---|---|\n"
        md += "| \(records.count) | \(records.filter { $0.outcome.works }.count) "
        md += "| \(records.filter { ["blocked", "tls"].contains($0.outcome.state) }.count) | \(needLook.count) |\n\n"
        md += "| As read | Rejoined from two lines | Repaired (one OCR character) | Corrected by hand |\n|---|---|---|---|\n"
        md += "| \(count(.ocr)) | \(count(.joined)) | \(count(.repaired)) | \(count(.corrected)) |\n"

        for source in sources {
            let mine = good.filter { $0.candidate.source == source }
            guard !mine.isEmpty else { continue }
            md += "\n## \(titles[source] ?? source)\n\n"
            for r in mine {
                var note = ""
                if r.via == .repaired { note = " · repaired from `\(r.candidate.ocrText)`" }
                if r.via == .corrected { note = " · corrected by hand from `\(r.candidate.ocrText)`" + (r.note.isEmpty ? "" : ": \(r.note)") }
                if r.outcome.state != "ok" { note += " · \(r.outcome.state) \(r.outcome.status)" }
                md += "- <\(r.absoluteURL)> — \(location(r))\(note)\n"
            }
        }
        if !needLook.isEmpty {
            md += "\n## Need a look\n\nThese did not load and no single-character repair did either — or, as `moved`, "
            md += "they loaded somewhere that no longer names the page: an index or a category, so the content moved or went. "
            md += "Check each against the source at the time given. A misreading goes in the corrections file; a dead or "
            md += "moved page may be in an archive.\n\n"
            md += "| Source | Where | As read | Result |\n|---|---|---|---|\n"
            for r in needLook {
                md += "| \(titles[r.candidate.source] ?? r.candidate.source) | \(location(r)) | `\(r.candidate.ocrText)` "
                md += "| \(r.outcome.state) \(r.outcome.status) |\n"
            }
        }
        return md
    }

    /// "12:34 «Slide title»", or just the context for plain text.
    static func location(_ r: LinkRecord) -> String {
        guard let t = r.candidate.time else { return "«\(r.candidate.context)»" }
        return "\(Timecode.string(t)) «\(r.candidate.context)»"
    }
}
