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
