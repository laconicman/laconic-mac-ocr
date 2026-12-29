import CoreGraphics
import Foundation
import ImageIO

/// The `image` command's JSON record: one file's recognised lines.
public struct ImageLines: Codable, Sendable, Equatable {
    public static let currentSchema = 1

    public let schema: Int
    /// The path as given on the command line.
    public let image: String
    /// Whole-image pixels, after EXIF orientation is applied.
    public let width: Int
    public let height: Int
    public let lines: [Line]

    public init(image: String, width: Int, height: Int, lines: [Line]) {
        schema = Self.currentSchema
        self.image = image
        self.width = width
        self.height = height
        self.lines = lines
    }

    /// Pretty, key-sorted JSON with unescaped slashes — the same
    /// conventions as `SlideDeck.jsonData`.
    public func jsonData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }

    /// The `--json` payload for a run: one object when a single file
    /// was asked for, an array whenever several were — even if some
    /// failed to decode, so the shape doesn't depend on what read.
    public static func jsonData(records: [ImageLines],
                                fileCount: Int) throws -> Data {
        if fileCount == 1, let record = records.first {
            return try record.jsonData()
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys,
                                    .withoutEscapingSlashes]
        return try encoder.encode(records)
    }
}

/// Reading text out of a still image: decode with orientation applied,
/// recognise the whole frame or a region, and keep every box in
/// whole-image coordinates — a region narrows what gets read, never
/// what gets reported.
public enum ImageScan {
    /// Decode `url` at full size with its EXIF orientation applied —
    /// a screenshot stored rotated must not come back sideways.
    public static func decode(at url: URL) throws -> CGImage {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            throw ImageScanError.unreadable(url)
        }
        // The primary image — a multi-image file's star frame, not
        // necessarily index 0.
        let index = CGImageSourceGetPrimaryImageIndex(source)
        let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
        let storedWidth = properties?[kCGImagePropertyPixelWidth] as? Int ?? 0
        let storedHeight = properties?[kCGImagePropertyPixelHeight] as? Int ?? 0
        // The thumbnail path applies the orientation transform; capping at the
        // stored long side keeps the result at full resolution.
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(storedWidth, storedHeight, 1),
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary) else {
            throw ImageScanError.unreadable(url)
        }
        return image
    }

    /// `region` is x, y, width, height as fractions of the image (0…1),
    /// origin top-left — `Line.box`'s convention. Returns the pixel rect
    /// to hand the recogniser; `CGImage.cropping` shares the origin.
    public static func pixelRect(region: CGRect, in image: CGImage) throws -> CGRect {
        let epsilon = 0.000001
        guard region.origin.x >= 0, region.origin.y >= 0,
              region.width > 0, region.height > 0,
              region.maxX <= 1 + epsilon, region.maxY <= 1 + epsilon else {
            throw ImageScanError.badRegion
        }
        let rect = CGRect(
            x: (region.origin.x * CGFloat(image.width)).rounded(),
            y: (region.origin.y * CGFloat(image.height)).rounded(),
            width: (region.width * CGFloat(image.width)).rounded(),
            height: (region.height * CGFloat(image.height)).rounded())
        return rect.intersection(CGRect(x: 0, y: 0,
                                        width: image.width, height: image.height))
    }

    /// Lines recognised inside `region` (fractions of the image, top-left
    /// origin), each box mapped back into whole-image coordinates.
    public static func lines(in image: CGImage, recognizer: TextRecognizer,
                             region: CGRect? = nil) throws -> [Line] {
        let (target, region) = try cropped(image, region: region)
        let lines = try recognizer.lines(in: target)
        guard let region else { return lines }
        return lines.map {
            Line(text: $0.text, confidence: $0.confidence,
                 box: remap($0.box, region: region))
        }
    }

    /// `find` occurrences as lines — one per occurrence, each box the
    /// word or words containing the match — inside `region`, remapped
    /// like `lines`.
    public static func matches(in image: CGImage, recognizer: TextRecognizer,
                               region: CGRect? = nil, find: String) throws -> [Line] {
        let (target, region) = try cropped(image, region: region)
        let matches = try recognizer.matches(in: target, find: find)
        guard let region else { return matches }
        return matches.map {
            Line(text: $0.text, confidence: $0.confidence,
                 box: remap($0.box, region: region))
        }
    }

    /// The image to recognise and the region its boxes remap through —
    /// a nil region recognises the whole image.
    private static func cropped(_ image: CGImage,
                                region: CGRect?) throws -> (CGImage, CGRect?) {
        guard let region else { return (image, nil) }
        let rect = try pixelRect(region: region, in: image)
        guard !rect.isEmpty, let crop = image.cropping(to: rect) else {
            throw ImageScanError.badRegion
        }
        return (crop, region)
    }

    /// A crop-normalised box back into whole-image fractions.
    private static func remap(_ box: [Double], region: CGRect) -> [Double] {
        [
            region.origin.x + box[0] * region.width,
            region.origin.y + box[1] * region.height,
            box[2] * region.width,
            box[3] * region.height,
        ]
    }

    /// `x,y,w,h` integers for `--boxes`: the line's box in whole-image
    /// pixels divided by `scale` — 3 on a 3× screenshot gives the points
    /// a tap needs.
    public static func boxPixels(_ line: Line, imageWidth: Int, imageHeight: Int,
                                 scale: Double) -> (x: Int, y: Int, width: Int, height: Int) {
        (
            Int((line.box[0] * Double(imageWidth) / scale).rounded()),
            Int((line.box[1] * Double(imageHeight) / scale).rounded()),
            Int((line.box[2] * Double(imageWidth) / scale).rounded()),
            Int((line.box[3] * Double(imageHeight) / scale).rounded())
        )
    }
}

public enum ImageScanError: Error, CustomStringConvertible {
    case unreadable(URL)
    case badRegion

    public var description: String {
        switch self {
        case .unreadable(let url): "cannot decode image \(url.path)"
        case .badRegion: "region must be x,y,width,height as fractions of the image (0…1), positive size"
        }
    }
}
