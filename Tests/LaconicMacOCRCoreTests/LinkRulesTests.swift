import Foundation
import Testing
@testable import LaconicMacOCRCore

@Suite("Link rules")
struct LinkRulesTests {
    let issues = URL(string: "https://gitlab.ispras.ru/svace/svace-supp0rt/-/issues")!
    let signIn = URL(string: "https://gitlab.ispras.ru/users/sign_in")!

    @Test func aSignInPageIsNotThePage() {
        #expect(LinkOutcome.classify(requested: issues, status: 200, final: signIn) == .auth(signIn))
    }

    @Test func aTrailingSlashRedirectIsTheSamePage() {
        let asked = URL(string: "https://h0mbre.github.io/RyzenMaster_CVE")!
        let final = URL(string: "https://h0mbre.github.io/RyzenMaster_CVE/")!
        #expect(LinkOutcome.classify(requested: asked, status: 200, final: final) == .ok(status: 200, final: final))
        #expect(LinkRules.samePage(asked, final))
    }

    @Test func samePageIgnoresWWWButNotThePath() {
        #expect(LinkRules.samePage(URL(string: "https://www.example.org/a")!, URL(string: "https://example.org/a")!))
        #expect(!LinkRules.samePage(URL(string: "https://example.org/a")!, URL(string: "https://example.org/")!))
    }

    @Test(arguments: ["/users/sign_in", "/login", "/accounts/login/", "/oauth/authorize"])
    func recognisesSignInPaths(_ path: String) {
        #expect(LinkRules.isSignIn(URL(string: "https://example.org" + path)!))
    }

    @Test func aPathThatMerelyMentionsLoginIsNotSignIn() {
        #expect(!LinkRules.isSignIn(URL(string: "https://example.org/blog/login-tips")!))
    }

    @Test func aRedirectThatDropsTheSlugIsMoved() {
        let article = URL(string: "https://blog.zecops.com/vulnerabilities/exploring-the-exploitability-of-bad-neighbor-cve-2020-16898/")!
        let category = URL(string: "https://jamf.com/blog/category/jamf-threat-labs")!
        #expect(LinkOutcome.classify(requested: article, status: 200, final: category) == .moved(category))
    }

    @Test func aRedirectThatKeepsTheIdIsThePage() {
        let old = URL(string: "https://habr.com/ru/company/dsec/blog/468691/")!
        let new = URL(string: "https://habr.com/ru/companies/dsec/articles/468691")!
        #expect(LinkOutcome.classify(requested: old, status: 200, final: new) == .ok(status: 200, final: new))
    }

    @Test func aShortenerMayRenameFreely() {
        let short = URL(string: "https://bit.ly/3ARSuTJ")!
        let target = URL(string: "https://example.org/some-long-article-slug")!
        #expect(LinkOutcome.classify(requested: short, status: 200, final: target) == .ok(status: 200, final: target))
    }

    @Test func refusalsAndMisses() {
        #expect(LinkOutcome.classify(requested: issues, status: 403, final: issues) == .blocked(403))
        #expect(LinkOutcome.classify(requested: issues, status: 503, final: issues) == .blocked(503))
        #expect(LinkOutcome.classify(requested: issues, status: 404, final: issues) == .broken(404))
    }

    @Test func repairsSwapOneConfusableCharacterLikeliestFirst() {
        let variants = LinkRepair.variants(of: "https://hOmbre.github.io/RyzenMaster_CVE")
        #expect(variants.first == "https://h0mbre.github.io/RyzenMaster_CVE")
        #expect(variants.allSatisfy { $0.hasPrefix("https://") })
        #expect(LinkRepair.variants(of: "https://l1l1l1l1l1l1l1l1.org/l1l1l1l1", limit: 5).count == 5)
    }
}
