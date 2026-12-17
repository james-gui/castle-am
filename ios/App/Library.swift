import SwiftUI

enum SectionID: String, CaseIterable {
  case portfolio = "Portfolio"
  case reels = "Reels"
  case settings = "Settings"
  var icon: String {
    switch self {
    case .portfolio: "chart.xyaxis.line"
    case .reels: "play.rectangle"
    case .settings: "slider.horizontal.3"
    }
  }
}

@MainActor
final class Library: ObservableObject {
  @Published var page: SectionID = .portfolio
  @Published var makingReel = false
  @Published var personal: Market?
  @Published var films = [Episode]()
  @Published var playback: Episode?
  @Published var pendingPlay: String?
  @Published var ready: Episode?
  @Published var options: Options
  @Published var references: [Inspiration]
  @Published var activeMix: Bool
  @Published var connected = false
  @Published var working: Job?
  @Published var refreshing = false
  @Published var analysing = false
  @Published var banner: String?
  @Published var issue = ""
  @Published var generationError: String?
  @Published var taskProgress = false
  @Published var inspected: Inspiration?
  @Published var seekingChapter: Double = 0
  @Published var usePrivacy = false
  @Published var lastID: String?
  @Published var deliveryError: String?
  private var toast: Task<Void, Never>?
  private var syncing: Task<Void, Never>?
  private var timer: Task<Void, Never>?
  private var polling: Task<Void, Never>?
  private var processing = false
  private var handlingQueue = false
  private var firstConnection = true
  private var notifiedJob: String?
  private var openingRequested = false
  private var revision = 0
  private var previousFetch = Date.distantPast
  private var currentRoute = false

