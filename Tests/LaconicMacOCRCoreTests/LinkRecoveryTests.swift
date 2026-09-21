import Foundation
import Testing
@testable import LaconicMacOCRCore

/// Answers from a table; anything not in it is a 404.
struct FakeChecker: LinkChecking {
    let answers: [String: LinkOutcome]
    func check(_ url: URL) async -> LinkOutcome { answers[url.absoluteString] ?? .broken(404) }
}

@Suite("LinkRecovery")
struct LinkRecoveryTests {
    func candidate(_ spellings: [String], bare: Bool = false, source: String = "lecture-8") -> LinkCandidate {
        LinkCandidate(source: source, time: 679, context: "Ссылки", ocrText: spellings[0], isBare: bare, spellings: spellings)
    }

    func ok(_ s: String) -> LinkOutcome { .ok(status: 200, final: URL(string: s)!) }

    @Test func keepsARepairThatLoadsThePageItAskedFor() async throws {
        let checker = FakeChecker(answers: ["https://h0mbre.github.io/RyzenMaster_CVE": ok("https://h0mbre.github.io/RyzenMaster_CVE/")])
        let record = try #require(await LinkRecovery(checker: checker).recover([candidate(["https://hOmbre.github.io/RyzenMaster_CVE"])]).first)
        #expect(record.via == .repaired)
        #expect(record.url == "https://h0mbre.github.io/RyzenMaster_CVE")
    }

    /// The real case: OCR read `svace-support` correctly; `svace-supp0rt` "loaded" only because
    /// GitLab sends an unknown path to its sign-in page.
    @Test func refusesARepairThatOnlyReachesASignInPage() async throws {
        let signIn = URL(string: "https://gitlab.ispras.ru/users/sign_in")!
        let checker = FakeChecker(answers: ["https://gitlab.ispras.ru/svace/svace-supp0rt/-/issues": .auth(signIn)])
        let record = try #require(await LinkRecovery(checker: checker).recover([candidate(["https://gitlab.ispras.ru/svace/svace-support/-/issues"])]).first)
        #expect(record.via == .ocr)
        #expect(record.outcome == .broken(404))
    }

    @Test func refusesARepairRedirectedToAnotherPage() async throws {
        let checker = FakeChecker(answers: ["https://example.org/rn0ved": ok("https://example.org/")])
        let record = try #require(await LinkRecovery(checker: checker).recover([candidate(["https://example.org/rnOved"])]).first)
        #expect(record.via == .ocr)
    }

    @Test func prefersTheRejoinedSpellingWhenItLoads() async throws {
        let joined = "https://posts.example.io/methodology-for-static-reverse-engineering"
        let checker = FakeChecker(answers: [joined: ok(joined)])
        let record = try #require(await LinkRecovery(checker: checker).recover([candidate([joined, "https://posts.example.io/methodology-for-static-reverse-"])]).first)
        #expect(record.via == .joined)
        #expect(record.url == joined)
    }

    @Test func aCorrectionWinsAndADashDrops() async {
        let gcc = "https://gcc.gnu.org/onlinedocs/gcc/Warning-Options.html"
        let recovery = LinkRecovery(checker: FakeChecker(answers: [gcc: ok(gcc)]), corrections: [
            "https://goc.gnu.org/onlinedocs/gco/Waring-Options.html": Correction(url: gcc, note: "read from the frame"),
            "http://localhost.port": Correction(url: nil, note: "a placeholder"),
        ])
        let records = await recovery.recover([
            candidate(["https://goc.gnu.org/onlinedocs/gco/Waring-Options.html"]),
            candidate(["http://localhost.port"]),
        ])
        #expect(records.map(\.url) == [gcc])
        #expect(records.first?.via == .corrected)
    }

    @Test func aLinkReadTwiceIsKeptOnce() async {
        let mypy = "https://github.com/python/mypy/wiki/Unsupported-Python-Features"
        let recovery = LinkRecovery(checker: FakeChecker(answers: [mypy: ok(mypy)]), corrections: [
            "https://githuh.com/mthon/myry/niki/Unsupoozted-Python-Features": Correction(url: mypy, note: ""),
            "https://githuh.com/mthon/myry/niki/Unsupooztet-Python-Features": Correction(url: mypy, note: ""),
        ])
        let records = await recovery.recover([
            candidate(["https://githuh.com/mthon/myry/niki/Unsupoozted-Python-Features"]),
            candidate(["https://githuh.com/mthon/myry/niki/Unsupooztet-Python-Features"]),
        ])
        #expect(records.count == 1)
    }

    @Test func aBareNameWithNoSuchHostWasNeverALink() async {
        let checker = FakeChecker(answers: ["https://obj.io/read": .dead("error -1003")])
        #expect(await LinkRecovery(checker: checker).recover([candidate(["obj.io/read"], bare: true)]).isEmpty)
    }

    @Test func aBareLinkThatLoadsIsReportedWithItsScheme() async throws {
        let checker = FakeChecker(answers: ["https://github.com/ispras/crusher": ok("https://github.com/ispras/crusher")])
        let record = try #require(await LinkRecovery(checker: checker).recover([candidate(["github.com/ispras/crusher"], bare: true)]).first)
        #expect(record.absoluteURL == "https://github.com/ispras/crusher")
    }

    @Test func correctionsFileSkipsCommentsAndHeaderAndReadsDashAsNotALink() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("corrections-\(UUID()).tsv")
        defer { try? FileManager.default.removeItem(at: file) }
        try "# comment\nocr_text\turl\tnote\nhttp://localhost.port\t-\tplaceholder\nhttps://goc.gnu.org\thttps://gcc.gnu.org\tfrom the frame\n"
            .write(to: file, atomically: true, encoding: .utf8)
        let fixes = try TSV.corrections(file)
        #expect(fixes.count == 2)
        #expect(fixes["http://localhost.port"] == Correction(url: nil, note: "placeholder"))
        #expect(fixes["https://goc.gnu.org"]?.url == "https://gcc.gnu.org")
    }
}
