import AVFoundation
import CoreImage

/// Reads the slides of a video as text.
///
/// 1. Decode the video sequentially (`AVAssetReader` — no ffmpeg) and keep one frame every ``step``
///    seconds.
/// 2. Compare each kept frame with the previous one on a 64×36 grey thumbnail. A mean absolute
///    difference above ``threshold`` starts a new stretch: a cut to or from a slide. A lecturer
///    moving scores less. On a 12-minute FSTEC lecture the differences were bimodal: 273 of 365
///    samples under 4, 77 over 20.
/// 3. Within a stretch, measure the change inside the text regions (``TextLayout``). That is where
///    one slide replacing another on the same template shows — the whole-frame difference misses
///    it. Above ``textThreshold``, read the frames before and after: a new title or mostly
///    different words split the stretch there. The trigger alone decides nothing, because a
///    lecturer in picture-in-picture moves across the blurred copy of the slide behind them and
///    scores as high as a real change (3–8 on the FSTEC lectures); it only costs two reads.
/// 4. Read the *last* frame of every stretch of two or more samples. A slide that builds up bullet
///    by bullet shows the most at its end; a one-sample stretch is usually a fade.
/// 5. Drop stretches with almost no text — the lecturer, a title card's logo.
/// 6. Merge neighbouring stretches that show the same text (see ``SlideMerging``).
public struct SlideExtractor: Sendable {
    public let recognizer: TextRecognizer
    /// Seconds between sampled frames.
    public let step: Double
    /// Mean absolute grey difference over the whole frame, 0…255, that starts a new stretch.
    public let threshold: Float
    /// Mean absolute grey difference inside the text, 0…255, that makes the extractor compare words.
    public let textThreshold: Float
    /// A stretch with fewer recognised characters is not a slide.
    public let minCharacters: Int

    public init(recognizer: TextRecognizer = TextRecognizer(), step: Double = 2, threshold: Float = 6,
                textThreshold: Float = 2, minCharacters: Int = 25) {
        self.recognizer = recognizer
        self.step = step
        self.threshold = threshold
        self.textThreshold = textThreshold
        self.minCharacters = minCharacters
    }

    /// - Parameter trace: receives a line per sample (its whole-frame and in-text differences), per
    ///   word comparison and per stretch — the view to calibrate the thresholds with.
    public func extract(from video: URL, trace: (@Sendable (String) -> Void)? = nil) async throws -> SlideDeck {
        let asset = AVURLAsset(url: video)
        let duration = try await asset.load(.duration).seconds
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw SlideExtractorError.noVideoTrack(video)
        }
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        ])
        output.alwaysCopiesSampleData = false
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? SlideExtractorError.unreadable(video) }

        let context = CIContext()
        var slides: [Slide] = []
        var stretch = Stretch()
        var previous: (thumbnail: [Float], layout: Set<Int>)?
        var lastRead: (t: Double, lines: [Line])?       // runs of comparisons re-read the same frame
        var next = step / 2

        func lines(at t: Double, of image: CGImage) throws -> [Line] {
            if let lastRead, lastRead.t == t { return lastRead.lines }
            let read = try recognizer.lines(in: image)
            lastRead = (t, read)
            return read
        }

        while let sample = output.copyNextSampleBuffer() {
            let t = CMSampleBufferGetPresentationTimeStamp(sample).seconds
            guard t >= next, let pixels = CMSampleBufferGetImageBuffer(sample) else { continue }
            next += step
            let size = CGRect(x: 0, y: 0, width: CVPixelBufferGetWidth(pixels), height: CVPixelBufferGetHeight(pixels))
            guard let image = context.createCGImage(CIImage(cvPixelBuffer: pixels), from: size) else { continue }
            let thumbnail = Thumbnail.grey(pixels)
            let layout = TextLayout.cells(in: pixels)
            let d = previous.map { Thumbnail.distance($0.thumbnail, thumbnail) } ?? .infinity
            let inText = previous.map { TextLayout.change(from: $0.thumbnail, to: thumbnail, within: $0.layout.union(layout)) } ?? 0
            trace?("\(Timecode.string(t))  d=\(d.isFinite ? String(format: "%.2f", d) : "∞")  text=\(String(format: "%.2f", inText))")

            if d > threshold {
                if let before = stretch.image, let slide = keep(stretch, lines: try lines(at: stretch.last, of: before), trace: trace) {
                    slides.append(slide)
                }
                stretch = Stretch(start: t)
            } else if inText > textThreshold, let before = stretch.image {
                let old = try lines(at: stretch.last, of: before)
                if textChanged(old, try lines(at: t, of: image)) {
                    trace?("  the text changed: a new slide")
                    if let slide = keep(stretch, lines: old, trace: trace) { slides.append(slide) }
                    stretch = Stretch(start: t)
                } else {
                    trace?("  the same text")
                }
            }
            stretch.add(t, image)
            previous = (thumbnail, layout)
        }
        if reader.status == .failed { throw reader.error ?? SlideExtractorError.unreadable(video) }
        if let image = stretch.image, let slide = keep(stretch, lines: try lines(at: stretch.last, of: image), trace: trace) {
            slides.append(slide)
        }

        return SlideDeck(video: video.lastPathComponent, duration: duration, step: step, threshold: threshold,
                         textThreshold: textThreshold, slides: SlideMerging.mergeRepeats(slides))
    }

    /// The samples since the last change: when it started, and the latest frame.
    struct Stretch {
        var start = 0.0
        var last = 0.0
        var count = 0
        var image: CGImage?

        init(start: Double = 0) { self.start = start }

        mutating func add(_ t: Double, _ frame: CGImage) {
            last = t
            count += 1
            image = frame
        }
    }

    /// The stretch as a slide, if it lasted two samples and has enough text.
    func keep(_ stretch: Stretch, lines: [Line], trace: (@Sendable (String) -> Void)?) -> Slide? {
        guard stretch.count >= 2 else { return nil }
        let slide = Slide(start: stretch.start, end: stretch.last, frame: stretch.last, lines: lines)
        trace?("  stretch \(Timecode.string(stretch.start))–\(Timecode.string(stretch.last)): "
               + "\(slide.characterCount) chars  \(slide.title.prefix(60))")
        return slide.characterCount >= minCharacters ? slide : nil
    }

    /// A new title, or mostly different words. A build-up keeps both: it adds lines. When in doubt
    /// this says "changed" — a needless split is merged back by ``SlideMerging``; a missed one
    /// loses a slide.
    func textChanged(_ a: [Line], _ b: [Line]) -> Bool {
        let before = Slide(start: 0, end: 0, frame: 0, lines: a), after = Slide(start: 0, end: 0, frame: 0, lines: b)
        if SlideMarkdown.key(before) != SlideMarkdown.key(after) { return true }
        let wa = before.words, wb = after.words
        if wa.isEmpty || wb.isEmpty { return wa.isEmpty != wb.isEmpty }
        return Double(wa.intersection(wb).count) / Double(min(wa.count, wb.count)) < 0.5
    }
}

public enum SlideExtractorError: Error, CustomStringConvertible {
    case noVideoTrack(URL)
    case unreadable(URL)

    public var description: String {
        switch self {
        case .noVideoTrack(let url): "no video track in \(url.path)"
        case .unreadable(let url): "cannot decode \(url.path)"
        }
    }
}