  init() {
    let defaults = UserDefaults.standard
    options = Self.read("options") ?? Options()
    references = Self.read("references") ?? []
    activeMix = defaults.bool(forKey: "activeMix")
    personal = Self.read("market")
    films = Self.read("films") ?? []
    usePrivacy = defaults.bool(forKey: "privacy")
    lastID = defaults.string(forKey: "lastID")
    if let id = lastID, let t = defaults.object(forKey: "lastProgress") as? Double, t > 0 {
      savedTimes[id] = t
    }
  }
  static func read<T: Decodable>(_ key: String) -> T? {
    guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
    return try? JSONDecoder().decode(T.self, from: data)
  }
  static func save<T: Encodable>(_ value: T, _ key: String) {
    if let data = try? JSONEncoder().encode(value) { UserDefaults.standard.set(data, forKey: key) }
  }
  var current: Market { options.edition == "personal" ? personal ?? Market.sample : Market.sample }
  var all: [Episode] { films + Episode.included }
  var currentFilms: [Episode] {
    all.filter { $0.asOf == current.asOf && $0.provider == current.provider }
  }
  var preferred: Episode? {
    currentFilms.first {
      $0.style == options.style && $0.music == options.music && $0.voice == options.voice
        && $0.length == options.length
    } ?? currentFilms.first
  }
  var running: Bool { working?.running == true || taskProgress }
  var savedTimes = [String: Double]()
  var pendingSync: Bool { UserDefaults.standard.bool(forKey: "pendingSync") }
  func announce(_ text: String) {
    toast?.cancel()
    withAnimation { banner = text }
    toast = Task {
      try? await Task.sleep(for: .seconds(text.count > 75 ? 6 : 3))
      if !Task.isCancelled { withAnimation { banner = nil } }
    }
  }
  func saveOptions() {
    revision += 1
    Self.save(options, "options")
    UserDefaults.standard.set(activeMix, forKey: "activeMix")
    UserDefaults.standard.set(true, forKey: "pendingSync")
    syncing?.cancel()
    syncing = Task {
      try? await Task.sleep(for: .milliseconds(260))
      if !Task.isCancelled { await uploadOptions() }
    }
  }
  func uploadOptions() async {
    let version = revision
    do {
      try await Companion.post("settings", options)
      if version == revision {
        UserDefaults.standard.set(false, forKey: "pendingSync")
        deliveryError = nil
      }
    } catch {
      if version == revision && options.enabled {
        deliveryError = "The reminder is local. Connect your Mac to schedule the render."
      }
    }
  }
  func pick(_ look: SharedLook) {
    activeMix = false
    options.style = .preset(look)
    saveOptions()
  }
  func activate() {
    timer?.cancel()
    timer = Task {
      await foreground()
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(refreshing ? 3 : 18))
        guard !Task.isCancelled else { return }
        if !running && playback == nil { await sync() }
      }
    }
  }
  func deactivate() {
    timer?.cancel()
    timer = nil
  }
  func foreground() async {
    await sync()
    await drain()
    if Notifications.deferred || openingRequested { await openDaily() }
  }
  func sync() async {
    guard !processing else { return }
    processing = true
    defer { processing = false }
    do {
      let state: Companion.State = try await Companion.get("state", timeout: 4)
      connected = true
      previousFetch = Date()
      if let market = state.personal {
        personal = market
        Self.save(market, "market")
      }
      let before = films.map(\.id)
      films = state.episodes
      Self.save(films, "films")
      if let item = films.first, before.first != item.id || firstConnection {
        Task { _ = try? await Companion.download(item, video: true) }
      }
      refreshing = state.refreshing
      issue = state.issue
      if pendingSync {
        await uploadOptions()
      } else if firstConnection && Self.read("options") as Options? == nil && state.settings.enabled
      {
        options = state.settings
        Self.save(options, "options")
      }
      firstConnection = false
      if let job = state.job, job.running {
        working = job
        watchJob()
      } else if !running {
        working = state.job
      }
    } catch is CancellationError {} catch {
      if !Task.isCancelled {
        connected = false
        refreshing = false
      }
    }
  }
  func refreshPrices() async {
    guard !refreshing else { return }
    do {
      refreshing = true
      try await Companion.post("refresh", [String: String]())
      announce("Checking prices and news")
      await sync()
    } catch {
      refreshing = false
      announce(Companion.message(error))
    }
  }
  func generate() {
    guard !running else { return }
    taskProgress = true
    generationError = nil
    ready = nil
    let chosen = options
    Task {
      defer { taskProgress = false }
      do {
        let task: Job = try await Companion.get("generate", body: JSONEncoder().encode(chosen))
        working = task
        connected = true
        watchJob()
      } catch {
        generationError = Companion.message(error)
        announce(Companion.message(error))
        await sync()
      }
    }
  }
  func cancel() async {
    guard let task = working, task.running else { return }
    do {
      try await Companion.post("cancel", ["id": task.id])
      announce("Stopping render…")
    } catch { announce(Companion.message(error)) }
  }
  func watchJob() {
    guard polling == nil else { return }
    polling = Task {
      defer { polling = nil }
      var fails = 0
      while !Task.isCancelled {
        try? await Task.sleep(for: .milliseconds(700))
        do {
          let reply: Companion.Status = try await Companion.get("job")
          fails = 0
          guard let job = reply.job else {
            working = nil
            break
          }
          working = job
          if !job.running {
            await sync()
            if job.status == "ready", let id = job.episode, notifiedJob != job.id {
              notifiedJob = job.id
              if !films.contains(where: { $0.id == id }) {
                try? await Task.sleep(for: .milliseconds(400))
                await sync()
              }
              ready = films.first { $0.id == id }
              if openingRequested, let ready {
                openingRequested = false
                await play(ready)
              }
            } else if job.status == "failed" {
              generationError = job.error ?? "Rendering stopped. Try again."
              announce(generationError!)
              openingRequested = false
            } else if job.status == "cancelled" {
              announce("Render cancelled")
              openingRequested = false
            }
            break
          }
        } catch {
          fails += 1
          if fails >= 3 {
            connected = false
            working = nil
            generationError = Companion.offline
            announce(Companion.offline)
            break
          }
        }
      }
    }
  }
  func removeEpisode(_ episode: Episode) async {
    guard episode.bundledFolder == nil else { return }
    do {
      try await Companion.post("delete", ["id": episode.id])
      if ready?.id == episode.id { ready = nil }
      try? FileManager.default.removeItem(at: episode.localFolder)
      films.removeAll { $0.id == episode.id }
      Self.save(films, "films")
      announce("Reel removed")
    } catch { announce(Companion.message(error)) }
  }
  func openDaily() async {
    guard !currentRoute else { return }
    currentRoute = true
    defer { currentRoute = false }
    Notifications.deferred = false
    await sync()
    page = .reels
    if running {
      openingRequested = true
      return
    }
    openingRequested = false
    if let item = preferred {
      await play(item)
    } else if connected {
      openingRequested = true
      generate()
    } else {
      announce("No current reel yet. Open a saved reel below.")
    }
  }
  func play(_ episode: Episode, from time: Double = 0) async {
    guard pendingPlay == nil else { return }
    pendingPlay = episode.id
    defer { pendingPlay = nil }
    do {
      _ = try await Companion.download(episode, video: true)
      seekingChapter = time
      playback = episode
      ready = nil
    } catch { announce(Companion.message(error)) }
  }
  func watched(_ item: Episode, _ pos: Double) {
    lastID = item.id
    savedTimes[item.id] = pos
    UserDefaults.standard.set(item.id, forKey: "lastID")
    UserDefaults.standard.set(pos, forKey: "lastProgress")
  }
  func mix() {
    if let style = references.combined {
      options.style = style
      activeMix = true
    } else {
      activeMix = false
      options.style = .preset(.dimensional)
    }
    saveOptions()
  }
  func saveReference(_ item: Inspiration) {
    references.removeAll { $0.id == item.id || (item.link != nil && $0.link == item.link) }
    references.insert(item, at: 0)
    references = Array(references.prefix(30))
    Self.save(references, "references")
    if !item.failed || activeMix { mix() }
  }
  func toggle(_ id: String) {
    if let index = references.firstIndex(where: { $0.id == id }) {
      references[index].enabled.toggle()
      Self.save(references, "references")
      mix()
    }
  }
  func erase(_ id: String) {
    references.removeAll { $0.id == id }
    Self.save(references, "references")
    if activeMix { mix() }
  }
  func analyze(_ url: String) async throws -> Inspiration {
    struct Facts: Decodable {
      let title: String
      let summary: String
    }
    analysing = true
    defer { analysing = false }
    let (data, response) = try await Companion.session.data(
      for: Companion.request("youtube", body: JSONEncoder().encode(["url": url]), timeout: 95))
    let decoder = JSONDecoder()
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
      throw (try? decoder.decode(Companion.Failure.self, from: data))
        ?? Companion.Failure(error: "Unable to read the video.", code: "invalid")
    }
    let meta = try decoder.decode(Facts.self, from: data)
    let style = try decoder.decode(ReelStyle.self, from: data)
    return Inspiration(
      name: meta.title, link: url, source: "gemini", summary: meta.summary, style: style)
  }
  func drain() async {
    guard !handlingQueue, let dir = try? Inbox.folder(), let pending = try? Inbox.pending(in: dir),
      !pending.isEmpty
    else { return }
    handlingQueue = true
    defer { handlingQueue = false }
    page = .reels
    if playback == nil { makingReel = true }
    for ref in pending {
      let style = ReelStyle.preset(SharedLook(rawValue: ref.look) ?? .dimensional)
      var item: Inspiration
      if let stats = ref.stats {
        let result = ReelStyle(measurement: stats)
        item = Inspiration(
          name: stats.still == true ? "Shared image" : "Shared video",
          source: stats.still == true ? "image" : "local", summary: result.description,
          style: result)
      } else if let link = ref.link, let checked = Reference.parse(link) {
        if ref.look == "auto" && Reference.platform(checked) == "YouTube" {
          do { item = try await analyze(checked) } catch {
            item = Inspiration(
              name: "YouTube video", link: checked, source: "bookmark",
              summary: Companion.message(error), style: style, enabled: false, failed: true)
          }
        } else {
          item = Inspiration(
            name: Reference.platform(checked) + " link", link: checked, source: "manual",
            summary: "Style selected when shared", style: style)
        }
      } else {
        continue
      }
      item.id = ref.id
      saveReference(item)
      if let saved: [Inspiration] = Self.read("references"),
        saved.contains(where: { $0.id == item.id })
      {
        try? FileManager.default.removeItem(at: dir.appendingPathComponent(ref.id + ".json"))
      }
      if item.failed { inspected = item }
    }
    if inspected == nil { announce("Reference added to your mix") }
  }
}
