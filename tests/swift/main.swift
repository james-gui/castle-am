// Offline macOS checks for the same parser, queue and media sampler used on iPhone.
import CoreGraphics
import Foundation
import ImageIO

let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: folder) }

let link = Reference.instagram("Watch https://www.instagram.com/reel/ABC_42/?igsh=private")
precondition(link == "https://www.instagram.com/reel/ABC_42/")
precondition(Reference.instagram("https://instagram.com.example.org/reel/abc/") == nil)
precondition(Reference.parse("https://m.instagram.com/reels/ABC_42/") == link)
for input in [
    "https://www.instagram.com/creator/reel/ABC_42/?igsh=abc",
    "Watch https://m.instagram.com/film.maker_2/reels/ABC_42/",
    "instagram.com/Creator_NAME/reel/ABC_42"
] {
    precondition(Reference.parse(input) == link, "Creator and direct links must share an identity")
}
precondition(Reference.parse("https://instagram.com/film.maker_2/p/A_B-12/") ==
             "https://www.instagram.com/p/A_B-12/")
precondition(Reference.parse("https://instagram.com/share/reel/My_123/?igsh=private") ==
             "https://www.instagram.com/share/reel/My_123/")
precondition(Reference.platform(link!) == "Instagram")
let watch = "https://www.youtube.com/watch?v=iXMrCCMSr7A"
for input in [
    watch, "youtu.be/iXMrCCMSr7A", "www.youtube.com/shorts/iXMrCCMSr7A/",
    "http://m.youtube.com/shorts/iXMrCCMSr7A?feature=shared",
    "Watch this!\nhttps://youtu.be/iXMrCCMSr7A?si=private#t=1",
    "https://youtube.com/watch?share=1&v=iXMrCCMSr7A",
    "https://youtube.com/embed/iXMrCCMSr7A#ignored",
    "https://music.youtube.com/watch?v=iXMrCCMSr7A&t=24",
    "<https://www.youtube.com/live/iXMrCCMSr7A>",
    "(https://YOUTU.BE/iXMrCCMSr7A)."
] {
    precondition(Reference.parse(input) == watch, "YouTube URL failed: \(input)")
    precondition(Reference.platform(input) == "YouTube")
}
let tik = "https://www.tiktok.com/@film.maker_1/video/7234567890123456789"
precondition(Reference.parse("Try this \(tik)?lang=en&share=private") == tik)
precondition(Reference.platform(tik) == "TikTok")
for prefix in ["vm.tiktok.com", "vt.tiktok.com", "www.tiktok.com/t"] {
    let short = "https://\(prefix)/ZS12Ab34/"
    precondition(Reference.parse(short + "?share=private") == short)
}
for input in [
    "", "https://example.com/", "javascript:alert(1)", "file:///tmp/video.mp4",
    "https://www.youtube.com.bad/shorts/iXMrCCMSr7A",
    "https://youtu.be@127.0.0.1/iXMrCCMSr7A", "https://www.youtube.com:443/shorts/iXMrCCMSr7A",
    "https://www.youtube.com/shorts/abc", "https://youtube.com/watch?",
    "https://www.youtube.com/redirect?url=https://youtu.be/iXMrCCMSr7A",
    watch + "&v=abcdefghijk", watch + "&%76=abcdefghijk", watch + " " + watch,
    watch + "x", watch + "/etc/passwd", "https://youtu.be/iXMrCCMSr7A/path",
    watch + "&q=" + String(repeating: "a", count: 4100), "https://[",
    "https://instagram.com/reel/ABC_42/extra", "https://instagram.com/p/ab%2Fcd",
    "https://instagram.com/reels/audio/", "https://instagram.com/reels/explore",
    "https://instagram.com/reels/audio/1234567/", "https://instagram.com/artist/reels/",
    "https://instagram.com/artist/reels/audio/", "https://instagram.com/artist/reel/ab%2Fcd",
    "https://instagram.com/not..a.user/reel/ABC_42/", "https://instagram.com/../reel/ABC_42/",
    "https://instagram.com/artist/reel/ABC_42/extra",
    "https://vm.tiktok.com.example.com/ZSabcd/", "https://www.tiktok.com/@bad/video/a/b",
    "https://evil.test@www.instagram.com/reel/ABC_42/", "https://evil.test/https://youtu.be/iXMrCCMSr7A"
] {
    precondition(Reference.parse(input) == nil, "Ambiguous or invalid URL accepted")
}
precondition(Reference.bookmark(watch, look: "auto")?.look == "auto")
precondition(Reference.bookmark(tik, look: "auto") == nil)
precondition(Reference.bookmark(link!, look: "auto") == nil)
precondition(Reference.bookmark(watch, look: "unknown") == nil)
for option in SharedLook.allCases {
    precondition(Reference.bookmark(tik, look: option.rawValue)?.look == option.rawValue)
    precondition(Reference.bookmark(watch, look: option.rawValue)?.look == option.rawValue)
}

// Exercise true ImageIO decoding from both file and data representations.
func still(named name: String, draw: (CGContext) -> Void) throws -> ClipStats {
    let url = folder.appendingPathComponent(name + ".png")
    let context = CGContext(data: nil, width: 200, height: 200, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    draw(context)
    let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, context.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(destination))
    let image = try Measure.image(at: url)
    let memory = try Measure.sampleImage(data: Data(contentsOf: url))
    precondition(image.still == true && image.change == 0 && memory.duration == nil)
    precondition(image.dominant == memory.stats.dominant && image.edges == memory.stats.edges)
    return image
}

