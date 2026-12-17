import Foundation

struct Market: Codable {
  var provider: String
  var fetchedAt: String
  var asOf: String
  var previousDate: String
  var total: Double
  var previousTotal: Double
  var change: Double
  var changePct: Double
  var dates: [String]
  var history: [Double]
  var holdings: [Holding]
  var news: [Article]
  var lead: String
  var stale: Bool
  var notice: String
  var priceSource: String
  var replay: Bool { provider != "Massive" }

  // A simulator can launch offline with a snapshot saved by an older companion.
  private static let closures: Set<String>? = {
    guard let url = Bundle.main.url(forResource: "exchange-closures", withExtension: "json"),
      let data = try? Data(contentsOf: url)
    else { return nil }
    return try? JSONDecoder().decode(Set<String>.self, from: data)
  }()
  var hasDailyCloses: Bool {
    if replay { return true }
    let iso = ISO8601DateFormatter()
    iso.formatOptions = [.withFullDate]
    iso.timeZone = .gmt
    guard let closures = Self.closures, dates.suffix(2).elementsEqual([previousDate, asOf]),
      let close = iso.date(from: asOf), iso.string(from: close) == asOf
    else { return false }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    func closed(_ date: Date) -> Bool {
      let weekday = calendar.component(.weekday, from: date)
      return weekday == 1 || weekday == 7 || closures.contains(iso.string(from: date))
    }
    guard !closed(close) else { return false }
    var prior = close.addingTimeInterval(-86400)
    while closed(prior) { prior.addTimeInterval(-86400) }
    return iso.string(from: prior) == previousDate
  }

  static let sample: Market = {
    guard let file = Bundle.main.url(forResource: "replay", withExtension: "json"),
      let data = try? Data(contentsOf: file),
      let market = try? JSONDecoder().decode(Market.self, from: data)
    else {
      preconditionFailure("Missing licensed replay. Check Copy Bundle Resources.")
    }
    return market
  }()

  var impact: [Holding] {
    holdings.sorted {
      (abs($0.change), $0.value) > (abs($1.change), $1.value)
    }
  }
}

struct Holding: Codable, Identifiable {
  var id: String { symbol }
  var symbol: String
  var name: String
  var shares: Int
  var price: Double
  var previousPrice: Double
  var value: Double
  var change: Double
  var changePct: Double
  var weight: Double
  var history: [Double]
}

struct Article: Codable, Identifiable {
  var id: String
  var symbol: String
  var source: String
  var title: String
  var publishedAt: String
  var summary: String
  var url: String
}

struct Chapter: Codable, Identifiable {
  var id: String
  var symbol: String
  var at: Double
  var duration: Double
  var text: String
  var title: String
  var stat: String
  var source: Article?
}

struct Episode: Codable, Identifiable {
  var id: String
  var createdAt: String
  var asOf: String
  var provider: String
  var lead: String
  var change: Double
  var total: Double
  var voice: String
  var music: Bool
  var length: String
  var style: ReelStyle
  var director: String
  var title: String
  var duration: Double
  var chapters: [Chapter]
  var replay: Bool { provider != "Massive" }
  var label: String { replay ? "Replay" : "Daily close" }
  var directionLabel: String {
    switch director {
    case "Astra": "Astra camera plan"
    case "Studio fallback": "Local camera plan (Astra unavailable)"
    default: "Local camera plan"
    }
  }
  var watchTime: String { timeText(duration.rounded(.up)) }
  var localFolder: URL {
    if let url = bundledFolder { return url }
    #if CASTLE_PHONE
      return PhoneEdition.directory.appending(path: id, directoryHint: .isDirectory)
    #else
      return URL.cachesDirectory.appending(path: "editions", directoryHint: .isDirectory).appending(
        path: id, directoryHint: .isDirectory)
    #endif
  }
  var bundledFolder: URL? {
    guard let folder = Bundle.main.resourceURL?.appending(path: "Reels/" + id),
      FileManager.default.fileExists(atPath: folder.appending(path: "episode.json").path)
    else { return nil }
    return folder
  }
  var video: URL { localFolder.appending(path: "film.mp4") }
  var image: URL { localFolder.appending(path: "cover.jpg") }
  var sources: [Article] {
    var seen = Set<String>()
    return chapters.compactMap(\.source).filter { seen.insert($0.id).inserted }
  }
  static let included: [Episode] = {
    guard let folder = Bundle.main.resourceURL?.appending(path: "Reels"),
      let dirs = try? FileManager.default.contentsOfDirectory(
        at: folder, includingPropertiesForKeys: nil)
    else { return [] }
    return dirs.compactMap { dir -> Episode? in
      guard let data = try? Data(contentsOf: dir.appending(path: "episode.json")) else {
        return nil
      }
      return try? JSONDecoder().decode(Episode.self, from: data)
    }.sorted { $0.duration > $1.duration }
  }()
}

