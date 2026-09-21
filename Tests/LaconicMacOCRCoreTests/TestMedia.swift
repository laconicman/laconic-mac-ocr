import AVFoundation
import CoreGraphics
import CoreText
import Foundation

/// Slides and videos made on the spot, so the tests carry no one's content and no binary fixtures.
enum TestMedia {
    static let size = CGSize(width: 1280, height: 720)

    /// A white slide: `lines` top-down at the given point sizes, and optionally a band of vertical
    /// text along the right edge, like the FSTEC lectures' «Институт системного программирования РАН».
    static func slide(_ lines: [(String, CGFloat)], verticalBand: String? = nil, size: CGSize = size) -> CGImage {
        let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
                                bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(origin: .zero, size: size))
        var y = size.height - size.height / 8
        for (text, points) in lines {
            draw(text, points: points, at: CGPoint(x: size.width / 20, y: y), in: context)
            y -= points * 1.9
        }
        if let verticalBand {
            context.saveGState()
            context.translateBy(x: size.width - size.width / 40, y: size.height / 12)
            context.rotate(by: .pi / 2)
            draw(verticalBand, points: size.height / 30, at: .zero, in: context)
            context.restoreGState()
        }
        return context.makeImage()!
    }

    static func draw(_ text: String, points: CGFloat, at point: CGPoint, in context: CGContext) {
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Helvetica" as CFString, points, nil),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(red: 0.1, green: 0.1, blue: 0.2, alpha: 1),
        ]
        context.textPosition = point
        CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes)), context)
    }

    /// An H.264 video showing each image for `seconds`, at `fps` frames per second.
    static func video(of images: [CGImage], seconds: Int, fps: Int32 = 5, to url: URL) async throws {
        let width = images[0].width, height = images[0].height
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height,
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
        var frame: Int64 = 0
        for image in images {
            let pixels = try pixelBuffer(image)
            for _ in 0..<(seconds * Int(fps)) {
                while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
                adaptor.append(pixels, withPresentationTime: CMTime(value: frame, timescale: fps))
                frame += 1
            }
        }
        input.markAsFinished()
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            writer.finishWriting { done.resume() }
        }
        if writer.status != .completed { throw writer.error ?? CocoaError(.fileWriteUnknown) }
    }

    static func pixelBuffer(_ image: CGImage) throws -> CVPixelBuffer {
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(kCFAllocatorDefault, image.width, image.height, kCVPixelFormatType_32BGRA,
                            [kCVPixelBufferCGImageCompatibilityKey: true,
                             kCVPixelBufferCGBitmapContextCompatibilityKey: true] as CFDictionary, &buffer)
        guard let buffer else { throw CocoaError(.featureUnsupported) }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: image.width, height: image.height,
                                bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        context?.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return buffer
    }
}
