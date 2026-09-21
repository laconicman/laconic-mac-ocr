import CoreVideo
import Vision

/// Where a frame has text, and how much the picture changed there.
///
/// The whole-frame grey difference cannot see one slide replace another on the same template:
/// the background is identical and the changed strokes are a few percent of the frame. Measured
/// on a synthetic deck, such a change scored about 1 — below a lecturer shifting in their seat.
/// Inside the text regions the same change scores 6.6–8.7, against 0.2 for a still frame. Text
/// regions come from Vision's text-rectangle detection, which finds text without reading it,
/// cheaply enough to run on every sample.
/// Docs: https://developer.apple.com/documentation/vision/vndetecttextrectanglesrequest
enum TextLayout {
    static let columns = 32, rows = 18

    /// The grid cells, 32×18 counted from the top left, that any detected text overlaps. Vertical
    /// text is left out, as the recogniser leaves it out.
    static func cells(in pixels: CVPixelBuffer) -> Set<Int> {
        let request = VNDetectTextRectanglesRequest()
        guard (try? VNImageRequestHandler(cvPixelBuffer: pixels).perform([request])) != nil else { return [] }
        var cells = Set<Int>()
        for box in (request.results ?? []).map(\.boundingBox) where box.height <= 3 * box.width {
            let x0 = cell(box.minX, columns), x1 = cell(box.maxX, columns)
            let y0 = cell(1 - box.maxY, rows), y1 = cell(1 - box.minY, rows)   // Vision's origin is bottom left
            for y in y0...y1 { for x in x0...x1 { cells.insert(y * columns + x) } }
        }
        return cells
    }

    /// The mean grey change, 0…255, between two 64×36 ``Thumbnail``s over `cells` of this grid
    /// (each cell here is 2×2 of theirs). Pass both frames' cells: text that appeared where there
    /// was none counts too.
    static func change(from a: [Float], to b: [Float], within cells: Set<Int>) -> Float {
        guard !cells.isEmpty else { return 0 }
        var sum: Float = 0
        for c in cells {
            let x = (c % columns) * 2, y = (c / columns) * 2
            for dy in 0..<2 {
                for dx in 0..<2 {
                    let i = (y + dy) * columns * 2 + x + dx
                    sum += abs(a[i] - b[i])
                }
            }
        }
        return sum / Float(cells.count * 4)
    }

    private static func cell(_ v: CGFloat, _ n: Int) -> Int { min(n - 1, max(0, Int(v * CGFloat(n)))) }
}
