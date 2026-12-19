import Foundation

/// Aggregate measurements only. Optional fields keep older inbox records readable.
struct ClipStats: Codable {
    var change: Double
    var warm: Double
    var cool: Double
    var chroma: Double
    var edges: Double?
    var dominant: String?
    var still: Bool?

    /// Match the local treatment in server/inspire.py so a share preview and
    /// the rendered result agree. Old clips have no outline measurement.
    var suggestedLook: SharedLook {
        let lines = edges ?? 0.12
        if lines > 0.29 && chroma > 69 { return .pixel }
        if lines > 0.21 || (still != true && change > 0.115 && chroma > 88) { return .ink }
        // Scaling and color conversion can sharpen the contours on shaded surfaces.
        // Only apply this cue to clips with a measured edge score.
        if warm > cool * 1.25 || (edges != nil && chroma > 45 && lines < 0.18) { return .dimensional }
        return .editorial
    }
}

enum SharedLook: String, CaseIterable {
    case dimensional, ink, pixel, editorial

    var title: String {
        switch self {
        case .dimensional: "After hours"
        case .ink: "Ink noir"
        case .pixel: "Arcade"
        case .editorial: "Ticker tape"
        }
    }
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

    /// Extract one URL from share text. Rebuild it from allowlisted hosts and IDs so
    /// captions, tracking parameters and fragments never enter the queue.
    static func parse(_ text: String) -> String? {
        guard text.utf8.count <= 4096 else { return nil }
        let input = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = input.matches(of: #/(?:^|[\s<(\["'“‘])(?i:https?:\/\/)([^\s<>]+)/#)
        guard matches.count <= 1 else { return nil }
        var candidate = matches.first?.1 ?? input[...]
        while let last = candidate.last, ".,;:!?)]}”’\"'".contains(last) {
            candidate.removeLast()
        }
        guard let slash = candidate.firstIndex(of: "/"),
              candidate[..<slash].wholeMatch(of: #/[A-Za-z0-9.]+/#) != nil,
              !candidate.contains(where: { $0.isWhitespace || $0 == "\\" }),
              candidate.rangeOfCharacter(from: .controlCharacters) == nil,
              let parts = URLComponents(string: "https://" + candidate) else { return nil }
        let host = candidate[..<slash].lowercased()
        let path = parts.percentEncodedPath
        switch host {
        case "youtube.com", "www.youtube.com", "m.youtube.com", "music.youtube.com",
             "youtu.be", "www.youtu.be":
            let id: String
            if host == "youtu.be" || host == "www.youtu.be" {
                guard let match = path.wholeMatch(of: #/\/([A-Za-z0-9_-]{11})\/?/#) else { return nil }
                id = String(match.1)
            } else if path == "/watch" || path == "/watch/" {
                let fields = parts.queryItems ?? []
                let ids = fields.filter { $0.name == "v" }
                guard fields.count <= 100, ids.count == 1, let value = ids.first?.value,
                      value.wholeMatch(of: #/[A-Za-z0-9_-]{11}/#) != nil else { return nil }
                id = value
            } else {
                guard let match = path.wholeMatch(of: #/\/(?:shorts|embed|live)\/([A-Za-z0-9_-]{11})\/?/#)
                else { return nil }
                id = String(match.1)
            }
            return "https://www.youtube.com/watch?v=" + id
        case "instagram.com", "www.instagram.com", "m.instagram.com":
            // Some shares include the creator before the route. Drop that prefix so a
            // browser URL and an app share of the same reel reuse one saved look.
            let type: String, id: Substring
            if let match = path.wholeMatch(of: #/(?i:\/(reels?|share\/reel|share|p))\/([A-Za-z0-9_-]{3,80})\/?/#) {
                type = match.1.lowercased()
                id = match.2
            } else if let match = path.wholeMatch(of: #/\/([A-Za-z0-9_.]{1,30})(?i:\/(reels?|p))\/([A-Za-z0-9_-]{3,80})\/?/#),
                      !match.1.hasPrefix("."), !match.1.hasSuffix("."), !match.1.contains("..") {
                type = match.2.lowercased()
                id = match.3
            } else { return nil }
            if type == "reels", ["audio", "explore"].contains(id.lowercased()) { return nil }
            return "https://www.instagram.com/\(type == "reels" ? "reel" : type)/\(id)/"
        case "tiktok.com", "www.tiktok.com", "m.tiktok.com":
            if let match = path.wholeMatch(of: #/\/@([A-Za-z0-9_.]{1,32})\/video\/([0-9]{6,24})\/?/#) {
                return "https://www.tiktok.com/@\(match.1)/video/\(match.2)"
            }
            guard let match = path.wholeMatch(of: #/\/t\/([A-Za-z0-9_-]{5,40})\/?/#) else { return nil }
            return "https://www.tiktok.com/t/\(match.1)/"
        case "vm.tiktok.com", "vt.tiktok.com":
            guard let match = path.wholeMatch(of: #/\/([A-Za-z0-9_-]{5,40})\/?/#) else { return nil }
            return "https://\(host)/\(match.1)/"
        default:
            return nil
        }
    }

    static func platform(_ link: String) -> String {
        guard let canonical = parse(link) else { return "Link" }
        if canonical.hasPrefix("https://www.youtube.com/") { return "YouTube" }
        if canonical.hasPrefix("https://www.instagram.com/") { return "Instagram" }
        return "TikTok"
    }

    static func instagram(_ text: String) -> String? {
        guard let link = parse(text), link.hasPrefix("https://www.instagram.com/") else { return nil }
        return link
    }

    /// Only an explicit analysis choice on a YouTube reference can opt into Gemini.
    static func bookmark(_ text: String, look: String) -> Reference? {
        guard let link = parse(text),
              SharedLook(rawValue: look) != nil || (look == "auto" && platform(link) == "YouTube")
        else { return nil }
        return Reference(link: link, look: look)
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
        #if CASTLE_PHONE && !CASTLE_SCREEN
        throw Failure.missingGroup
        #else
        guard let id = Bundle.main.object(forInfoDictionaryKey: "InboxGroup") as? String,
              let root = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id)
        else { throw Failure.missingGroup }
        let url = root.appendingPathComponent("Inbox", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
        #endif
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
