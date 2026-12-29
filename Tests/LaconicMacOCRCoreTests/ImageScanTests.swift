import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import LaconicMacOCRCore

/// The `image` command's pieces: decode with orientation, region
/// remapping, --find filtering, --boxes math and the JSON record.
@Suite("ImageScan")
struct ImageScanTests {
    let recognizer = TextRecognizer(languages: ["en-US"], keepsVerticalText: true)

    /// "x,y,w,h" integers — the exact --boxes math, no Vision involved.
    @Test func boxPixelsDivideWholeImagePixelsByScale() {
        let line = Line(text: "t", confidence: 1, box: [0.1, 0.2, 0.3, 0.4])
        let b = ImageScan.boxPixels(line, imageWidth: 1206, imageHeight: 2622, scale: 1)
        #expect(b.x == 121 && b.y == 524 && b.width == 362 && b.height == 1049)
        let points = ImageScan.boxPixels(line, imageWidth: 1206, imageHeight: 2622, scale: 3)
        #expect(points.x == 40 && points.y == 175 && points.width == 121 && points.height == 350)
    }

    /// A region narrows what gets read; the reported box still covers
    /// the whole image — the right half's text must land at x ≥ 0.5.
    @Test func regionKeepsBoxesInWholeImageCoordinates() throws {
        let image = Self.twoColumnImage()
        let right = try #require(
            try ImageScan.lines(in: image, recognizer: recognizer,
                                region: CGRect(x: 0.5, y: 0, width: 0.5, height: 1))
                .first { $0.text.contains("RIGHT") })
        #expect(right.box[0] >= 0.5)
        let all = try ImageScan.lines(in: image, recognizer: recognizer)
        #expect(all.contains { $0.text.contains("LEFT") })
        #expect(all.contains { $0.text.contains("RIGHT") })
    }

    /// Text drawn in the left and right halves of a 400×400 slide.
    private static func twoColumnImage() -> CGImage {
        let context = CGContext(data: nil, width: 400, height: 400,
                                bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 400, height: 400))
        // textPosition is Quartz bottom-up: y near 200 is the vertical middle.
        TestMedia.draw("LEFT-NAV", points: 36, at: CGPoint(x: 30, y: 200), in: context)
        TestMedia.draw("RIGHT-PANEL", points: 36, at: CGPoint(x: 250, y: 200), in: context)
        return context.makeImage()!
    }

    @Test func badRegionsAreRefused() {
        let image = TestMedia.slide([("Hi", 30)])
        #expect(throws: ImageScanError.self) {
            _ = try ImageScan.pixelRect(region: CGRect(x: 0.5, y: 0, width: 0.6, height: 1),
                                        in: image)
        }
        #expect(throws: ImageScanError.self) {
            _ = try ImageScan.pixelRect(region: CGRect(x: 0, y: 0, width: 0, height: 1),
                                        in: image)
        }
    }

    /// --find reports the matched range's own box: two words on one
    /// line each get a box that excludes the other, inside the line's.
    @Test func findBoxesEachMatchOnTheLine() throws {
        let image = Self.wordsImage("Retry Dismiss")
        let lines = try ImageScan.lines(in: image, recognizer: recognizer)
        let line = try #require(lines.first { $0.text.contains("Retry") })
        let retry = try #require(
            try ImageScan.matches(in: image, recognizer: recognizer,
                                  find: "retry").first)   // case-insensitive
        let dismiss = try #require(
            try ImageScan.matches(in: image, recognizer: recognizer,
                                  find: "Dismiss").first)
        // Each match box sits inside the line's box and is narrower.
        #expect(retry.box[2] < line.box[2])
        #expect(retry.box[0] >= line.box[0] - 0.01)
        #expect(retry.box[0] + retry.box[2]
                <= line.box[0] + line.box[2] + 0.01)
        // Dismiss's box starts after Retry's ends — they exclude.
        #expect(dismiss.box[0] > retry.box[0] + retry.box[2] - 0.02)
        // The text column stays the full line.
        #expect(retry.text == line.text)
        #expect(try ImageScan.matches(in: image, recognizer: recognizer,
                                      find: "ABSENT").isEmpty)
    }

    /// One row per occurrence — "Retry Retry" yields two boxes,
    /// disjoint and left to right.
    @Test func findEmitsOneRowPerOccurrence() throws {
        let image = Self.wordsImage("Retry Retry")
        let hits = try ImageScan.matches(in: image, recognizer: recognizer,
                                         find: "Retry")
        #expect(hits.count == 2)
        #expect(hits[0].box[0] + hits[0].box[2]
                <= hits[1].box[0] + 0.02)
    }

    /// One line of words centred in a 800×240 image.
    private static func wordsImage(_ text: String) -> CGImage {
        let context = CGContext(data: nil, width: 800, height: 240,
                                bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 800, height: 240))
        // textPosition is Quartz bottom-up: y 120 is the vertical middle.
        TestMedia.draw(text, points: 64, at: CGPoint(x: 60, y: 120), in: context)
        return context.makeImage()!
    }

    /// EXIF orientation 6 on a 4×2 stored image decodes to 2×4 with the
    /// left (red) edge on top — the transform is applied, not just stored.
    @Test func decodeAppliesExifOrientation() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("orient-\(UUID()).jpg")
        defer { try? FileManager.default.removeItem(at: url) }
        let stored = Self.redBlueImage(width: 4, height: 2)
        try Self.writeJPEG(stored, to: url, orientation: 6)

        let decoded = try ImageScan.decode(at: url)
        #expect(decoded.width == 2 && decoded.height == 4)
        #expect(Self.isRedish(Self.pixel(decoded, x: 0, y: 0)))
        #expect(Self.isRedish(Self.pixel(decoded, x: 1, y: 0)))
    }

    /// An unrotated file comes back at its stored size.
    @Test func decodeLeavesNormalImagesAlone() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("plain-\(UUID()).png")
        defer { try? FileManager.default.removeItem(at: url) }
        try Self.writePNG(TestMedia.slide([("Plain", 40)]), to: url)
        let decoded = try ImageScan.decode(at: url)
        #expect(decoded.width == Int(TestMedia.size.width)
                && decoded.height == Int(TestMedia.size.height))
    }

    @Test func unreadableFilesThrow() {
        #expect(throws: ImageScanError.self) {
            _ = try ImageScan.decode(at: URL(fileURLWithPath: "/nonexistent/none.png"))
        }
    }

    /// The --json record round-trips through Codable.
    @Test func imageLinesJSONRoundTrips() throws {
        let record = ImageLines(image: "shot.png", width: 1206, height: 2622,
                                lines: [Line(text: "Connect", confidence: 1,
                                             box: [0.1, 0.2, 0.3, 0.4])])
        let data = try record.jsonData()
        #expect(String(decoding: data, as: UTF8.self).contains("\"schema\" : 1"))
        let back = try JSONDecoder().decode(ImageLines.self, from: data)
        #expect(back == record)
    }

    // MARK: - fixtures

    /// 4×2 (or w×h): left half red, right half blue, both rows identical.
    private static func redBlueImage(width: Int, height: Int) -> CGImage {
        let context = CGContext(data: nil, width: width, height: height,
                                bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width / 2, height: height))
        context.setFillColor(CGColor(red: 0, green: 0, blue: 1, alpha: 1))
        context.fill(CGRect(x: width / 2, y: 0, width: width - width / 2, height: height))
        return context.makeImage()!
    }

    private static func writeJPEG(_ image: CGImage, to url: URL, orientation: Int) throws {
        let dest = try #require(CGImageDestinationCreateWithURL(
            url as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, image,
            [kCGImagePropertyOrientation: orientation] as CFDictionary)
        try #require(CGImageDestinationFinalize(dest))
    }

    private static func writePNG(_ image: CGImage, to url: URL) throws {
        let dest = try #require(CGImageDestinationCreateWithURL(
            url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, image, nil)
        try #require(CGImageDestinationFinalize(dest))
    }

    /// The colour of one pixel — crop 1×1 and read it back.
    private static func pixel(_ image: CGImage, x: Int, y: Int) -> (r: Int, g: Int, b: Int) {
        var rgba = [UInt8](repeating: 0, count: 4)
        let context = CGContext(data: &rgba, width: 1, height: 1,
                                bitsPerComponent: 8, bytesPerRow: 4,
                                space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        if let one = image.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)) {
            context.draw(one, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        return (Int(rgba[0]), Int(rgba[1]), Int(rgba[2]))
    }

    private static func isRedish(_ p: (r: Int, g: Int, b: Int)) -> Bool {
        p.r > 150 && p.r - p.g > 60 && p.r - p.b > 60
    }
}
