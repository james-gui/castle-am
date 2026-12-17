import Foundation

extension MorningGate {
  // Both App Intents run in Castle's own target. No extension, account or network
  // is required for deciding whether to leave the user in the app they opened.
  static let device = MorningGate(
    directory: URL.applicationSupportDirectory.appending(
      path: "Morning", directoryHint: .isDirectory))
}

/// Shortcuts can pass the name from Get Current App. Discard everything except a
/// recognized app identifier. Never turn an input string into an executable URL.
enum ReturnApp: String, CaseIterable, Sendable, Identifiable {
  case previous, instagram, tiktok, youtube, reddit, twitter, shortcuts, maps
  var id: String { rawValue }
  var label: String {
    switch self {
    case .previous: "App switcher"
    case .instagram: "Instagram"
    case .tiktok: "TikTok"
    case .youtube: "YouTube"
    case .reddit: "Reddit"
    case .twitter: "X"
    case .shortcuts: "Shortcuts"
    case .maps: "Maps"
    }
  }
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
    case .shortcuts: values = ["shortcuts://"]
    case .maps: values = ["maps://"]
    }
    return values.compactMap { URL(string: $0) }
  }
}

struct MorningVisit: Identifiable, Equatable, Sendable {
  static let returnKey = "morningReturnApp"
  static let autoKey = "morningAutoReturn"
  static let allowSkipKey = "morningAllowsSkip"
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
