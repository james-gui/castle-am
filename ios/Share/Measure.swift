import AVFoundation
import CoreGraphics
import Foundation

/// Runs on the provider's background queue while its temporary file is valid.
enum Measure {
    enum Failure: LocalizedError {
        case invalid
        var errorDescription: String? {
            "Choose a readable video at least a second long, under 150 MB."
        }
    }

    static func movie(at url: URL) throws -> ClipStats {
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize
        guard let size, size <= 150 * 1024 * 1024 else { throw Failure.invalid }
        let asset = AVURLAsset(url: url)
        let duration = asset.duration.seconds
        guard duration.isFinite, duration >= 0.75 else { throw Failure.invalid }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 128, height: 128)
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.08, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = generator.requestedTimeToleranceBefore
        var previous: [UInt8]?
        var motion = 0, warm = 0, cool = 0, chroma = 0, count = 0
        let width = 24, height = 32, pixels = width * height
        for i in 0..<15 {
            let seconds = (Double(i) + 0.5) * min(duration, 10) / 15
            let time = CMTime(seconds: seconds, preferredTimescale: 600)
            guard let image = try? generator.copyCGImage(at: time, actualTime: nil) else { continue }
            var frame = [UInt8](repeating: 0, count: pixels * 4)
            try frame.withUnsafeMutableBytes { bytes in
                guard let context = CGContext(data: bytes.baseAddress, width: width, height: height,
                    bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
                    else { throw Failure.invalid }
                context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            }
            for j in stride(from: 0, to: frame.count, by: 4) {
                let r = Int(frame[j]), g = Int(frame[j+1]), b = Int(frame[j+2])
                if let previous {
                    for c in j...j+2 { motion += abs(Int(previous[c]) - Int(frame[c])) }
                }
                warm += max(0, r - max(g, b))
                cool += max(0, b - r)
                chroma += max(r, g, b) - min(r, g, b)
            }
            previous = frame
            count += 1
        }
        guard count >= 2 else { throw Failure.invalid }
        let total = Double(count * pixels)
        return ClipStats(change: Double(motion) / Double((count - 1) * pixels * 3 * 255),
                         warm: Double(warm) / total, cool: Double(cool) / total, chroma: Double(chroma) / total)
    }
}
