import Foundation

final class Memory {
  @MainActor static var standard: Memory { Stub.defaults }
  var data = [String: Any]()
  func object(forKey key: String) -> Any? { data[key] }
  func data(forKey key: String) -> Data? { data[key] as? Data }
  func bool(forKey key: String) -> Bool { data[key] as? Bool == true }
  func string(forKey key: String) -> String? { data[key] as? String }
  func set(_ object: Any, forKey key: String) { data[key] = object }
  func removeObject(forKey key: String) { data[key] = nil }
}

@MainActor enum Notifications {
  static var deferred: DeliveryRequest?
  static func reminderIssue(for options: Options) async -> String? { nil }
}

@MainActor enum Stub {
  static var defaults = Memory()
  static var morning: Job?
  static var latest: Job?
  static var personal: Market?
  static var films = [Episode]()
  static var settings = Options()
  static var stateReads = 0, postCount = 0, inFlight = 0, maxWrites = 0
  static var downloads = [String]()
  static var created = [Options]()
  static var reject = false
  static var saveError: Companion.Failure?
  static var readDelay = 0, postDelay = 0, downloadDelay = 0
  static var refreshing = false
  static var issue = ""
  static func reset() {
    defaults = Memory()
    refreshing = false
    issue = ""
    morning = nil
    latest = nil
    personal = nil
    films = []
    settings = Options()
    stateReads = 0
    postCount = 0
    inFlight = 0
    maxWrites = 0
    downloads = []
    created = []
    reject = false
    saveError = nil
    readDelay = 0
    postDelay = 0
    downloadDelay = 0
    Notifications.deferred = nil
  }
  static func get<T>(_ path: String, body: Data? = nil, timeout: Double = 6) async throws -> T {
    switch path {
    case "state":
      stateReads += 1
      let response = Companion.State(
        personal: personal, settings: settings, episodes: films,
        job: latest, morningJob: morning, refreshing: refreshing, issue: issue)
      try await Task.sleep(for: .milliseconds(readDelay))
      if reject { throw URLError(.notConnectedToInternet) }
      return response as! T
    case "generate":
      created.append(try JSONDecoder().decode(Options.self, from: body!))
      latest = job("manual", state: "running")
      return latest as! T
    case "job": return Companion.Status(job: latest) as! T
    default: fatalError(path)
    }
  }
  static func post<T: Encodable>(_ path: String, _ value: T) async throws {
    if path == "refresh" {
      if reject { throw URLError(.notConnectedToInternet) }
      if let saveError { throw saveError }
      refreshing = true
      return
    }
    precondition(path == "settings")
    postCount += 1
    inFlight += 1
    maxWrites = max(maxWrites, inFlight)
    defer { inFlight -= 1 }
    try await Task.sleep(for: .milliseconds(postDelay))
    if reject { throw URLError(.notConnectedToInternet) }
    if let saveError { throw saveError }
    settings = value as! Options
  }
  static func download(_ item: Episode, video: Bool) async throws -> URL {
    downloads.append(item.id)
    try await Task.sleep(for: .milliseconds(downloadDelay))
    return item.video
  }
  static func inbox() throws -> URL { throw URLError(.fileDoesNotExist) }
}

func job(_ id: String, state: String, day: String? = nil, episode: String? = nil) -> Job {
  Job(
    id: id, status: state, phase: state, progress: 0.5, episode: episode,
    error: state == "failed" ? "Specific render failure" : nil,
    trigger: day == nil ? "manual" : "morning", alertDate: day)
}

func film(_ id: String) -> Episode {
  let data = try! Data(contentsOf: Bundle.main.bundleURL.appending(path: "episode.json"))
  var result = try! JSONDecoder().decode(Episode.self, from: data)
  result.id = id
  return result
}

