import Testing
@testable import LaconicMacOCRCore

@Suite("LinkFinder")
struct LinkFinderTests {
    func find(_ lines: [String]) -> [LinkCandidate] {
        LinkFinder.candidates(in: TextBlock(source: "s", time: 60, context: "Slide", lines: lines))
    }

    @Test func trimsSentencePunctuation() {
        #expect(find(["См. https://example.org/a)."]).map(\.spellings) == [["https://example.org/a"]])
    }

    @Test func keepsParenthesesThatBelongToTheURL() {
        #expect(find(["https://en.wikipedia.org/wiki/Foo_(bar)"]).first?.spellings == ["https://en.wikipedia.org/wiki/Foo_(bar)"])
    }

    @Test func rejoinsAURLWrappedOntoTheNextLine() throws {
        let found = try #require(find([
            "CVE-2020-16898: https://blog.example.com/exploring-the-exploitability-",
            "of-bad-neighbor-the-recent-icmpv6-vulnerability/",
        ]).first)
        #expect(found.spellings == [
            "https://blog.example.com/exploring-the-exploitability-of-bad-neighbor-the-recent-icmpv6-vulnerability/",
            "https://blog.example.com/exploring-the-exploitability-",
        ])
        #expect(found.ocrText == found.spellings[0])
    }

    @Test func doesNotRejoinOntoProse() {
        #expect(find(["https://habr.com/ru/company/dsec/blog/468691/", "Описание проблем"]).first?.spellings
                == ["https://habr.com/ru/company/dsec/blog/468691/"])
    }

    @Test func findsABareDomain() throws {
        let found = try #require(find(["Репозиторий: github.com/ispras/crusher"]).first)
        #expect(found.isBare)
        #expect(found.spellings == ["github.com/ispras/crusher"])
    }

    @Test func codeIsNotALink() {
        #expect(find(["p.next = obj.io_read(x);", "a.io"]).isEmpty)
    }
}
