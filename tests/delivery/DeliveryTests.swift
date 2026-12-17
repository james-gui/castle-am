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

/// Suspend a specific transport operation until the test has put the app in
/// the intended state. No assumptions about the speed of the machine.
@MainActor final class Gate {
  private var released = false
  private var waiting: [CheckedContinuation<Void, Never>] = []
  var entered: Bool { !waiting.isEmpty }
  func hold() async {
    if !released {
      await withCheckedContinuation { waiting.append($0) }
    }
  }
  func open() {
    released = true
    for task in waiting { task.resume() }
    waiting.removeAll()
  }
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
  static var reading: Gate?, posting: Gate?, downloading: Gate?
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
    reading = nil
    posting = nil
    downloading = nil
    Notifications.deferred = nil
  }
  static func get<T>(_ path: String, body: Data? = nil, timeout: Double = 6) async throws -> T {
    switch path {
    case "state":
      stateReads += 1
      let response = Companion.State(
        personal: personal, settings: settings, episodes: films,
        job: latest, morningJob: morning, refreshing: refreshing, issue: issue)
      await reading?.hold()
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
    await posting?.hold()
    if reject { throw URLError(.notConnectedToInternet) }
    if let saveError { throw saveError }
    settings = value as! Options
  }
  static func download(_ item: Episode, video: Bool) async throws -> URL {
    downloads.append(item.id)
    await downloading?.hold()
    try Task.checkCancellation()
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
  static func until(
    _ event: String, file: StaticString = #fileID, line: UInt = #line, _ matches: () -> Bool
  ) async {
    let limit = ContinuousClock.now + .seconds(5)
    while !matches() {
      precondition(ContinuousClock.now < limit, "Timed out waiting for \(event)", file: file, line: line)
      try? await Task.sleep(for: .milliseconds(5))
    }
  }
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
    await lifecycle(returnEarly: false)
    await lifecycle(returnEarly: true)
    await interruptedActivation()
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
    await until("mixed style render") { !restored.taskProgress }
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
    let reading = Gate()
    Stub.reading = reading
    let library = Library()
    let earlier = Task { await library.sync() }
    await until("stale state request") { reading.entered }
    let refresh = Task { await library.refreshPrices() }
    await until("market refresh acceptance") { Stub.refreshing }
    reading.open()
    let error = await refresh.value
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
    let reading = Gate()
    Stub.reading = reading
    Stub.films = [film("manual"), film("morning-actual")]
    Stub.latest = job("latest", state: "ready", episode: "manual")
    Stub.morning = job("claimed", state: "ready", day: today, episode: "morning-actual")
    let library = Library()
    library.activate()
    await until("first state read") { reading.entered }
    Notifications.deferred = .morning(today)
    let alert = Task { await library.openReminder() }
    await until("notification during launch") { library.deliveryPending }
    reading.open()
    await alert.value
    await until("cold playback") { library.playback != nil }
    precondition(Stub.stateReads == 1)
    precondition(library.playback?.id == "morning-actual")
    precondition(!library.deliveryPending)
    library.deactivate()
    Stub.reject = true
    let offline = Library()
    Notifications.deferred = .morning(today)
    offline.activate()
    await until("offline playback") { offline.playback != nil }
    precondition(offline.playback?.id == "morning-actual")
    offline.deactivate()
    print("cold notification, coalesced activation and offline reopening passed")
  }
  static func schedules() async {
    Stub.reset()
    let library = Library()
    let posting = Gate()
    Stub.posting = posting
    var on = Options()
    on.enabled = true
    let first = Task { await library.saveSchedule(on) }
    await until("first schedule write") { posting.entered }
    var off = on
    off.enabled = false
    let second = Task { await library.saveSchedule(off) }
    await until("newer schedule awaiting first write") { !library.options.enabled }
    posting.open()
    await second.value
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
    await until("replay render") { !library.taskProgress }
    precondition(Stub.created.first?.edition == "replay")
    var market = Market.sample
    market.provider = "Massive"
    let live = Library()
    live.personal = market
    live.generate()
    await until("personal render") { !live.taskProgress }
    precondition(Stub.created.last?.edition == "personal")
    print("manual render follows visible edition")
  }
  static func failureAndCancellation() async {
    Stub.reset()
    Stub.films = [film("wrong")]
    let library = Library()
    library.activate()
    await until("initial library read") { library.connected }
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
  static func lifecycle(returnEarly: Bool) async {
    Stub.reset()
    Stub.films = [film("actual")]
    Stub.morning = job("claimed", state: "ready", day: today, episode: "actual")
    let library = Library()
    library.deliveryBlocked = true
    Notifications.deferred = .morning(today)
    await library.openReminder()
    precondition(Stub.stateReads == 0)
    library.activate()
    await until("blocked sheet and prefetch") { Stub.downloads.contains("actual") }
    precondition(library.deliveryPending && library.playback == nil)
    library.deliveryBlocked = false
    let downloading = Gate()
    Stub.downloading = downloading
    let inProgress = Task { await library.resumeDelivery() }
    await until("suspended film download") { downloading.entered && library.pendingPlay == "actual" }
    library.deactivate()
    if returnEarly {
      library.activate()
      await until("foreground sync during download") { Stub.stateReads >= 2 }
    }
    downloading.open()
    await inProgress.value
    if !returnEarly {
      precondition(library.deliveryPending && library.playback == nil)
      library.activate()
    }
    await until("resumed notification playback") { library.playback != nil }
    precondition(library.playback?.id == "actual" && !library.deliveryPending)
    library.deactivate()
    print("inactive launch and suspension passed, reactivated before download finished = \(returnEarly)")
  }
  static func handoff() async {
    Stub.reset()
    Stub.settings.enabled = true
    Stub.latest = job("manual", state: "running")
    Notifications.deferred = .morning(today)
    let library = Library()
    library.activate()
    await until("pending manual render") { library.working?.id == "manual" }
    precondition(library.deliveryPending && library.playback == nil)
    Stub.films = [film("wrong")]
    Stub.morning = job("actual", state: "running", day: today)
    Stub.latest = Stub.morning
    await until("manual to scheduled handoff") { library.working?.id == "actual" }
    precondition(library.working?.id == "actual" && library.deliveryPending)
    Stub.morning = job("actual", state: "ready", day: today, episode: "correct")
    Stub.latest = Stub.morning
    Stub.films.append(film("correct"))
    await until("scheduled playback") { library.playback != nil }
    precondition(library.playback?.id == "correct" && !library.deliveryPending)
    library.deactivate()
    print("continuous manual to morning job polling passed")
  }
  static func interruptedActivation() async {
    Stub.reset()
    let downloading = Gate()
    Stub.downloading = downloading
    Stub.films = [film("unrelated"), film("scheduled")]
    Stub.morning = job("claimed", state: "ready", day: today, episode: "scheduled")
    Notifications.deferred = .morning(today)
    let library = Library()
    library.activate()
    await until("alert opening on launch") { library.pendingPlay == "scheduled" && downloading.entered }
    // The scene's activation task owns this request. Its cancellation may arrive
    // after a second activation has already attempted to open the same alert.
    library.deactivate()
    library.activate()
    await until("new activation") { Stub.stateReads >= 2 }
    await library.sync()
    precondition(library.playback == nil && library.deliveryPending)
    downloading.open()
    await until("cancelled activation recovery") { !library.deliveryPending || library.playback != nil }
    precondition(library.playback?.id == "scheduled" && library.banner == nil)
    precondition(Stub.downloads.filter { $0 == "scheduled" }.count == 2)
    library.deactivate()
    print("cancelled cold launch resumed only the intended morning film")
  }
  static func shortcut() async {
    Stub.reset()
    var market = Market.sample
    market.provider = "Massive"
    Stub.personal = market
    let library = Library()
    library.activate()
    await until("initial personal edition") { library.personal != nil }
    await library.openDaily()
    await until("shortcut render") { !library.taskProgress && !Stub.created.isEmpty }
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
