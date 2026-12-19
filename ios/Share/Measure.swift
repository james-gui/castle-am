import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import os

/// Called off the main thread, within the lifetime of an item provider's file URL.
enum Measure {
    enum Failure: LocalizedError {
        case invalid, image, tooLarge, timedOut

        var errorDescription: String? {
            switch self {
            case .invalid: "Choose a playable video at least a second long."
            case .image: "Choose a readable photo or screenshot."
            case .tooLarge: "Choose a file smaller than 150 MB."
            case .timedOut: "This video took too long to read. Try importing it in Castle AM."
            }
        }
    }

    /// The share card can display a small, in-memory preview. Only stats are Codable.
    struct Sample {
        let stats: ClipStats
        let preview: CGImage
        let duration: Double?
    }

    private static let maxBytes = 150 * 1024 * 1024

    private static func checkFile(_ url: URL, failure: Failure) throws {
        guard url.isFileURL,
              let info = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
              info.isRegularFile == true, let size = info.fileSize, size > 0 else { throw failure }
        guard size <= maxBytes else { throw Failure.tooLarge }
    }

    static func image(at url: URL) throws -> ClipStats {
        try sampleImage(at: url).stats
    }

    static func sampleImage(at url: URL) throws -> Sample {
        try checkFile(url, failure: .image)
        return try sampleImage(CGImageSourceCreateWithURL(url as CFURL, nil))
    }

    // Some screenshot providers offer in-memory PNG data only.
    static func sampleImage(data: Data) throws -> Sample {
        guard data.count <= maxBytes else { throw Failure.tooLarge }
        return try sampleImage(CGImageSourceCreateWithData(data as CFData, nil))
    }

