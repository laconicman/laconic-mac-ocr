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

    /// A sign-in page says nothing about the page that redirected to it. Measured: gitlab.ispras.ru
    /// sends a *misspelt* project path to `/users/sign_in` (200), while the real, private project
    /// answers a plain 404.
    public static func isSignIn(_ url: URL) -> Bool {
        url.path.range(of: #"(?i)/(users/)?(sign_?in|log_?in|auth(orize)?)(/|$)"#, options: .regularExpression) != nil
    }
}
