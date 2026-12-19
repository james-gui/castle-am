import Foundation

/// Only explicitly selected origins may offer a return. Never record the page,
/// a query string, or a redirect supplied by a site.
enum FocusSite: String, Codable, Hashable, CaseIterable, Identifiable {
  case instagram, youtube, tiktok, reddit, hackerNews

  var id: String { rawValue }
  var name: String {
    switch self {
    case .instagram: "Instagram"
    case .youtube: "YouTube"
    case .tiktok: "TikTok"
    case .reddit: "Reddit"
    case .hackerNews: "Hacker News"
    }
  }

  var host: String {
    switch self {
    case .instagram: "www.instagram.com"
    case .youtube: "www.youtube.com"
    case .tiktok: "www.tiktok.com"
    case .reddit: "www.reddit.com"
    case .hackerNews: "news.ycombinator.com"
    }
  }

  init?(host: String) {
    switch host.lowercased() {
    case "instagram.com", "www.instagram.com": self = .instagram
    case "www.youtube.com", "m.youtube.com": self = .youtube
    case "www.tiktok.com": self = .tiktok
    case "www.reddit.com": self = .reddit
    case "news.ycombinator.com": self = .hackerNews
    default: return nil
    }
  }
}

struct FocusChoices: Codable, Equatable {
  // Family Controls tokens are opaque. The Safari extension never needs to decode them.
  var selection: Data?
  var sites = Set<FocusSite>()
  var hasTargets: Bool { selection != nil || !sites.isEmpty }
}

struct FocusTicket: Codable, Equatable {
  let id: UUID
  let issuedAt: Date
  let site: FocusSite?

  init(site: FocusSite? = nil, now: Date) {
    self.id = UUID()
    self.site = site
    self.issuedAt = now
  }

  var link: String { "castlefocus://watch?ticket=" + id.uuidString }
  static func id(in url: URL) -> UUID? {
    guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
      parts.scheme == "castlefocus", parts.host == "watch", parts.user == nil,
      parts.password == nil, parts.port == nil, parts.path.isEmpty, parts.fragment == nil,
      let items = parts.queryItems, items.count == 1, items[0].name == "ticket",
      let value = items[0].value, let token = UUID(uuidString: value),
      url.absoluteString == "castlefocus://watch?ticket=" + token.uuidString
    else { return nil }
    return token
  }

  func current(_ now: Date, zone: TimeZone) -> Bool {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    // A native request only has to outlast cold launch. Safari renews its
    // ticket before it expires. Neither kind is valid on a different day.
    return (0..<(site == nil ? 90.0 : 300.0)).contains(now.timeIntervalSince(issuedAt))
      && calendar.isDate(now, inSameDayAs: issuedAt)
  }
}

/// One named Screen Time store and one local-day decision, shared across processes.
/// The coordination file is separate from the MorningGate directory so its
/// playback checkpoints can run independently of a settings write.
struct FocusLedger: Sendable {
  enum Failure: Error { case invalidWindow, noTargets, missingGroup }
  struct State: Codable, Equatable {
    var choices = FocusChoices()
    var tickets = [FocusTicket]()
    var refreshFailed = false
  }
  struct Snapshot {
    let choices: FocusChoices
    let window: MorningWindow
    let status: MorningGate.Status
    let active: Bool
    let refreshFailed: Bool
    var resume: Bool { status == .unfinished }
  }
  struct Entry {
    let pass: MorningPass
    let site: FocusSite?
  }

  let directory: URL
  var gate: MorningGate { MorningGate(directory: directory.appendingPathComponent("Morning")) }
  private var file: URL { directory.appendingPathComponent("Focus.json") }
  private static let lock = NSLock()

  static func validate(_ window: MorningWindow, choices: FocusChoices) throws {
    guard window.isValid, window.endMinute - window.startMinute >= 15 else {
      throw Failure.invalidWindow
    }
    guard !window.enabled || choices.hasTargets else { throw Failure.noTargets }
  }

  func snapshot(at now: Date = Date(), in zone: TimeZone = .current) throws -> Snapshot {
    try withState { state in try read(state, now, zone) }
  }

  /// Invalidate all outstanding taps on every explicit change. Changing start
  /// times, selection or destinations does not grant a second completed day.
  func configure(_ window: MorningWindow, choices: FocusChoices) throws {
    try Self.validate(window, choices: choices)
    try withState { state in
      try gate.save(window)
      state = State(choices: choices)
    }
  }

  /// Never depend on being able to decode a stale app token in order to stop.
  func disable() throws {
    try withState(repair: true) { state in
      var window = (try? gate.load()) ?? MorningWindow()
      window.enabled = false
      try gate.save(window)
      state.tickets.removeAll()
    }
  }

