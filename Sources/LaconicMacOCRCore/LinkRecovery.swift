import Foundation

/// How a link's spelling was arrived at.
public enum Via: String, Sendable {
    /// As OCR read it.
    case ocr
    /// Rejoined from two lines.
    case joined
    /// One OCR-confusable character swapped, and the page loaded.
    case repaired
    /// From a person's correction.
    case corrected
}

/// A person's fix for text OCR could not read.
public struct Correction: Sendable, Equatable {
    /// What the text should have read; nil when it is not a link at all.
    public let url: String?
    public let note: String

    public init(url: String?, note: String) {
        self.url = url
        self.note = note
    }
}

/// A link found in recognised text, and what checking it found.
public struct LinkRecord: Sendable {
    public let candidate: LinkCandidate
    /// The spelling that was kept.
    public let url: String
    public let via: Via
    public let outcome: LinkOutcome
    /// A correction's note; empty otherwise.
    public let note: String

    /// `url` with `https://` added to a bare `name.tld/…`.
    public var absoluteURL: String { LinkRules.withScheme(url) }
}

/// Turns candidates into checked links, repairing what OCR broke.
///
/// - A correction for the exact OCR text wins over everything.
/// - Otherwise each spelling is checked, rejoined first; the first that works is kept.
/// - If none works and the failure is a clear miss (404, 410, no such host), spellings one
///   OCR-confusable character away are tried. A repair is kept only when it loads **the page it
///   asked for**: a redirect elsewhere, above all to a sign-in page, proves nothing.
/// - A bare `name.tld` whose host doesn't exist was never a link — `obj.next` on a code slide.
public struct LinkRecovery: Sendable {
    public let checker: any LinkChecking
    public let corrections: [String: Correction]
    public let repairLimit: Int

    public init(checker: any LinkChecking, corrections: [String: Correction] = [:], repairLimit: Int = 24) {
        self.checker = checker
        self.corrections = corrections
        self.repairLimit = repairLimit
    }

    /// One record per source and link. A link read twice — two stages of a slide, two misreadings
    /// corrected to the same URL — is kept once, at its first appearance.
    public func recover(_ candidates: [LinkCandidate]) async -> [LinkRecord] {
        var records: [LinkRecord] = []
        var tried = Set<String>()
        for candidate in candidates {
            let key = candidate.source + "\u{1}" + (candidate.spellings.last ?? candidate.ocrText)
            guard tried.insert(key).inserted else { continue }
            if let record = await recover(candidate) { records.append(record) }
        }
        var kept = Set<String>()
        return records.filter { kept.insert($0.candidate.source + "\u{1}" + $0.absoluteURL).inserted }
    }

    func recover(_ candidate: LinkCandidate) async -> LinkRecord? {
        if let fix = corrections[candidate.ocrText] {
            guard let url = fix.url else { return nil }
            return LinkRecord(candidate: candidate, url: url, via: .corrected, outcome: await check(url), note: fix.note)
        }
        var first: LinkRecord?
        for (n, spelling) in candidate.spellings.enumerated() {
            let via: Via = n == 0 && candidate.spellings.count > 1 ? .joined : .ocr
            let record = LinkRecord(candidate: candidate, url: spelling, via: via, outcome: await check(spelling), note: "")
            if record.outcome.works { return record }
            if first == nil { first = record }
        }
        guard let first else { return nil }
        if first.outcome.worthRepairing {
            for variant in LinkRepair.variants(of: LinkRules.withScheme(first.url), limit: repairLimit) {
                guard let asked = URL(string: variant) else { continue }
                let outcome = await checker.check(asked)
                if let final = outcome.finalURL, LinkRules.samePage(asked, final) {
                    return LinkRecord(candidate: candidate, url: variant, via: .repaired, outcome: outcome, note: "")
                }
            }
        }
        if candidate.isBare, case .dead = first.outcome { return nil }
        return first
    }

    func check(_ spelling: String) async -> LinkOutcome {
        guard let url = LinkRules.absolute(spelling) else { return .dead("unparseable") }
        return await checker.check(url)
    }
}
