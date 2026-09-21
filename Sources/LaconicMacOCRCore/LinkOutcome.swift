import Foundation

/// What checking a link found.
public enum LinkOutcome: Sendable, Equatable {
    /// 2xx, after redirects, on `final`.
    case ok(status: Int, final: URL)
    /// 401, 403, 429, 451, 5xx: the page probably exists; the server won't say.
    case blocked(Int)
    /// Redirected to a sign-in page, which says nothing either way.
    case auth(URL)
    /// Redirected to a page that no longer carries the link's slug or id — an index, a category
    /// page: the content has moved or gone. Try an archive.
    case moved(URL)
    /// 404, 410 and other 4xx.
    case broken(Int)
    /// A certificate problem: the site exists.
    case tls(String)
    /// No such host, refused, timed out.
    case dead(String)

    public var works: Bool { if case .ok = self { true } else { false } }

    /// Only a clear miss is worth retrying with OCR repairs; a refusal is not.
    var worthRepairing: Bool {
        switch self {
        case .broken(let status): status == 404 || status == 410
        case .dead: true
        default: false
        }
    }

    public var finalURL: URL? { if case .ok(_, let final) = self { final } else { nil } }

    /// HTTP status, or what went wrong.
    public var status: String {
        switch self {
        case .ok(let status, _), .blocked(let status), .broken(let status): String(status)
        case .auth(let url): "→ " + url.path
        case .moved(let url): "→ " + url.absoluteString
        case .tls(let reason), .dead(let reason): reason
        }
    }

    public var state: String {
        switch self {
        case .ok: "ok"
        case .blocked: "blocked"
        case .auth: "auth"
        case .moved: "moved"
        case .broken: "broken"
        case .tls: "tls"
        case .dead: "dead"
        }
    }

    /// What an HTTP answer means for the URL that was asked for.
    public static func classify(requested: URL, status: Int, final: URL) -> LinkOutcome {
        switch status {
        case 200..<300 where !LinkRules.samePage(requested, final) && LinkRules.isSignIn(final): .auth(final)
        case 200..<300 where !LinkRules.samePage(requested, final) && LinkRules.lostIdentity(requested, final): .moved(final)
        case 200..<300: .ok(status: status, final: final)
        case 401, 403, 429, 451, 500..<600: .blocked(status)
        default: .broken(status)
        }
    }

    public static func classify(_ error: URLError) -> LinkOutcome {
        switch error.code {
        case .serverCertificateUntrusted, .serverCertificateHasBadDate, .serverCertificateHasUnknownRoot,
             .serverCertificateNotYetValid, .secureConnectionFailed:
            .tls("tls: \(error.code.rawValue)")
        default:
            .dead("error \(error.code.rawValue)")
        }
    }
}
