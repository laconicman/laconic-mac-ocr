import Foundation

/// Checks whether a link works. The seam that lets tests run without a network.
public protocol LinkChecking: Sendable {
    func check(_ url: URL) async -> LinkOutcome
}

/// Checks links with a GET that stops at the headers — a linked PDF or video is not downloaded.
/// Remembers answers, and pauses between requests to be polite.
public actor HTTPLinkChecker: LinkChecking {
    private let session: URLSession
    private let pause: Duration
    private var answers: [URL: LinkOutcome] = [:]

    public init(timeout: TimeInterval = 20, pause: Duration = .milliseconds(300)) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = timeout
        configuration.httpAdditionalHeaders = [
            // Some sites answer a non-browser client with 403 whatever the page.
            "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36",
            "Accept-Language": "ru,en;q=0.8",
        ]
        session = URLSession(configuration: configuration)
        self.pause = pause
    }

    public func check(_ url: URL) async -> LinkOutcome {
        if let known = answers[url] { return known }
        let outcome: LinkOutcome
        do {
            let (_, response) = try await session.bytes(from: url)
            if let http = response as? HTTPURLResponse {
                outcome = .classify(requested: url, status: http.statusCode, final: http.url ?? url)
            } else {
                outcome = .dead("not HTTP")
            }
        } catch let error as URLError {
            outcome = .classify(error)
        } catch {
            outcome = .dead("error")
        }
        answers[url] = outcome
        try? await Task.sleep(for: pause)
        return outcome
    }
}
