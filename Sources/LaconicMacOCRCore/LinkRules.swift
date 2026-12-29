import Foundation

/// What counts as the same page, and what counts as a sign-in wall.
public enum LinkRules {
    /// The spelling with `https://` added to a bare `name.tld/…`, character for character otherwise.
    /// Repairs are built from this, never from `URL.absoluteString`, so a normalisation there
    /// (a lower-cased host) can't erase the very character OCR got wrong: `hOmbre` → `h0mbre`.
    public static func withScheme(_ spelling: String) -> String {
        spelling.lowercased().hasPrefix("http") ? spelling : "https://" + spelling
    }

    public static func absolute(_ spelling: String) -> URL? { URL(string: withScheme(spelling)) }

    /// Same host (ignoring `www.`) and path (ignoring a trailing slash). A repair must load *this*
    /// page — being redirected somewhere that loads proves nothing.
    public static func samePage(_ a: URL, _ b: URL) -> Bool {
        func key(_ url: URL) -> String {
            var host = (url.host ?? "").lowercased()
            if host.hasPrefix("www.") { host.removeFirst(4) }
            var path = url.path
            while path.hasSuffix("/") { path.removeLast() }
            return host + path
        }
        return key(a) == key(b)
    }

    /// The part of a URL that names its content: its last path segment, when that is a slug
    /// (eight or more characters with a hyphen or underscore) or a number of five or more digits.
    /// Nil for anything shorter or plainer — `bit.ly/3ARSuTJ`, `github.com/ispras/crusher` — which
    /// a redirect may legitimately rename.
    public static func identity(of url: URL) -> String? {
        guard let last = url.pathComponents.last(where: { $0 != "/" }) else { return nil }
        let token = (last.removingPercentEncoding ?? last).lowercased()
        let slug = token.count >= 8 && (token.contains("-") || token.contains("_"))
        let number = token.count >= 5 && token.allSatisfy(\.isNumber)
        return slug || number ? token : nil
    }

    /// A redirect that drops the link's identity lands on an index, not on the page. Measured:
    /// a ZecOps article now answers with Jamf's blog category page, a SpecterOps post with the
    /// blog's front page — both 200. Habr's move to `/companies/…/articles/468691` keeps its id.
    public static func lostIdentity(_ requested: URL, _ final: URL) -> Bool {
        guard let id = identity(of: requested) else { return false }
        let landed = (final.absoluteString.removingPercentEncoding ?? final.absoluteString).lowercased()
        return !landed.contains(id)
    }

    /// A sign-in page says nothing about the page that redirected to it. Measured: gitlab.ispras.ru
    /// sends a *misspelt* project path to `/users/sign_in` (200), while the real project,
    /// whose issue tracker is closed, answers a plain 404.
    public static func isSignIn(_ url: URL) -> Bool {
        url.path.range(of: #"(?i)/(users/)?(sign_?in|log_?in|auth(orize)?)(/|$)"#, options: .regularExpression) != nil
    }
}
