import AVFoundation
import AppKit

/// One frame of a video as an image — to look at a slide before correcting what OCR read.
public enum FrameGrabber {
    /// The frame shown at `seconds`, exactly: no snapping to a nearby keyframe.
    public static func image(from video: URL, at seconds: Double) async throws -> CGImage {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: video))
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        return try await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 600)).image
    }

    public static func png(_ image: CGImage) -> Data? {
        NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    }
}
