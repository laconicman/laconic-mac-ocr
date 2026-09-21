/// A place in recognised text that looks like a link, and the spellings worth trying.
public struct LinkCandidate: Sendable, Equatable {
    public let source: String
    /// Seconds into the video; nil for plain text.
    public let time: Double?
    /// The slide's title, or the file's name.
    public let context: String
    /// What OCR read — rejoined, if the link wrapped onto a second line.
    public let ocrText: String
    /// No scheme was written: `github.com/…`.
    public let isBare: Bool
    /// Best guess first: a rejoined spelling before the as-read one.
    public let spellings: [String]

    public init(source: String, time: Double?, context: String, ocrText: String, isBare: Bool, spellings: [String]) {
        self.source = source
        self.time = time
        self.context = context
        self.ocrText = ocrText
        self.isBare = isBare
        self.spellings = spellings
    }
}