@main @MainActor struct DeliveryTests {
  static let today = DeliveryRequest.localDay()
  static func wait(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
  static func main() async {
    var sample = film("camera")
    sample.director = "Astra"
    precondition(sample.directionLabel == "Astra camera plan")
    sample.director = "Studio"
    precondition(sample.directionLabel == "Local camera plan")
    sample.director = "Studio fallback"
    precondition(sample.directionLabel.contains("Astra unavailable"))
    await coldStart()
    await schedules()
    await editions()
    await cachedCloses()
    await priceCheck()
    await failureAndCancellation()
    await lifecycle()
    await handoff()
    await shortcut()
    await referenceMix()
    print("Passed offline delivery checks")
  }
  static func referenceMix() async {
    Stub.reset()
    let library = Library()
    func selection() -> [String] { library.references.mixSelection.map(\.id) }
    library.pick(.ink)
    library.saveReference(
      Inspiration(
        id: "off", name: "Off", source: "local", summary: "", style: .preset(.pixel), enabled: false
      ))
    precondition(!library.activeMix && library.options.style.look == .ink)
    for id in ["1", "2", "3", "4", "5", "6"] {
      library.saveReference(
        Inspiration(
          id: id, name: id, source: "local", summary: "",
          style: .preset(id == "1" ? .pixel : .editorial)))
    }
    let original = ["6", "5", "4", "3", "2"]
    precondition(selection() == original)
    library.toggleReference("1")
    precondition(selection() == ["1", "6", "5", "4", "3"] && library.options.style.pace == 1)
    library.toggleReference("1")
    precondition(selection() == original)
    library.pick(.ink)
    library.toggleReference("3")
    precondition(library.activeMix && selection() == original)
    library.toggleReference("off")
    precondition(selection() == ["off", "6", "5", "4", "3"])
    library.pick(.ink)
    library.toggleReference("2")
    precondition(library.activeMix && selection() == ["2", "off", "6", "5", "4"])
    let restored = Library()
    precondition(restored.activeMix && restored.references.mixSelection.map(\.id) == selection())
    restored.generate()
    await wait(30)
    precondition(Stub.created.first?.style == library.references.combined)
    print("standby and disabled references, preset switching and rendered mix passed")
  }
  static func cachedCloses() async {
    Stub.reset()
    var market = Market.sample
    market.provider = "Massive"
    market.asOf = "2026-07-06"
    market.previousDate = "2026-07-02"
    market.dates = [market.previousDate, market.asOf]
    Library.save(market, "market")
    let offline = Library()
    precondition(offline.personal?.asOf == market.asOf && offline.closeLabel == "Saved close")
    market.previousDate = "2026-07-01"
    market.dates[0] = market.previousDate
    Stub.personal = market
    await offline.sync()
    precondition(offline.personal?.previousDate == "2026-07-02" && !offline.issue.isEmpty)
    precondition(Library().personal?.previousDate == "2026-07-02")
    Library.save(market, "market")
    precondition(Library().current.replay)
    print("holiday cache retained and skipped-session updates rejected")
  }
  static func priceCheck() async {
    Stub.reset()
    Stub.readDelay = 50
    let library = Library()
    let earlier = Task { await library.sync() }
    await wait(10)
    let error = await library.refreshPrices()
    await earlier.value
    precondition(error == nil && library.connected && library.refreshing && Stub.stateReads == 2)
    Stub.refreshing = false
    var fresh = Market.sample
    fresh.provider = "Massive"
    Stub.personal = fresh
    await library.sync()
    precondition(!library.refreshing && library.marketCheckSummary.contains(dateLabel(fresh.asOf)))
    precondition(library.closeLabel == "Latest close")
    Stub.personal = nil
    await library.sync()
    precondition(library.closeLabel == "Saved close" && library.current.asOf == fresh.asOf)
    Stub.personal = fresh
    Stub.personal?.stale = true
    await library.sync()
    precondition(library.personalIsSaved)
    Stub.personal = fresh
    Stub.issue = "Using saved prices"
    await library.sync()
    precondition(library.marketCheckSummary == Stub.issue && library.personalIsSaved)
    Stub.issue = ""
    await library.sync()
    precondition(!library.personalIsSaved)
    Stub.saveError = Companion.Failure(error: "Try again later", code: "rate_limit")
    let limited = await library.refreshPrices()
    precondition(limited == "Try again later" && library.connected && !library.refreshing)
    Stub.reject = true
    let disconnected = await library.refreshPrices()
    precondition(disconnected == Companion.offline && !library.connected && library.personal != nil)
    precondition(library.personalIsSaved)
    print("market refresh, stale status, retry and disconnected cache passed")
  }
  static func coldStart() async {
    Stub.reset()
    Stub.readDelay = 100
    Stub.films = [film("manual"), film("morning-actual")]
    Stub.latest = job("latest", state: "ready", episode: "manual")
    Stub.morning = job("claimed", state: "ready", day: today, episode: "morning-actual")
    let library = Library()
    library.activate()
    await wait(15)
    Notifications.deferred = .morning(today)
    await library.openReminder()
    await wait(30)
    precondition(Stub.stateReads == 1)
    precondition(library.playback?.id == "morning-actual")
    precondition(!library.deliveryPending)
    library.deactivate()
    Stub.reject = true
    let offline = Library()
    Notifications.deferred = .morning(today)
    offline.activate()
    await wait(150)
    precondition(offline.playback?.id == "morning-actual")
    offline.deactivate()
    print("cold notification, coalesced activation and offline reopening passed")
  }
  static func schedules() async {
    Stub.reset()
    let library = Library()
    Stub.postDelay = 80
    var on = Options()
    on.enabled = true
    let first = Task { await library.saveSchedule(on) }
    await wait(10)
    var off = on
    off.enabled = false
    await library.saveSchedule(off)
    await first.value
    precondition(Stub.maxWrites == 1 && Stub.postCount == 2)
    precondition(!Stub.settings.enabled && !library.pendingSync && library.deliveryError == nil)
    Stub.saveError = Companion.Failure(error: "Check Mac storage.", code: "storage")
    await library.saveSchedule(on)
    precondition(library.deliveryError?.contains("Check Mac storage.") == true)
    Stub.saveError = nil
    Stub.reject = true
    await library.saveSchedule(on)
    precondition(library.deliveryError != nil && library.pendingSync)
    await library.saveSchedule(off)
    precondition(library.deliveryError?.contains("still make") == true)
    Stub.reject = false
    let retry = Library()
    precondition(retry.deliveryError != nil)
    await retry.sync()
    precondition(!retry.pendingSync && retry.deliveryError == nil && !Stub.settings.enabled)
    print("serial preference saves, rejected enable/disable and next launch retry passed")
  }
  static func editions() async {
    Stub.reset()
    let library = Library()
    library.generate()
    await wait(30)
    precondition(Stub.created.first?.edition == "replay")
    var market = Market.sample
    market.provider = "Massive"
    let live = Library()
    live.personal = market
    live.generate()
    await wait(30)
    precondition(Stub.created.last?.edition == "personal")
    print("manual render follows visible edition")
  }
  static func failureAndCancellation() async {
    Stub.reset()
    Stub.films = [film("wrong")]
    let library = Library()
    library.activate()
    await wait(30)
    for status in ["failed", "cancelled", "missing", "old"] {
      let day = status == "old" ? "2021-01-01" : today
      let state = ["failed", "cancelled"].contains(status) ? status : "ready"
      Stub.morning = job(status, state: state, day: day, episode: "gone")
      Notifications.deferred = .morning(today)
      await library.openReminder()
      precondition(library.playback == nil && !library.deliveryPending && library.banner != nil)
      if status == "failed" { precondition(library.banner == "Specific render failure") }
    }
    Notifications.deferred = .preview
    await library.openReminder()
    precondition(library.playback?.id == "wrong" && Stub.created.isEmpty && Stub.postCount == 0)
    library.deactivate()
    print("failed, cancelled, missing, outdated and preview routes passed")
  }
  static func lifecycle() async {
    Stub.reset()
    Stub.films = [film("actual")]
    Stub.morning = job("claimed", state: "ready", day: today, episode: "actual")
    let library = Library()
    library.deliveryBlocked = true
    Notifications.deferred = .morning(today)
    await library.openReminder()
    precondition(Stub.stateReads == 0)
    library.activate()
    await wait(30)
    precondition(library.deliveryPending && library.playback == nil)
    library.deliveryBlocked = false
    Stub.downloadDelay = 80
    let inProgress = Task { await library.resumeDelivery() }
    await wait(10)
    library.deactivate()
    await inProgress.value
    precondition(library.deliveryPending && library.playback == nil)
    library.activate()
    await wait(150)
    precondition(library.playback?.id == "actual" && !library.deliveryPending)
    library.deactivate()
    print("inactive launch, existing sheet and suspension during download passed")
  }
  static func handoff() async {
    Stub.reset()
    Stub.settings.enabled = true
    Stub.latest = job("manual", state: "running")
    Notifications.deferred = .morning(today)
    let library = Library()
    library.activate()
    await wait(50)
    precondition(library.deliveryPending && library.playback == nil)
    Stub.films = [film("wrong")]
    Stub.morning = job("actual", state: "running", day: today)
    Stub.latest = Stub.morning
    await wait(800)
    precondition(library.working?.id == "actual" && library.deliveryPending)
    Stub.morning = job("actual", state: "ready", day: today, episode: "correct")
    Stub.latest = Stub.morning
    Stub.films.append(film("correct"))
    await wait(800)
    precondition(library.playback?.id == "correct" && !library.deliveryPending)
    library.deactivate()
    print("continuous manual to morning job polling passed")
  }
  static func shortcut() async {
    Stub.reset()
    var market = Market.sample
    market.provider = "Massive"
    Stub.personal = market
    let library = Library()
    library.activate()
    await wait(30)
    await library.openDaily()
    await wait(30)
    await library.openDaily()
    precondition(Stub.created.count == 1 && library.deliveryPending)
    Stub.latest = job("manual", state: "ready", episode: "requested")
    Stub.films = [film("different"), film("requested")]
    await library.sync()
    precondition(library.playback?.id == "requested")
    library.deactivate()
    print("shortcut renders and opens only its own returned job")
  }
}
