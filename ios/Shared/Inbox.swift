import Foundation

/// Aggregate color and change measurements. Never persist thumbnails, audio, or the source movie.
struct ClipStats: Codable {
    var change: Double
    var warm: Double
    var cool: Double
    var chroma: Double
}

struct Reference: Codable {
    let id: String
    let created: Double
    let link: String?
    let look: String
    let stats: ClipStats?

    init(link: String? = nil, look: String = "rush", stats: ClipStats? = nil) {
        id = UUID().uuidString
        created = Date().timeIntervalSince1970
        self.link = link
        self.look = look
        self.stats = stats
    }

    static func instagram(_ text: String) -> String? {
        let pattern = #"(?:^|\s)https://(?:(?:www|m)\.)?instagram\.com/(reels?|share/reel|share|p)/([\w-]{3,80})(?=[/?#\s.,!)]|$)"#
        guard let matcher = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = matcher.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let path = Range(match.range(at: 1), in: text),
              let code = Range(match.range(at: 2), in: text) else { return nil }
        let type = text[path].lowercased()
        return "https://www.instagram.com/" + (type == "reels" ? "reel" : type) + "/" + text[code] + "/"
    }
}
enum Inbox {
    enum Failure: LocalizedError {
        case missingGroup
        var errorDescription: String? {
            "Check the shared App Group in Signing & Capabilities for both targets."
        }
    }
    static func folder() throws -> URL {
        guard let id = Bundle.main.object(forInfoDictionaryKey: "InboxGroup") as? String,
              let root = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id)
        else { throw Failure.missingGroup }
        let url = root.appendingPathComponent("Inbox", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
    static func write(_ item: Reference, to folder: URL) throws {
        let url = folder.appendingPathComponent(item.id + ".json")
        try JSONEncoder().encode(item).write(to: url, options: .atomic)
    }
    static func pending(in directory: URL) throws -> [Reference] {
        try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .compactMap { url -> Reference? in
                guard let data = try? Data(contentsOf: url),
                      let ref = try? JSONDecoder().decode(Reference.self, from: data),
                      url.lastPathComponent == ref.id + ".json" else { return nil }
                return ref
            }.sorted { $0.created < $1.created }
    }
}