  /// A Safari check is read-only with respect to the watch itself. A foreground
  /// handoff is only issued when the person has actually tapped the system button.
  func request(site: FocusSite?, at now: Date = Date(), in zone: TimeZone = .current)
    throws -> (ticket: FocusTicket, resume: Bool)?
  {
    try withState { state in
      state.tickets.removeAll { !$0.current(now, zone: zone) }
      let snapshot = try read(state, now, zone)
      guard snapshot.active, eligible(site, snapshot) else { return nil }
      if site != nil, let existing = state.tickets.first(where: { $0.site == site }),
        now.timeIntervalSince(existing.issuedAt) < 210
      {
        return (existing, snapshot.resume)
      }
      state.tickets.removeAll { $0.site == site }
      let ticket = FocusTicket(site: site, now: now)
      state.tickets.append(ticket)
      return (ticket, snapshot.resume)
    }
  }

  /// The app redeems native requests on foreground. Safari needs the exact UUID,
  /// so a plain launch, cached page, or arbitrary URL can never start a visit.
  func take(webID: UUID? = nil, at now: Date = Date(), in zone: TimeZone = .current)
    throws -> Entry?
  {
    try withState { state in
      state.tickets.removeAll { !$0.current(now, zone: zone) }
      guard let index = state.tickets.firstIndex(where: { ticket in
        if let webID { return ticket.site != nil && ticket.id == webID }
        return ticket.site == nil
      }) else { return nil }
      let ticket = state.tickets.remove(at: index)
      let snapshot = try read(state, now, zone)
      guard snapshot.active, eligible(ticket.site, snapshot) else { return nil }
      return try open(site: ticket.site, now, zone)
    }
  }

  /// In-app start is also available if iOS lost an extension response.
  func startHere(at now: Date = Date(), in zone: TimeZone = .current) throws -> Entry? {
    try withState { state in
      guard try read(state, now, zone).active else { return nil }
      state.tickets.removeAll { $0.site == nil }
      return try open(site: nil, now, zone)
    }
  }

  private func open(site: FocusSite?, _ now: Date, _ zone: TimeZone) throws -> Entry? {
    let pass: MorningPass?
    if let token = try gate.claim(at: now, in: zone) {
      pass = try gate.start(token, at: now, in: zone)
    } else {
      // A killed process may leave a reservation behind, even on a resume.
      // Only a handoff that never reached start() is safe to take over.
      let resume = try gate.status(at: now, in: zone) == .unfinished
      pass = try gate.recoverHandoff(resuming: resume, onlyIfUnstarted: true, at: now, in: zone)
    }
    return pass.map { Entry(pass: $0, site: site) }
  }

  private func eligible(_ site: FocusSite?, _ snapshot: Snapshot) -> Bool {
    if let site { return snapshot.choices.sites.contains(site) }
    return snapshot.choices.selection != nil && !snapshot.refreshFailed
  }

  // Read state and update the named store in the same critical section. A late
  // schedule callback must not re-shield a day another process just finished.
  func reconcile(at now: Date = Date(), in zone: TimeZone = .current,
                 refresh: ((Data) throws -> Data)? = nil,
                 apply: (Snapshot) throws -> Void) throws {
    try withState { state in
      if let refresh, let selection = state.choices.selection {
        do {
          state.choices.selection = try refresh(selection)
          state.refreshFailed = false
        } catch {
          state.refreshFailed = true
          state.tickets.removeAll { $0.site == nil }
        }
      }
      let snapshot = try read(state, now, zone)
      if !snapshot.active { state.tickets.removeAll() }
      try apply(snapshot)
    }
  }

  private func read(_ state: State, _ now: Date, _ zone: TimeZone) throws -> Snapshot {
    let window = try gate.load()
    let status = try gate.status(at: now, in: zone)
    let active = state.choices.hasTargets && window.contains(at: now, in: zone)
      && status != .consumed && status != .skipped
    return Snapshot(choices: state.choices, window: window, status: status, active: active,
                    refreshFailed: state.refreshFailed)
  }

  private func withState<T>(repair: Bool = false, _ body: (inout State) throws -> T) throws -> T {
    guard directory.isFileURL else { throw Failure.missingGroup }
    return try Self.lock.withLock {
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      var issue: NSError?
      var output: Result<T, Error>?
      NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: file, error: &issue) { url in
        output = Result {
          let saved: State
          do {
            saved = try JSONDecoder().decode(State.self, from: Data(contentsOf: url))
          } catch CocoaError.fileReadNoSuchFile {
            saved = State()
          } catch {
            guard repair else { throw error }
            saved = State()
          }
          var state = saved
          let value = try body(&state)
          if repair || state != saved {
            try JSONEncoder().encode(state).write(to: url, options: .atomic)
          }
          return value
        }
      }
      if let issue { throw issue }
      guard let output else { throw CocoaError(.fileWriteUnknown) }
      return try output.get()
    }
  }
}

#if os(iOS)
extension FocusLedger {
  static let shared: FocusLedger? = {
    guard let id = Bundle.main.object(forInfoDictionaryKey: "InboxGroup") as? String,
      !id.isEmpty,
      let root = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id)
    else { return nil }
    return FocusLedger(directory: root.appendingPathComponent("Focus", isDirectory: true))
  }()
}
#endif