    private static func sampleImage(_ source: CGImageSource?) throws -> Sample {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 440
        ]
        guard let source, let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { throw Failure.image }
        var sampler = Sampler()
        try sampler.add(image)
        return Sample(stats: sampler.finish(still: true), preview: image, duration: nil)
    }

    static func movie(at url: URL) throws -> ClipStats {
        try sampleMovie(at: url).stats
    }

    /// Foreground app imports can suspend while AVFoundation decodes each frame.
    static func movieAsync(at url: URL) async throws -> ClipStats {
        try await readMovie(at: url).stats
    }

    /// A share provider deletes its temporary file when its synchronous completion
    /// handler returns. Wait only on that background callback, never the main actor.
    static func sampleMovie(at url: URL) throws -> Sample {
        let result = OSAllocatedUnfairLock<Result<Sample, Error>>(initialState: .failure(Failure.invalid))
        let ready = DispatchSemaphore(value: 0)
        let work = Task.detached(priority: .userInitiated) {
            defer { ready.signal() }
            do {
                let sample = try await readMovie(at: url)
                result.withLock { $0 = .success(sample) }
            } catch {
                result.withLock { $0 = .failure(error) }
            }
        }
        guard ready.wait(timeout: .now() + 25) == .success else {
            work.cancel()
            throw Failure.timedOut
        }
        return try result.withLock { try $0.get() }
    }

    static func readMovie(at url: URL) async throws -> Sample {
        try checkFile(url, failure: .invalid)
        let asset = AVURLAsset(url: url, options: [
            AVURLAssetReferenceRestrictionsKey: AVAssetReferenceRestrictions.forbidAll.rawValue
        ])
        guard let duration = try? await asset.load(.duration).seconds, duration.isFinite, duration >= 0.75
        else { throw Failure.invalid }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 440, height: 440)
        let interval = min(duration, 10) / 15
        generator.requestedTimeToleranceBefore = CMTime(seconds: min(0.08, interval / 3), preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = generator.requestedTimeToleranceBefore
        var preview: CGImage?
        var sampler = Sampler()
        for i in 0..<15 {
            try Task.checkCancellation()
            let time = CMTime(seconds: (Double(i) + 0.5) * interval, preferredTimescale: 600)
            guard let frame = try? await generator.image(at: time).image else { continue }
            if preview == nil || i == 3 { preview = frame }
            try autoreleasepool { try sampler.add(frame) }
        }
        guard let preview, sampler.count >= 2 else { throw Failure.invalid }
        return Sample(stats: sampler.finish(still: false), preview: preview, duration: duration)
    }

    private struct Swatch {
        var count = 0, r = 0, g = 0, b = 0

        // Weight frequent colors toward visible accents so black bars and white
        // subtitles don't dominate. Average the original samples in the winning bin.
        var weight: Double {
            guard count > 0 else { return 0 }
            let high = max(r, g, b)
            let spread = Double(high - min(r, g, b)) / Double(count)
            return Double(high + count) * (spread + 1) * (spread + 1)
        }

        var hex: String { String(format: "#%02X%02X%02X", r / count, g / count, b / count) }
    }

    private struct Sampler {
        private var previous: [UInt8]?
        private var motion = 0, warm = 0, cool = 0
        private var chromaPower = 0, colorSamples = 0
        private var contours = 0, lightContours = 0, nearBlack = 0
        private var contrast = 0, grid = 0.0
        private var horizontal = 0, vertical = 0, detailSamples = 0
        private var colors = [Swatch](repeating: Swatch(), count: 512)
        private(set) var count = 0

        private func pixels(_ image: CGImage, width: Int, height: Int) throws -> [UInt8] {
            var rgba = [UInt8](repeating: 0, count: width * height * 4)
            try rgba.withUnsafeMutableBytes { bytes in
                guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                      let context = CGContext(data: bytes.baseAddress, width: width, height: height,
                          bitsPerComponent: 8, bytesPerRow: width * 4, space: space,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
                else { throw Failure.invalid }
                context.interpolationQuality = .high
                context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            }
            return rgba
        }

        mutating func add(_ image: CGImage) throws {
            // Keep motion on the original coarser grid. This suppresses film grain
            // and small caption changes when estimating pace across adjacent frames.
            let small = try pixels(image, width: 24, height: 32)
            for i in stride(from: 0, to: small.count, by: 4) {
                let r = Int(small[i]), g = Int(small[i + 1]), b = Int(small[i + 2])
                if let previous {
                    motion += abs(r - Int(previous[i])) + abs(g - Int(previous[i + 1])) + abs(b - Int(previous[i + 2]))
                }
                warm += max(0, r - max(g, b))
                cool += max(0, b - r)
            }
            previous = small
            count += 1

            // Analyze detail at a higher resolution, preserving the image aspect ratio.
            let scale = 200.0 / Double(max(image.width, image.height))
            let width = max(5, Int((Double(image.width) * scale).rounded()))
            let height = max(5, Int((Double(image.height) * scale).rounded()))
            let rgba = try pixels(image, width: width, height: height)
            var luma = [Int](repeating: 0, count: width * height)
            for p in luma.indices {
                let i = p * 4
                let r = Int(rgba[i]), g = Int(rgba[i + 1]), b = Int(rgba[i + 2])
                luma[p] = (54 * r + 183 * g + 19 * b) >> 8
                // Focus on the subject. Player chrome, title cards and captions
                // along the margins can overwhelm subtle colors in the artwork.
                guard p >= luma.count / 4, p < luma.count - luma.count / 4 else { continue }
                let spread = max(r, g, b) - min(r, g, b)
                chromaPower += spread * spread * spread
                colorSamples += 1
                let index = ((r >> 5) << 6) | ((g >> 5) << 3) | (b >> 5)
                colors[index].count += 1
                colors[index].r += r
                colors[index].g += g
                colors[index].b += b
            }

            var columns = [Int](repeating: 0, count: width)
            var rows = [Int](repeating: 0, count: height)
            for y in 2..<(height - 2) {
                for x in 2..<(width - 2) {
                    let p = y * width + x
                    if abs(luma[p] - luma[p - 1]) > 35 { columns[x] += 1 }
                    if abs(luma[p] - luma[p - width]) > 35 { rows[y] += 1 }
                    guard y > height / 4, y < height - height / 4,
                          x > width / 12, x < width - width / 12 else { continue }
                    // A fine grid can survive downsampling even as individual
                    // rows disappear. Count sharp, axis-aligned steps both ways.
                    let dx = abs(luma[p + 1] - luma[p - 1])
                    let dy = abs(luma[p + width] - luma[p - width])
                    if dx > 38 && dx > 5 * dy { horizontal += 1 }
                    if dy > 38 && dy > 5 * dx { vertical += 1 }
                    detailSamples += 1
                    if luma[p] < 48 { nearBlack += 1 }
                    let left = luma[p - 2], right = luma[p + 2]
                    let top = luma[p - width * 2], bottom = luma[p + width * 2]
                    // Ink often has dark strokes with a lighter fill on BOTH sides.
                    // A single jump at a lit face or a soft shadow contributes little.
                    let stroke = max(min(left, right), min(top, bottom)) - luma[p]
                    contours += max(0, stroke - 80)
                    let highlight = luma[p] - min(max(left, right), max(top, bottom))
                    lightContours += max(0, highlight - 80)
                    contrast += max(0, max(abs(left - right), abs(top - bottom)) - 20)
                }
            }
            grid += min(alignment(columns, span: height), alignment(rows, span: width))
        }

        // Coarse pixel art concentrates many sharp transitions on the same rows AND
        // columns. A single box or a few rules in a flat layout do not form a grid.
        private func alignment(_ histogram: [Int], span: Int) -> Double {
            let total = histogram.reduce(0, +)
            guard total > 0 else { return 0 }
            var runs = 0, aligned = 0, inside = false
            for value in histogram {
                if value * 6 > span {
                    if !inside { runs += 1 }
                    aligned += value
                    inside = true
                } else {
                    inside = false
                }
            }
            return runs >= 4 ? Double(aligned) / Double(total) : 0
        }

        func finish(still: Bool) -> ClipStats {
            let total = Double(count * 24 * 32)
            let change = still ? 0 : Double(motion) / Double((count - 1) * 24 * 32 * 3 * 255)
            // A cubic mean gives small, vivid accents weight against dark fills.
            let chroma = cbrt(Double(chromaPower) / Double(colorSamples))
            // Keep ink below the grid threshold used by the shared classifier.
            // Discount sparse steps and single-axis patterns such as blinds.
            let outline = min(0.28, 20 * Double(contours) / Double(max(contrast, 1)))
            let density = Double(horizontal + vertical) / Double(max(detailSamples, 1))
            let fineGrid = min(horizontal, vertical) * 4 < max(horizontal, vertical) ? 0 : (density - 0.10) * 4
            var edges = min(1, max(outline, fineGrid, grid / Double(count)))
            // In a dark, muted title card, gaps between bright glyphs can look
            // like ink after resizing. Weight those edges by lit area. Preserve
            // dark strokes inside a light subject even on a black background.
            if chroma < 35 && nearBlack * 2 > detailSamples && lightContours * 4 > contours {
                edges *= 1 - Double(nearBlack) / Double(detailSamples)
            }
            let dominant = colors.max { $0.weight < $1.weight }?.hex
            return ClipStats(change: change, warm: Double(warm) / total, cool: Double(cool) / total,
                             chroma: chroma, edges: edges, dominant: dominant, still: still)
        }
    }
}