struct ReelStyle: Codable, Equatable {
  var treatment: String
  var motion: String
  var palette: [String]
  var texture: String
  var type: String
  var cut: String
  var pace: Double
  var look: SharedLook { SharedLook(rawValue: treatment) ?? .dimensional }
  var name: String { look.title }
  var description: String {
    let textureLabel =
      ["clean": "clean lines", "grain": "film grain", "halftone": "print texture"][texture]
      ?? texture
    let cutLabel = ["wipe": "wipes", "hard": "sharp cuts", "dissolve": "fades"][cut] ?? cut
    return [motion.capitalized + " motion", textureLabel, cutLabel].joined(separator: " · ")
  }
  static func preset(_ look: SharedLook) -> Self {
    switch look {
    case .dimensional:
      Self(
        treatment: "dimensional", motion: "smooth", palette: ["#FAB464", "#171A23", "#FFFFFF"],
        texture: "grain", type: "steady", cut: "wipe", pace: 1.0)
    case .ink:
      Self(
        treatment: "ink", motion: "spring", palette: ["#FF8E69", "#241D19", "#FFF4DC"],
        texture: "halftone", type: "kinetic", cut: "wipe", pace: 1.03)
    case .pixel:
      Self(
        treatment: "pixel", motion: "snap", palette: ["#CEFA68", "#181E21", "#FAFFF2"],
        texture: "clean", type: "kinetic", cut: "hard", pace: 1.1)
    case .editorial:
      Self(
        treatment: "editorial", motion: "smooth", palette: ["#9AF5BF", "#101416", "#F6FAF8"],
        texture: "clean", type: "steady", cut: "dissolve", pace: 0.96)
    }
  }
  init(
    treatment: String, motion: String, palette: [String], texture: String, type: String,
    cut: String, pace: Double
  ) {
    self.treatment = treatment
    self.motion = motion
    self.palette = palette
    self.texture = texture
    self.type = type
    self.cut = cut
    self.pace = pace
  }
  init(measurement stats: ClipStats) {
    self = ReelStyle.preset(stats.suggestedLook)
    if stats.still != true {
      let fast = stats.change > 0.115
      // Round the original binary value once, as in Python round(value, 2).
      let speed = min(1.15, max(0.9, 0.92 + 0.96 * stats.change))
      pace = Double(String(format: "%.2f", speed)) ?? speed
      motion = fast ? (look == .ink || look == .dimensional ? "spring" : "snap") : "smooth"
      type = fast ? "kinetic" : "steady"
      cut = fast ? "hard" : stats.change < 0.065 ? "dissolve" : "wipe"
    }
    if let dominant = stats.dominant, let accent = Self.readableAccent(dominant, on: palette[1]) {
      palette[0] = accent
    }
  }