let flat = try still(named: "flat") { context in
    context.setFillColor(red: 0.2, green: 0.25, blue: 0.3, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: 200, height: 200))
    context.setFillColor(gray: 1, alpha: 1)
    context.fill(CGRect(x: 40, y: 40, width: 120, height: 120))
}
precondition(flat.suggestedLook == .editorial)
let drawing = try still(named: "drawing") { context in
    context.setFillColor(gray: 1, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: 200, height: 200))
    context.setStrokeColor(gray: 0, alpha: 1)
    context.setLineWidth(2)
    context.strokeEllipse(in: CGRect(x: 30, y: 30, width: 140, height: 140))
}
precondition(drawing.suggestedLook == .ink)
let titleCard = try still(named: "titleCard") { context in
    context.setFillColor(gray: 0.09, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: 200, height: 200))
    context.setFillColor(gray: 0.94, alpha: 1)
    for x in stride(from: 40, to: 160, by: 5) {
        context.fill(CGRect(x: x, y: 90, width: 3, height: 20))
    }
}
precondition(titleCard.suggestedLook == .editorial)
let darkDrawing = try still(named: "darkDrawing") { context in
    context.setFillColor(gray: 0.09, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: 200, height: 200))
    context.setFillColor(gray: 0.94, alpha: 1)
    context.fillEllipse(in: CGRect(x: 80, y: 80, width: 40, height: 40))
    context.setStrokeColor(gray: 0, alpha: 1)
    context.setLineWidth(2)
    context.strokeEllipse(in: CGRect(x: 85, y: 85, width: 30, height: 30))
}
precondition(darkDrawing.suggestedLook == .ink)
let blocks = try still(named: "blocks") { context in
    for y in 0..<20 {
        for x in 0..<20 {
            let high = (x + y).isMultiple(of: 2)
            context.setFillColor(red: high ? 1 : 0, green: high ? 1 : 0, blue: high ? 0 : 1, alpha: 1)
            context.fill(CGRect(x: x * 10, y: y * 10, width: 10, height: 10))
        }
    }
}
precondition(blocks.suggestedLook == .pixel)
precondition(blocks.dominant == "#FFFF00" || blocks.dominant == "#0000FF")
let badFile = folder.appendingPathComponent("broken.png")
try Data("invalid".utf8).write(to: badFile)
precondition((try? Measure.image(at: badFile)) == nil)
precondition((try? Measure.image(at: URL(string: watch)!)) == nil)
precondition((try? Measure.movie(at: URL(string: watch)!)) == nil)

let fast = try Measure.movie(at: URL(fileURLWithPath: "mobile/samples/rush.mp4"))
let calm = try Measure.movie(at: URL(fileURLWithPath: "mobile/samples/dusk.mp4"))
precondition(fast.change > 0.115 && calm.change < 0.065)
precondition(fast.cool > fast.warm && calm.warm > calm.cool)
precondition(fast.still == false && fast.suggestedLook == .ink && calm.suggestedLook == .dimensional)
precondition(fast.dominant?.wholeMatch(of: #/#[0-9A-F]{6}/#) != nil)
precondition((0...1).contains(fast.edges!) && (0...1).contains(calm.edges!))

// Color-managed decoders can report a range of contour strengths for the same
// shaded surface. An equally soft scene with a muted palette stays editorial.
for lines in [0.05, 0.10, 0.15, 0.17] {
    var shaded = ClipStats(change: 0.03, warm: 3, cool: 28, chroma: 72, edges: lines)
    precondition(shaded.suggestedLook == .dimensional)
    shaded.chroma = 24
    precondition(shaded.suggestedLook == .editorial)
}
precondition(ClipStats(change: 0.03, warm: 3, cool: 28, chroma: 72).suggestedLook == .editorial)

// Exercise the foreground app's asynchronous path and the same compositions
// as still images. The importer receives file data only, never the episode metadata.
for (name, expected) in [("morning", SharedLook.dimensional), ("noir", .ink),
                         ("arcade", .pixel), ("tape", .editorial)] {
    let base = URL(fileURLWithPath: "ios/Reels/\(name)", isDirectory: true)
    let movie = try await Measure.movieAsync(at: base.appendingPathComponent("film.mp4"))
    let cover = try Measure.image(at: base.appendingPathComponent("cover.jpg"))
    precondition(movie.suggestedLook == expected, "Unexpected video estimate for \(name) with \(movie)")
    precondition(cover.suggestedLook == expected, "Unexpected cover estimate for \(name) with \(cover)")
}

let legacy = try JSONDecoder().decode(ClipStats.self, from: Data(#"{"warm":1,"cool":2,"chroma":3,"change":0}"#.utf8))
precondition(legacy.edges == nil && legacy.still == nil && legacy.dominant == nil)
let first = Reference(link: link)
let second = Reference(stats: fast)
try Inbox.write(first, to: folder)
try Inbox.write(second, to: folder)
let batch = try Inbox.pending(in: folder)
precondition(batch.count == 2 && batch.contains { $0.id == first.id && $0.link == link })
precondition(batch.contains { $0.id == second.id && $0.stats?.change == fast.change })
let third = Reference(look: blocks.suggestedLook.rawValue, stats: blocks)
try Inbox.write(third, to: folder)
let data = try Data(contentsOf: folder.appendingPathComponent(third.id + ".json"))
let record = try JSONSerialization.jsonObject(with: data) as! [String: Any]
precondition(Set(record.keys) == ["id", "created", "look", "stats"])
precondition(Set((record["stats"] as! [String: Any]).keys) ==
             ["warm", "cool", "change", "chroma", "dominant", "edges", "still"])
try data.write(to: folder.appendingPathComponent("wrong-id.json"))
try Data("invalid".utf8).write(to: folder.appendingPathComponent("partial.json"))
let final = try Inbox.pending(in: folder)
precondition(final.count == 3 && final.contains { $0.id == third.id && $0.stats?.still == true })
print("Share links, consent, local still and movie analysis, and queue checks passed")
