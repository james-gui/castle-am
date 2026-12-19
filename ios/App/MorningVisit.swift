import Foundation

extension MorningGate {
  #if CASTLE_SCREEN
  static let device = FocusLedger.shared?.gate ?? MorningGate(
    directory: URL.applicationSupportDirectory.appending(path: "Morning"))
  #else
  // Both App Intents run in Castle's own target. No extension, account or network
  // is required for deciding whether to leave the user in the app they opened.
  static let device = MorningGate(
    directory: URL.applicationSupportDirectory.appending(
      path: "Morning", directoryHint: .isDirectory))
  #endif
}

/// Return destinations always use routes supplied by Castle. A visit never
/// turns an incoming app label, URL, or site-supplied value into a callback.
enum ReturnApp: String, CaseIterable, Sendable, Identifiable {
  case previous, instagram, tiktok, youtube, reddit, twitter
  #if !CASTLE_SCREEN
  case shortcuts
  #endif
  case maps
  #if CASTLE_SCREEN
  case webInstagram, webYouTube, webTikTok, webReddit, webNews
  static let selectable: [Self] = [.previous, .instagram, .tiktok, .youtube, .reddit, .twitter, .maps]
  init(site: FocusSite) {
    switch site {
    case .instagram: self = .webInstagram
    case .youtube: self = .webYouTube
    case .tiktok: self = .webTikTok
    case .reddit: self = .webReddit
    case .hackerNews: self = .webNews
    }
  }

  private var site: FocusSite? {
    switch self {
    case .webInstagram: .instagram
    case .webYouTube: .youtube
    case .webTikTok: .tiktok
    case .webReddit: .reddit
    case .webNews: .hackerNews
    default: nil
    }
  }
  var isSite: Bool { site != nil }
  #else
  var isSite: Bool { false }
  #endif
  var id: String { rawValue }
  var label: String {
    switch self {
    case .previous: "App switcher"
    case .instagram: "Instagram"
    case .tiktok: "TikTok"
    case .youtube: "YouTube"
    case .reddit: "Reddit"
    case .twitter: "X"
    #if !CASTLE_SCREEN
    case .shortcuts: "Shortcuts"
    #endif
    case .maps: "Maps"
    #if CASTLE_SCREEN
    case .webInstagram, .webYouTube, .webTikTok, .webReddit, .webNews: site?.name ?? "Browser"
    #endif
    }
  }
  #if !CASTLE_SCREEN
  static func resolve(_ name: String?, fallback: Self = .previous) -> Self {
    guard let value = name?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty
    else { return fallback }
    guard value.utf8.count < 100 else { return .previous }
    switch value.lowercased() {
    case "instagram", "com.burbn.instagram": return .instagram
    case "tiktok", "com.zhiliaoapp.musically": return .tiktok
    case "youtube", "com.google.ios.youtube": return .youtube
    case "reddit", "com.reddit.reddit": return .reddit
    case "x", "twitter", "com.atebits.tweetie2": return .twitter
    case "shortcuts", "com.apple.shortcuts": return .shortcuts
    case "maps", "apple maps", "com.apple.maps": return .maps
    default: return .previous
    }
  }
  #endif

  // No account parameters, market data or callback addresses leave the app.
  var routes: [URL] {
    let values: [String]
    switch self {
    case .previous: values = []
    case .instagram: values = ["https://www.instagram.com/", "instagram://app"]
    case .tiktok: values = ["https://www.tiktok.com/", "tiktok://"]
    case .youtube: values = ["https://www.youtube.com/", "youtube://"]
    case .reddit: values = ["https://www.reddit.com/", "reddit://"]
    case .twitter: values = ["https://x.com/", "twitter://"]
    #if !CASTLE_SCREEN
    case .shortcuts: values = ["shortcuts://"]
    #endif
    case .maps: values = ["maps://"]
    #if CASTLE_SCREEN
    case .webInstagram, .webYouTube, .webTikTok, .webReddit, .webNews:
      values = site.map { ["https://" + $0.host + "/"] } ?? []
    #endif
    }
    return values.compactMap { URL(string: $0) }
  }
}

struct MorningVisit: Identifiable, Equatable, Sendable {
  #if CASTLE_SCREEN
  static let preferenceTitle = "Morning focus"

  init(entry: FocusLedger.Entry) {
    let saved = UserDefaults.standard.string(forKey: Self.returnKey).flatMap(ReturnApp.init(rawValue:))
    let selected = saved.flatMap { ReturnApp.selectable.contains($0) ? $0 : nil } ?? .previous
    let automatic = UserDefaults.standard.object(forKey: Self.autoKey) as? Bool ?? true
    self.init(destination: entry.site.map(ReturnApp.init(site:)) ?? selected,
              autoReturn: automatic, pass: entry.pass)
  }
  #else
  static let preferenceTitle = "Morning redirect"
  #endif
  static let returnKey = "morningReturnApp"
  static let autoKey = "morningAutoReturn"
  #if !CASTLE_SCREEN
  static let allowSkipKey = "morningAllowsSkip"
  #endif
  let id = UUID()
  let day: String
  let destination: ReturnApp
  let preview: Bool
  let autoReturn: Bool
  let pass: MorningPass?
  let inApp: Bool

  init(
    destination: ReturnApp, preview: Bool = false, autoReturn: Bool = false,
    day: String = DeliveryRequest.localDay(), pass: MorningPass? = nil, inApp: Bool = false
  ) {
    self.inApp = inApp
    self.destination = inApp ? .previous : destination
    self.preview = preview
    self.autoReturn = autoReturn && destination != .previous && !preview && !inApp
    self.pass = preview ? nil : pass
    self.day = day
  }
}