  // Match server/inspire.py. Keep the sampled hue and saturation, adjusting
  // HSL lightness only when the accent falls below 3:1 against the preset.
  private static func readableAccent(_ color: String, on background: String) -> String? {
    func rgb(_ hex: String) -> [Double]? {
      guard hex.wholeMatch(of: #/#[A-Fa-f0-9]{6}/#) != nil,
        let value = Int(hex.dropFirst(), radix: 16)
      else { return nil }
      return [16, 8, 0].map { Double((value >> $0) & 255) / 255 }
    }
    func luminance(_ rgb: [Double]) -> Double {
      let linear = rgb.map { $0 < 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
      return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
    }
    guard let sample = rgb(color), let base = rgb(background),
      let lo = sample.min(), let hi = sample.max()
    else { return nil }
    let y = luminance(base)
    func readable(_ channels: [Double]) -> Bool {
      let z = luminance(channels)
      return (max(y, z) + 0.05) / (min(y, z) + 0.05) >= 3
    }
    if readable(sample) { return color.uppercased() }
    // Use the same HSL sector calculation and rounding as Python colorsys.
    let saturation = hi == lo ? 0 : (hi - lo) / min(hi + lo, 2 - hi - lo)
    let delta = sample.map { hi == lo ? 0 : (hi - $0) / (hi - lo) }
    let sector: Double
    if sample[0] == hi {
      sector = delta[2] - delta[1]
    } else if sample[1] == hi {
      sector = 2 + delta[0] - delta[2]
    } else {
      sector = 4 + delta[1] - delta[0]
    }
    let hue = sector / 6 - floor(sector / 6)
    let levels = y <= 0.179 ? [0.70, 0.85, 0.98] : [0.35, 0.17, 0.03]
    for level in levels {
      let upper = level <= 0.5 ? level * (1 + saturation) : level + saturation - level * saturation
      let lower = 2 * level - upper
      func channel(_ angle: Double) -> Double {
        let h = angle - floor(angle)
        if h < 1.0 / 6 { return lower + (upper - lower) * h * 6 }
        if h < 0.5 { return upper }
        if h < 2.0 / 3 { return lower + (upper - lower) * (2.0 / 3 - h) * 6 }
        return lower
      }
      let adjusted = [hue + 1.0 / 3, hue, hue - 1.0 / 3].map {
        Int((channel($0) * 255).rounded(.toNearestOrEven))
      }
      if readable(adjusted.map { Double($0) / 255 }) {
        return "#" + adjusted.map { String(format: "%02X", $0) }.joined()
      }
    }
    return nil
  }
}

struct Options: Codable, Equatable {
  var edition = "personal"
  var style = ReelStyle.preset(.dimensional)
  var voice = "heart"
  var music = true
  var length = "full"
  var direct = false
  var enabled = false
  var minute = 420

  /// A local alert is optional. Keep the Mac's rendering contract unchanged.
  func notificationPlan(sendReminder: Bool) -> Self {
    var plan = self
    plan.enabled = enabled && sendReminder
    return plan
  }
}

struct Inspiration: Codable, Identifiable {
  var id = UUID().uuidString
  var name: String
  var link: String?
  var source: String
  var summary: String
  var style: ReelStyle
  var enabled = true
  var failed = false
  var provider: String {
    if let link { return Reference.platform(link) }
    return source == "image" || source == "adjustedImage" ? "Still" : "Video"
  }
}

extension Array where Element == Inspiration {
  var mixSelection: [Inspiration] {
    Array(filter { $0.enabled && !$0.failed }.prefix(5))
  }

  // Blend the newest five enabled clips. Do not blend financial facts or voice settings.
  var combined: ReelStyle? {
    let selected = mixSelection
    guard let first = selected.first else { return nil }
    let weights = selected.indices.map { 1 - Double($0) * 0.125 }
    func vote(_ field: KeyPath<ReelStyle, String>) -> String {
      var result = first.style[keyPath: field]
      var best = -1.0
      for entry in selected {
        let value = entry.style[keyPath: field]
        let score = selected.indices.reduce(0.0) {
          $0 + (selected[$1].style[keyPath: field] == value ? weights[$1] : 0)
        }
        if score > best {
          result = value
          best = score
        }
      }
      return result
    }
    let look = vote(\.treatment)
    let pace =
      selected.indices.reduce(0.0) { $0 + selected[$1].style.pace * weights[$1] }
      / weights.reduce(0, +)
    return ReelStyle(
      treatment: look, motion: vote(\.motion),
      palette: selected.first { $0.style.treatment == look }?.style.palette ?? first.style.palette,
      texture: vote(\.texture), type: vote(\.type), cut: vote(\.cut),
      pace: (pace * 100).rounded() / 100)
  }
}

struct Job: Codable, Identifiable {
  var id: String
  var status: String
  var phase: String
  var progress: Double
  var episode: String?
  var error: String?
  var trigger: String
  var alertDate: String?
  var running: Bool { status == "running" }
}

enum DeliveryRequest: Equatable {
  case morning(String)
  case preview
  case shortcut
  case firstOpen(UUID)
  case generated(String)

  // The companion labels the local day of the alert, even if rendering began yesterday.
  static func localDay(_ date: Date = Date()) -> String {
    let format = DateFormatter()
    format.locale = Locale(identifier: "en_US_POSIX")
    format.timeZone = .current
    format.dateFormat = "yyyy-MM-dd"
    return format.string(from: date)
  }
}

func timeText(_ seconds: Double) -> String {
  let n = seconds.isFinite ? max(0, Int(seconds)) : 0
  return String(format: "%d:%02d", n / 60, n % 60)
}
func money(_ number: Double, signed: Bool = false, digits: Int = 2) -> String {
  let amount = abs(number).formatted(
    .currency(code: "USD").precision(.fractionLength(digits)).locale(Locale(identifier: "en_US")))
  return (number < 0 ? "−" : signed && number > 0 ? "+" : "") + amount
}
func percent(_ number: Double, plus: Bool = true) -> String {
  let sign = number < 0 ? "−" : plus && number > 0 ? "+" : ""
  return sign
    + (number != 0 && abs(number) < 0.005 ? "<0.01%" : String(format: "%.2f%%", abs(number)))
}
func dateLabel(_ str: String, year: Bool = true) -> String {
  // Earnings, filing and market days are quoted in the exchange's time zone.
  var day = str
  if str.contains("T") {
    let iso = ISO8601DateFormatter()
    var date = iso.date(from: str)
    if date == nil {
      iso.formatOptions.insert(.withFractionalSeconds)
      date = iso.date(from: str)
    }
    if let date, let zone = TimeZone(identifier: "America/New_York") {
      iso.timeZone = zone
      iso.formatOptions = [.withFullDate]
      day = iso.string(from: date)
    }
  }
  let parts = day.prefix(10).split(separator: "-")
  guard parts.count == 3, let m = Int(parts[1]), (1...12).contains(m), let d = Int(parts[2]) else {
    return str
  }
  return "\(["Jan","Feb","Mar","Apr","May","Jun","Jul","Aug","Sep","Oct","Nov","Dec"][m-1]) \(d)"
    + (year ? ", " + parts[0] : "")
}
