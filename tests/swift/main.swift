// A macOS check for the exact parser, queue and movie sampler in the iOS share extension.
import Foundation
let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: folder) }

let link = Reference.instagram("Watch https://www.instagram.com/reel/ABC_42/?igsh=private")
precondition(link == "https://www.instagram.com/reel/ABC_42/")
precondition(Reference.instagram("https://instagram.com.example.org/reel/abc/") == nil)
let fast = try Measure.movie(at: URL(fileURLWithPath: "mobile/samples/rush.mp4"))
let calm = try Measure.movie(at: URL(fileURLWithPath: "mobile/samples/dusk.mp4"))
precondition(fast.change > 0.115 && calm.change < 0.065)
precondition(fast.cool > fast.warm && calm.warm > calm.cool)
let first = Reference(link: link)
let second = Reference(stats: fast)
try Inbox.write(first, to: folder)
try Inbox.write(second, to: folder)
let batch = try Inbox.pending(in: folder)
precondition(batch.count == 2 && batch.contains { $0.id == first.id && $0.link == link })
precondition(batch.contains { $0.id == second.id && $0.stats?.change == fast.change })
print("Share URL, local movie analysis, and queue checks passed")
