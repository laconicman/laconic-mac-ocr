import CoreVideo

/// A tiny grey picture of a frame — enough to tell a slide change from a lecturer shifting in
/// their chair.
enum Thumbnail {
    /// 64×36 grey levels, each the mean of a sparse grid of the cell's pixels. `pixels` must be BGRA.
    static func grey(_ pixels: CVPixelBuffer, width w: Int = 64, height h: Int = 36) -> [Float] {
        CVPixelBufferLockBaseAddress(pixels, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixels, .readOnly) }
        let width = CVPixelBufferGetWidth(pixels), height = CVPixelBufferGetHeight(pixels)
        let rowBytes = CVPixelBufferGetBytesPerRow(pixels)
        guard let base = CVPixelBufferGetBaseAddress(pixels)?.assumingMemoryBound(to: UInt8.self) else {
            return [Float](repeating: 0, count: w * h)
        }
        var out = [Float](repeating: 0, count: w * h)
        for ty in 0..<h {
            for tx in 0..<w {
                var sum = 0, n = 0
                var y = ty * height / h
                while y < (ty + 1) * height / h {
                    var x = tx * width / w
                    while x < (tx + 1) * width / w {
                        let p = base + y * rowBytes + x * 4
                        sum += Int(p[0]) + Int(p[1]) + Int(p[2])
                        n += 3
                        x += 2
                    }
                    y += 2
                }
                out[ty * w + tx] = n > 0 ? Float(sum) / Float(n) : 0
            }
        }
        return out
    }

    /// Mean absolute difference, 0…255.
    static func distance(_ a: [Float], _ b: [Float]) -> Float {
        zip(a, b).reduce(0) { $0 + abs($1.0 - $1.1) } / Float(a.count)
    }
}
