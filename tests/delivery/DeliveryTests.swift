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
  static var checkedPlan: Options?
  static func reminderIssue(for options: Options) async -> String? {
    checkedPlan = options
    return nil
  }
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
  static var reading: Gate?, posting: Gate?, downloading: Gate?, generating: Gate?, analysing: Gate?
  static var heldID: String?
  static var failedDownloads = Set<String>()
  static var generationFailure: Companion.Failure?
  static var inboxDirectory: URL?
  static var inboxReads = 0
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
    generating = nil
    analysing = nil
    heldID = nil
    failedDownloads = []
    generationFailure = nil
    inboxDirectory = nil
    inboxReads = 0
    Notifications.deferred = nil
    Notifications.checkedPlan = nil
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
      await generating?.hold()
      if let generationFailure { throw generationFailure }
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
    if heldID == nil || heldID == item.id { await downloading?.hold() }
    try Task.checkCancellation()
    if failedDownloads.contains(item.id) {
      throw Companion.Failure(error: "Fixture download unavailable", code: "missing")
    }
    return item.video
  }
  static func inbox() throws -> URL {
    inboxReads += 1
    guard let inboxDirectory else { throw URLError(.fileDoesNotExist) }
    return inboxDirectory
  }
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
    await initialRenderingOptions()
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
    await referenceRetry()
    returnDestinations()
    await scheduledVisit()
    await changedMorningEdition()
    await resumePinnedVisit()
    await resumePositionBounds()
    await missingPinnedVisit()
    await visitFailures()
    await replacedSchedule()
    await visitSelection()
    await visitRender()
    await visitRenderFailures()
    await skipGeneration()
    await skipPending()
    await rapidVisits()
    await interruptedManualPlay()
    await visitSheetsAndInbox()
    await interruptedInbox()
    await visitBackground()
    await visitDayChange()
    if !failures.isEmpty {
      for failure in failures { print(failure) }
      exit(EXIT_FAILURE)
    }
    print("Morning visits, pinned resumes, return destinations, job ownership, skip, retry, lifecycle and inbox passed")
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
  static func referenceRetry() async {
    Stub.reset()
    let folder = URL.temporaryDirectory.appending(path: "castle-retry-" + UUID().uuidString)
    try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    Stub.inboxDirectory = folder
    let library = await activated()
    await until("empty reference inbox") { Stub.inboxReads > 0 }
    let link = Reference.parse("https://www.youtube.com/shorts/FvZKVLYIgro?si=discard")!
    let original = Inspiration(
      name: "My saved clip", link: link, source: "local", summary: "Measured",
      style: .preset(.ink))
    library.saveReference(original)
    library.saveReference(
      Inspiration(name: "Other", source: "manual", summary: "", style: .preset(.pixel)))
    library.saveOptions(immediate: true)
    let ids = library.references.map(\.id)
    let mix = library.options.style

    // Keep link for later after pasting a previously measured Short.
    let failure = Inspiration(
      name: "YouTube video", link: link, source: "bookmark", summary: "Offline",
      style: .preset(.dimensional), enabled: false, failed: true)
    library.saveReference(failure)
    check(library.references.map(\.id) == ids && library.options.style == mix,
          "A failed duplicate must not replace, disable or reorder an active look")

    // Share sheet → analyze. The macOS test build has no companion transport.
    let retry = Reference.bookmark("https://youtu.be/FvZKVLYIgro", look: "auto")!
    try! Inbox.write(retry, to: folder)
    let interrupted = Task { @MainActor in await library.drain() }
    interrupted.cancel()
    await interrupted.value
    check((try! Inbox.pending(in: folder)).map(\.id) == [retry.id]
          && !library.makingReel && library.inspected == nil,
          "A cancelled activation leaves the request ready for the next open")
    await library.drain()
    check((try! Inbox.pending(in: folder)).isEmpty, "A handled retry should leave the inbox once")
    let restored = Library()
    check(restored.references.map(\.id) == ids && restored.options.style == mix
          && restored.references.last?.name == original.name
          && restored.references.last?.source == "local" && restored.activeMix,
          "An unavailable analyzer must leave the saved clip and mix intact on relaunch")
    check(library.inspected?.failed == true && library.inspected?.id == original.id,
          "The retry sheet must refer to the original saved identity")

    // A deliberate replacement for the same Short still updates the mix.
    let manual = Reference.bookmark(link, look: "editorial")!
    try! Inbox.write(manual, to: folder)
    await library.drain()
    check(library.references.count == 2 && library.references.first?.id == manual.id
          && library.references.first?.style.look == .editorial && library.inspected == nil
          && library.references.filter({ $0.link == link }).count == 1,
          "An explicit new choice still replaces an existing link exactly once")

    // The first failure for a different URL should still create a retryable bookmark.
    let new = Reference.bookmark("https://youtu.be/iXMrCCMSr7A", look: "auto")!
    try! Inbox.write(new, to: folder)
    await library.drain()
    check(library.references.first?.id == new.id && library.references.first?.failed == true
          && library.references.first?.enabled == false && library.inspected?.id == new.id
          && library.references.mixSelection.first?.id == manual.id
          && (try! Inbox.pending(in: folder)).isEmpty, "A new failed link stays available for retry")
    library.saveOptions(immediate: true)
    library.deactivate()
    print("Saved styles, failed YouTube retries, cancelled shares and manual replacement passed")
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

    Stub.reset()
    let fresh = Library()
    precondition(!fresh.wantsReminder && !fresh.options.enabled)
    var early = Options()
    early.enabled = true
    early.minute = 5 * 60 + 20
    let quietPlan = early.notificationPlan(sendReminder: false)
    precondition(!quietPlan.enabled && quietPlan.minute == early.minute && early.enabled)
    await fresh.saveSchedule(early, sendReminder: false)
    precondition(Stub.settings == early && fresh.options == early && !fresh.wantsReminder)
    let silent = Library()
    silent.activate()
    await until("quiet plan on restart") { Notifications.checkedPlan != nil }
    silent.deactivate()
    precondition(Notifications.checkedPlan == quietPlan && !silent.wantsReminder)
    await silent.saveSchedule(early, sendReminder: true)
    let alerts = Library()
    precondition(alerts.wantsReminder && alerts.options == early && Stub.settings == early)
    precondition(alerts.options.notificationPlan(sendReminder: alerts.wantsReminder) == early)
    await alerts.saveSchedule(early, sendReminder: false)
    precondition(!Library().wantsReminder && Stub.settings == early)
    precondition(!off.notificationPlan(sendReminder: true).enabled)
    // A saved render from an earlier version always had a matching alert.
    Stub.defaults.removeObject(forKey: "notifyForMorning")
    let legacy = Library()
    precondition(legacy.wantsReminder && legacy.options == early)

    Stub.reset()
    Stub.settings = early
    let newDevice = Library()
    await newDevice.sync()
    precondition(newDevice.options == early && !newDevice.wantsReminder)
    check(!Library().wantsReminder, "An imported Mac schedule must stay quiet on relaunch")
    print("Silent rendering, local opt-in, restart, migration and second-device defaults passed")
  }
  static func initialRenderingOptions() async {
    Stub.reset()
    let remote = Options(
      edition: "replay", style: .preset(.ink), voice: "michael", music: false, length: "quick",
      direct: true, enabled: false, minute: 480)
    Stub.settings = remote
    let clean = Library()
    Stub.reject = true
    await clean.sync()
    check(!clean.connected && clean.options == Options(), "Wait for a successful first connection")
    Stub.reject = false
    clean.activate()
    await until("initial reminder check") { Notifications.checkedPlan != nil }
    clean.deactivate()
    check(clean.options == remote && clean.renderOptions == remote,
          "A Mac with scheduling off still supplies its complete rendering preferences")
    check(!clean.wantsReminder && Notifications.checkedPlan == remote && !clean.pendingSync
          && Stub.created.isEmpty && Stub.postCount == 0,
          "Importing settings must not opt in to notifications, render, or write back")
    Stub.settings = Options()
    await clean.sync()
    let restored = Library()
    await restored.sync()
    check(clean.options == remote && restored.options == remote,
          "Keep imported choices across refresh and relaunch")

    Stub.reset()
    Stub.settings = remote
    Library.save(Options(), "options")
    let saved = Library()
    await saved.sync()
    check(saved.options == Options() && Stub.postCount == 0,
          "Explicitly saved defaults take precedence over Mac settings")

    for pending in [false, true] {
      Stub.reset()
      Stub.settings = remote
      let reading = Gate()
      Stub.reading = reading
      let local = Library()
      let fetch = Task { await local.sync() }
      await until("settings read") { reading.entered }
      let edit = Options(style: .preset(.pixel))
      local.options = edit
      if pending { local.saveOptions(immediate: true) }
      reading.open()
      await fetch.value
      check(local.options == edit && !local.pendingSync && Stub.created.isEmpty,
            "A first read cannot overwrite a local edit made while connecting")
      check(Stub.settings == (pending ? edit : remote) && Stub.postCount == (pending ? 1 : 0),
            "Only a pending local save should update the Mac")
    }
    print("First connection, disabled schedule and local render preferences passed")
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

extension DeliveryTests {
  static var failures = [String]()
  static func check(_ value: Bool, _ message: String, line: UInt = #line) {
    if !value { failures.append("DeliveryTests.swift:\(line) \(message)") }
  }
  static func activated() async -> Library {
    let library = Library()
    library.activate()
    await until("activation") { Stub.stateReads > 0 }
    return library
  }

  static func visitFailures() async {
    for state in ["failed", "cancelled", "ready"] {
      Stub.reset()
      Stub.settings.enabled = true
      Stub.films = [film("unrelated")]
      Stub.morning = job("expected", state: state, day: today, episode: "gone")
      let library = await activated()
      let visit = MorningVisit(destination: .instagram)
      await library.beginVisit(visit)
      check(library.visit == visit && library.visitFilm == nil && library.playback == nil,
            "A \(state) morning job must not start an unrelated film")
      check(!library.deliveryPending && library.visitError != nil && library.banner == nil,
            "A \(state) morning job needs a clear handoff error")
      check(Stub.created.isEmpty, "A \(state) morning job must not trigger another render")
      if state == "failed" {
        check(library.visitError == "Specific render failure", "Report the failed job's explanation")
      }
      check(library.visitNeedsNewReel, "A terminal morning claim must offer a replacement")
      let reads = Stub.stateReads
      await library.retryVisit(visit.id)
      library.replaceVisitFilm(UUID())
      check(Stub.stateReads == reads && library.visit == visit, "Ignore retry and stale replacement")
      library.replaceVisitFilm(visit.id)
      check(library.visit == nil && library.page == .reels && library.makingReel
            && Stub.created.isEmpty, "Offer the composer without rerendering by surprise")
      library.deactivate()
    }
  }

  static func interruptedManualPlay() async {
    Stub.reset()
    let library = await activated()
    let gate = Gate()
    Stub.heldID = "old-manual"
    Stub.downloading = gate
    let old = Task { await library.play(film("old-manual"), from: 17) }
    await until("manual download") { gate.entered && library.pendingPlay == Stub.heldID }
    let visit = MorningVisit(destination: .maps)
    await library.beginVisit(visit)
    checkFilm(library, visit, "morning")
    library.endVisit(visit.id)
    let replacement = Gate()
    Stub.heldID = "new-manual"
    Stub.downloading = replacement
    let fresh = Task { await library.play(film("new-manual")) }
    await until("replacement download") { replacement.entered }
    gate.open()
    await old.value
    check(library.playback == nil && library.seekingChapter == 0 && library.pendingPlay == "new-manual",
          "A superseded download must neither play nor clear its replacement")
    replacement.open()
    await fresh.value
    check(library.playback?.id == "new-manual" && library.pendingPlay == nil,
          "Only the replacement should play")
    library.deactivate()
  }
}

extension DeliveryTests {
  static func checkFilm(
    _ library: Library, _ entry: MorningVisit, _ id: String, at seconds: Double = 0, line: UInt = #line
  ) {
    check(library.visit == entry && library.visitFilm?.id == id,
          "Expected visit film \(id), got \(library.visitFilm?.id ?? "none")", line: line)
    check(library.playback == nil && !library.deliveryPending && library.pendingPlay == nil
          && library.visitError == nil && library.seekingChapter == seconds,
          "Visit must own a single player starting at \(seconds) seconds", line: line)
  }

  static func checkEnded(_ library: Library, line: UInt = #line) {
    check(library.visit == nil && library.visitFilm == nil && library.visitError == nil
          && library.playback == nil && !library.deliveryPending && library.pendingPlay == nil,
          "A dismissed visit must not leave an active player or route", line: line)
  }

  static func personalMarket(stale: Bool = false) -> Market {
    var market = Market.sample
    market.provider = "Massive"
    market.stale = stale
    precondition(market.hasDailyCloses)
    return market
  }

  static func personalFilm(_ id: String) -> Episode {
    var item = film(id)
    item.provider = "Massive"
    return item
  }

  static func returnDestinations() {
    let allowed: [(ReturnApp, [String], [String])] = [
      (.instagram, ["Instagram", "com.burbn.instagram"], ["https://www.instagram.com/", "instagram://app"]),
      (.tiktok, ["TikTok", "com.zhiliaoapp.musically"], ["https://www.tiktok.com/", "tiktok://"]),
      (.youtube, ["YouTube", "com.google.ios.youtube"], ["https://www.youtube.com/", "youtube://"]),
      (.reddit, ["Reddit", "com.reddit.reddit"], ["https://www.reddit.com/", "reddit://"]),
      (.twitter, ["X", "Twitter", "com.atebits.tweetie2"], ["https://x.com/", "twitter://"]),
      (.shortcuts, ["Shortcuts", "com.apple.shortcuts"], ["shortcuts://"]),
      (.maps, ["Maps", "Apple Maps", "com.apple.maps"], ["maps://"])
    ]
    check(Set(allowed.map { $0.0 } + [.previous]) == Set(ReturnApp.allCases), "Audit all destinations")
    for (app, names, urls) in allowed {
      for name in names {
        check(ReturnApp.resolve(" \n" + name.uppercased() + "  ") == app, "Recognize \(name)")
      }
      check(app.routes.map(\.absoluteString) == urls, "Unexpected return address for \(app)")
      check(!MorningVisit(destination: app).autoReturn, "Automatic return is opt-in")
      check(MorningVisit(destination: app, autoReturn: true).autoReturn, "Honor a chosen return app")
    }
    for name: String? in [nil, "", " \n\t"] {
      check(ReturnApp.resolve(name, fallback: .maps) == .maps, "Honor the configured default")
    }
    for name in ["instagram://app", "https://www.youtube.com/", "com.apple.maps?to=place",
                 "shortcuts://run-shortcut?name=Example", "castleam://daily", "Instagram.example",
                 "Youtube\u{0}Maps", "X\nMaps", "Maps/../", "Unknown", String(repeating: "a", count: 100)] {
      let result = ReturnApp.resolve(name, fallback: .instagram)
      check(result == .previous && result.routes.isEmpty, "Refuse non-app input")
      check(!MorningVisit(destination: result, autoReturn: true).autoReturn, "No implicit callback")
    }
  }

  static func scheduledVisit() async {
    Stub.reset()
    Stub.settings.enabled = true
    Stub.morning = job("claim", state: "running", day: today)
    Stub.latest = Stub.morning
    Stub.films = [film("unrelated")]
    let library = Library()
    let entry = MorningVisit(destination: .youtube, autoReturn: true)
    await library.beginVisit(entry)
    check(Stub.stateReads == 0 && library.deliveryPending, "Cold handoff waits for activation")
    library.activate()
    await until("scheduled claim") { library.working?.id == "claim" }
    check(library.visitFilm == nil && library.deliveryPending, "Wait for today's render")
    Stub.morning = job("claim", state: "ready", day: today, episode: "scheduled")
    Stub.latest = job("newer-manual", state: "ready", episode: "unrelated")
    Stub.films.append(film("scheduled"))
    await library.sync()
    checkFilm(library, entry, "scheduled")
    let reads = Stub.stateReads
    await library.beginVisit(entry)
    await library.retryVisit(entry.id)
    await library.play(film("jump"), from: 27)
    checkFilm(library, entry, "scheduled")
    check(Stub.created.isEmpty && Stub.stateReads == reads && !Stub.downloads.contains("jump"),
          "Duplicate handoffs, retries and sheet callbacks cannot interrupt a playing visit")
    await library.openDaily()
    check(library.playback?.id == "scheduled" && library.visit == nil && library.visitFilm == nil,
          "The normal shortcut must take over with an ordinary player")
    library.deactivate()
  }

  static func changedMorningEdition() async {
    for scenario in ["replay", "personal", "oldClose", "replacing"] {
      Stub.reset()
      Stub.settings.enabled = true
      let replay = scenario == "replay"
      Stub.settings.edition = replay ? "replay" : "personal"
      Stub.personal = personalMarket()
      var prior = scenario == "personal" ? film("prior") : personalFilm("prior")
      if scenario == "oldClose" { prior.asOf = "2025-10-29" }
      let selected = replay ? film("selected") : personalFilm("selected")
      Stub.films = [selected, prior]
      Stub.morning = job("scheduled", state: scenario == "replacing" ? "failed" : "ready",
                       day: today, episode: prior.id)
      let library = await activated()
      let pass = MorningPass(token: UUID().uuidString, filmID: nil, seconds: 0,
                            replacing: scenario == "replacing" ? true : nil)
      let visit = MorningVisit(destination: .instagram, pass: pass)
      await library.beginVisit(visit)
      checkFilm(library, visit, selected.id)
      let saved: Episode? = Library.read("interruptedMorningFilm")
      check(saved?.id == selected.id, "The resume record should refer to the selected market")
      library.clearInterruptedFilm()
      check(Stub.defaults.data(forKey: "interruptedMorningFilm") == nil
        && Stub.defaults.string(forKey: "interruptedMorningDay") == nil,
        "Clear the interrupted transcript after a terminal decision")
      library.endVisit(visit.id)
      if scenario != "replacing" {
        Notifications.deferred = .morning(today)
        await library.openReminder()
        check(library.playback?.id == prior.id, "An explicit alert still identifies its own film")
      }
      library.deactivate()
    }
    print("Changed market, changed date, interrupted recovery, cleanup and explicit reminders passed")
  }

  static func resumePinnedVisit() async {
    for source in ["ready", "running", "cached", "bundled"] {
      Stub.reset()
      let pinned = source == "bundled" ? Episode.included.first! : personalFilm("interrupted")
      let films = [film("new-manual"), film("new-scheduled"), personalFilm("interrupted")]
      Stub.settings.enabled = true
      Stub.morning = job("new-claim", state: "ready", day: today, episode: "new-scheduled")
      Stub.latest = job("new-render", state: "ready", episode: "new-manual")
      if source == "running" {
        Stub.morning = job("new-claim", state: "running", day: today)
        Stub.latest = Stub.morning
      }
      let offline = source == "cached" || source == "bundled"
      if offline {
        Stub.reject = true
        Library.save(films, "films")
        Library.save(Stub.settings, "options")
        Library.save(Stub.morning!, "morningJob")
      } else {
        Stub.films = films
      }
      let library = await activated()
      // Ordinary watch history and the visit pass can refer to different playback positions.
      library.watched(pinned, 21)
      let pass = MorningPass(token: UUID().uuidString, filmID: pinned.id, seconds: 7.125)
      let entry = MorningVisit(destination: .maps, pass: pass)
      await library.beginVisit(entry)
      checkFilm(library, entry, pinned.id, at: 7.125)
      check(library.connected == !offline && !library.visitNeedsNewReel && Stub.created.isEmpty,
            "Resume the \(source) film without waiting for or generating a replacement")
      library.endVisit(entry.id)
      if source == "ready" {
        await library.openDaily()
        check(library.playback?.id == "new-scheduled" && library.seekingChapter == 0,
              "The saved pass position belongs only to its film")
      }
      library.deactivate()
    }
  }

  static func resumePositionBounds() async {
    Stub.reset()
    let pinned = personalFilm("interrupted")
    Stub.films = [film("another"), pinned]
    let library = await activated()
    for seconds: Double in [0, -3, .nan, .infinity, -.infinity, pinned.duration + 60] {
      let pass = MorningPass(token: UUID().uuidString, filmID: pinned.id, seconds: seconds)
      let entry = MorningVisit(destination: .maps, pass: pass)
      await library.beginVisit(entry)
      // Compare IDs because a pass containing NaN does not necessarily equal itself.
      check(library.visit?.id == entry.id && library.visitFilm?.id == pinned.id
            && !library.deliveryPending && library.visitError == nil && library.playback == nil,
            "A bad timestamp must not change the pinned film")
      let position = library.seekingChapter
      if seconds.isFinite && seconds > pinned.duration {
        check(position > 0 && position < pinned.duration - 0.025,
              "Cap an overshoot before the player's end-of-reel threshold")
      } else {
        check(position == 0, "Restart invalid saved positions from zero")
      }
      library.endVisit(entry.id)
    }
    library.deactivate()
  }

  static func missingPinnedVisit() async {
    Stub.reset()
    Stub.settings.enabled = true
    Stub.films = [film("manual"), film("scheduled")]
    Stub.morning = job("new-claim", state: "ready", day: today, episode: "scheduled")
    Stub.latest = job("new-render", state: "ready", episode: "manual")
    let library = await activated()
    let pass = MorningPass(token: UUID().uuidString, filmID: "deleted", seconds: 7)
    let entry = MorningVisit(destination: .maps, pass: pass)
    await library.beginVisit(entry)
    check(library.connected && library.visit == entry && library.visitNeedsNewReel
          && library.visitError?.isEmpty == false && !library.deliveryPending,
          "Offer a replacement when a connected companion no longer has the pinned film")
    await library.resumeDelivery()
    await library.sync()
    check(library.visitFilm == nil && library.playback == nil && library.pendingPlay == nil
          && !library.deliveryPending && !library.taskProgress && Stub.created.isEmpty
          && !Stub.downloads.contains("deleted") && library.visitNeedsNewReel,
          "Missing metadata must not cause a retry loop, fallback movie or automatic render")
    library.endVisit(entry.id)
    checkEnded(library)
    library.deactivate()
  }

  static func replacedSchedule() async {
    for replacement in [false, true] {
      Stub.reset()
      Stub.settings.enabled = true
      Stub.morning = job("claimed", state: "running", day: today)
      Stub.latest = Stub.morning
      let library = await activated()
      let entry = MorningVisit(destination: .reddit)
      await library.beginVisit(entry)
      check(library.deliveryPending && library.visitFilm == nil, "A pending job owns this visit")
      Stub.morning = replacement ? job("different", state: "ready", day: today, episode: "other") : nil
      Stub.latest = job("later", state: "ready", episode: "other")
      Stub.films = [film("other")]
      await library.sync()
      check(library.visit == entry && library.visitFilm == nil && library.visitError != nil
            && !library.deliveryPending && Stub.created.isEmpty,
            "A missing or replaced morning claim must not autoplay another job (replaced = \(replacement))")
      library.endVisit(entry.id)
      library.deactivate()
    }
  }

  static func visitSelection() async {
    for scenario in ["fresh", "cached", "bundled", "offlineMissing", "preview", "yesterday", "disabled"] {
      Stub.reset()
      let entry = MorningVisit(destination: .maps, preview: scenario == "preview")
      var expected: String? = "matched"
      switch scenario {
      case "bundled":
        Stub.reject = true
        let bundle = Episode.included.first!
        check(bundle.replay && FileManager.default.fileExists(atPath: bundle.video.path),
              "The offline fixture must contain a genuine bundled replay")
        expected = bundle.id
      case "cached", "offlineMissing":
        Stub.reject = true
        Library.save(personalMarket(), "market")
        Library.save([film("wrong-provider"), personalFilm("matched")], "films")
        if scenario == "offlineMissing" {
          Stub.failedDownloads = ["matched"]
          expected = nil
        }
      case "preview":
        Stub.personal = personalMarket()
        expected = nil
      case "yesterday", "disabled":
        Stub.settings.enabled = scenario == "yesterday"
        let day = scenario == "yesterday" ? "2000-01-01" : today
        Stub.morning = job("other", state: "ready", day: day, episode: "wrong-provider")
        fallthrough
      default:
        Stub.personal = personalMarket()
        var earlier = personalFilm("old-close")
        earlier.asOf = Market.sample.previousDate
        Stub.films = [film("wrong-provider"), earlier, personalFilm("matched")]
      }
      let library = await activated()
      await library.beginVisit(entry)
      if let expected {
        checkFilm(library, entry, expected)
        if scenario == "cached" { check(library.personalIsSaved, "A cached close must stay labelled saved") }
      } else {
        check(library.visit == entry && library.visitError != nil && !library.deliveryPending
              && library.visitFilm == nil && library.playback == nil, "Expected a recoverable \(scenario) error")
        if scenario == "offlineMissing" {
          let reads = Stub.stateReads
          await library.retryVisit(UUID())
          check(Stub.stateReads == reads, "Ignore retry from an old session")
          Stub.failedDownloads = []
          await library.retryVisit(entry.id)
          checkFilm(library, entry, "matched")
        }
      }
      check(Stub.created.isEmpty && Stub.postCount == 0, "\(scenario) must not create a render or schedule")
      library.endVisit(entry.id)
      checkEnded(library)
      library.deactivate()
    }
  }

  static func visitRender() async {
    for stale in [false, true] {
      Stub.reset()
      Stub.personal = personalMarket(stale: stale)
      if stale { Stub.films = [personalFilm("stale")] }
      let library = await activated()
      let entry = MorningVisit(destination: .tiktok)
      await library.beginVisit(entry)
      await until("visit's own generation") { library.working?.id == "manual" }
      await library.beginVisit(entry)
      await library.retryVisit(entry.id)
      await library.sync()
      check(Stub.created.count == 1 && Stub.created.first?.edition == "personal" && library.deliveryPending,
            "Missing or stale personal data must start at most one visit job")
      Stub.films = [personalFilm("unrelated"), personalFilm("owned")]
      Stub.latest = job("manual", state: "ready", episode: "owned")
      await library.sync()
      checkFilm(library, entry, "owned")
      library.endVisit(entry.id)
      checkEnded(library)
      library.deactivate()
    }
  }

  static func visitRenderFailures() async {
    for mode in ["failed", "cancelled", "dropped", "replaced", "missing", "post"] {
      Stub.reset()
      Stub.personal = personalMarket()
      if mode == "post" { Stub.generationFailure = .init(error: "Fixture unavailable", code: "denied") }
      let library = await activated()
      let visit = MorningVisit(destination: .maps)
      await library.beginVisit(visit)
      await until("generate reply") { !library.taskProgress }
      Stub.films = [personalFilm("wrong")]
      switch mode {
      case "post": break
      case "dropped": Stub.latest = nil
      case "replaced": Stub.latest = job("different", state: "ready", episode: "wrong")
      case "missing": Stub.latest = job("manual", state: "ready", episode: "gone")
      default: Stub.latest = job("manual", state: mode)
      }
      await library.sync()
      check(Stub.created.count == 1 && !library.deliveryPending && library.visit == visit
            && library.visitError != nil && library.visitFilm == nil && library.playback == nil,
            "Generation \(mode) must report a recoverable error without falling back to another film")
      library.endVisit(visit.id)
      checkEnded(library)
      library.deactivate()
    }
  }

  static func skipGeneration() async {
    for inFlight in [true, false] {
      Stub.reset()
      Stub.personal = personalMarket()
      let gate = Gate()
      if inFlight { Stub.generating = gate }
      let library = await activated()
      let entry = MorningVisit(destination: .reddit)
      await library.beginVisit(entry)
      await until("pending render") { inFlight ? gate.entered : library.working?.running == true }
      library.endVisit(entry.id)
      gate.open()
      await until("accepted after skip") { !library.taskProgress }
      Stub.films = [personalFilm("later")]
      Stub.latest = job("manual", state: "ready", episode: "later")
      await library.sync()
      checkEnded(library)
      check(Stub.created.count == 1 && library.ready?.id == "later",
            "Skip should leave the render available without autoplay")
      library.deactivate()
    }
  }

  static func skipPending() async {
    for reading in [true, false] {
      Stub.reset()
      Stub.films = [film("target")]
      let library = await activated()
      let gate = Gate()
      if reading { Stub.reading = gate } else { Stub.downloading = gate }
      let entry = MorningVisit(destination: .twitter)
      let launch = Task { await library.beginVisit(entry) }
      await until("suspended visit") { gate.entered }
      library.endVisit(entry.id)
      gate.open()
      await launch.value
      await library.sync()
      checkEnded(library)
      check(library.banner == nil && Stub.created.isEmpty, "A skipped visit must remain quiet")
      library.deactivate()
    }
  }

  static func rapidVisits() async {
    Stub.reset()
    Stub.settings.enabled = true
    Stub.films = [film("preview"), film("scheduled")]
    Stub.morning = job("claimed", state: "ready", day: today, episode: "scheduled")
    let library = await activated()
    let gate = Gate()
    Stub.heldID = "scheduled"
    Stub.downloading = gate
    let first = MorningVisit(destination: .instagram)
    let second = MorningVisit(destination: .maps, preview: true)
    let launch = Task { await library.beginVisit(first) }
    await until("first handoff download") { gate.entered }
    await library.beginVisit(second)
    library.endVisit(first.id)
    await library.retryVisit(first.id)
    check(library.visit == second && library.visitFilm == nil, "A late dismissal must not cancel a new visit")
    gate.open()
    await launch.value
    await until("pending replacement") { library.visitFilm != nil || library.visitError != nil }
    checkFilm(library, second, "preview")
    check(Stub.created.isEmpty && Stub.postCount == 0, "The second preview leaves the schedule untouched")
    library.endVisit(second.id)
    Notifications.deferred = .morning(today)
    await library.openReminder()
    check(library.playback?.id == "scheduled" && library.visit == nil, "Reminder still reaches the normal player")
    library.deactivate()
  }
}

extension DeliveryTests {
  static func visitSheetsAndInbox() async {
    Stub.reset()
    let folder = URL.temporaryDirectory.appending(path: "castle-visit-" + UUID().uuidString)
    try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let item = Reference(link: "https://www.instagram.com/reel/sample_id/", look: "ink")
    try! Inbox.write(item, to: folder)
    Stub.inboxDirectory = folder
    let library = Library()
    let outer = UUID(), inner = UUID()
    library.openedSheet(outer)
    library.openedSheet(inner)
    library.page = .settings
    library.makingReel = true
    library.playback = film("old")
    library.deliveryBlocked = true
    let entry = MorningVisit(destination: .maps)
    await library.beginVisit(entry)
    library.activate()
    await until("cold visit under two sheets") { library.connected }
    check(!library.makingReel && library.playback == nil && library.deliveryPending,
          "The visit should retire the old composer and player")
    library.closedSheet(inner)
    await library.resumeDelivery()
    await library.drain()
    check(library.visitFilm == nil && library.deliveryPending && Stub.inboxReads == 0,
          "Wait for the outer sheet before playback or processing incoming shares")
    library.closedSheet(outer)
    await until("last sheet dismissal") { library.visitFilm != nil }
    checkFilm(library, entry, "morning")
    await library.drain()
    check(Stub.inboxReads == 0 && library.references.isEmpty && library.page == .settings
          && (try! Inbox.pending(in: folder)).map(\.id) == [item.id],
          "The handoff must preserve the pending inbox item and previous tab")
    library.endVisit(entry.id)
    await until("automatic inbox import after visit") { !library.references.isEmpty }
    check(library.references.map(\.id) == [item.id] && library.makingReel
          && (try! Inbox.pending(in: folder)).isEmpty, "Process the pending share after returning")
    library.saveOptions(immediate: true) // Cancel the delayed write before resetting the stub.
    library.deactivate()
  }

  static func interruptedInbox() async {
    enum Interruption { case background, visit, secondShare }
    for interruption in [Interruption.background, .visit, .secondShare] {
      Stub.reset()
      let folder = URL.temporaryDirectory.appending(path: "castle-inbox-" + UUID().uuidString)
      try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      defer { try? FileManager.default.removeItem(at: folder) }
      Stub.inboxDirectory = folder
      let library = await activated()
      await until("initial inbox check") { Stub.inboxReads == 1 }
      let gate = Gate()
      Stub.analysing = gate
      let short = Reference.bookmark("https://youtu.be/FvZKVLYIgro", look: "auto")!
      try! Inbox.write(short, to: folder)
      // The task started after dismissing a sheet isn't owned by the activation timer.
      let processing = Task { await library.drain() }
      await until("YouTube analysis") { gate.entered }
      let visit = MorningVisit(destination: .instagram)
      let next = Reference(link: "https://www.instagram.com/reel/sample_id/", look: "ink")
      if interruption == .visit {
        await library.beginVisit(visit)
        checkFilm(library, visit, "morning")
      } else {
        library.deactivate()
        if interruption == .secondShare {
          try! Inbox.write(next, to: folder)
          Notifications.checkedPlan = nil
          library.activate()
          await until("reopened with another share") { Notifications.checkedPlan != nil }
          await library.drain()
        }
      }
      gate.open()
      await processing.value
      if interruption != .secondShare {
        check(library.references.isEmpty && library.inspected == nil
              && (try! Inbox.pending(in: folder)).map(\.id) == [short.id],
              "An interrupted analysis must leave its share queued during \(interruption)")
        if interruption == .visit { library.endVisit(visit.id) } else { library.activate() }
      }
      await until("deferred inbox import after \(interruption)") {
        (try! Inbox.pending(in: folder)).isEmpty
      }
      let expected = interruption == .secondShare ? [next.id, short.id] : [short.id]
      check(library.references.map(\.id) == expected && library.inspected?.id == short.id,
            "Process every queued share once after \(interruption)")
      library.saveOptions(immediate: true)
      library.deactivate()
    }
  }

  static func visitBackground() async {
    for returnEarly in [false, true] {
      Stub.reset()
      let gate = Gate()
      Stub.downloading = gate
      let library = Library()
      let entry = MorningVisit(destination: .instagram)
      await library.beginVisit(entry)
      library.activate()
      await until("initial visit download") { gate.entered && library.pendingPlay != nil }
      library.deactivate()
      if returnEarly {
        library.activate()
        await until("return before cancelled download finishes") { Stub.stateReads >= 2 }
      }
      gate.open()
      if !returnEarly {
        await until("background cancellation") { library.pendingPlay == nil }
        check(library.deliveryPending && library.visit == entry && library.visitFilm == nil
              && library.playback == nil && library.visitError == nil, "Never autoplay in the background")
        library.activate()
      }
      await until("foreground visit retry") { library.visitFilm != nil || library.visitError != nil }
      checkFilm(library, entry, "morning")
      check(Stub.downloads == ["morning", "morning"], "Exactly one retry after activation cancellation")
      library.endVisit(entry.id)
      library.deactivate()
    }
  }

  static func visitDayChange() async {
    // Test process only. Simulate travelling across the date line without changing the system clock.
    func zone(_ name: String?) {
      if let name { setenv("TZ", name, 1) } else { unsetenv("TZ") }
      tzset()
      NSTimeZone.resetSystemTimeZone()
    }
    let original = getenv("TZ").map { String(cString: $0) }
    defer { zone(original) }
    for downloading in [false, true] {
      Stub.reset()
      zone("Etc/GMT+12")
      let entry = MorningVisit(destination: .maps)
      let library = await activated()
      if downloading {
        let gate = Gate()
        Stub.downloading = gate
        let task = Task { await library.beginVisit(entry) }
        await until("visit crossing midnight") { gate.entered }
        zone("Pacific/Kiritimati")
        gate.open()
        await task.value
      } else {
        await library.beginVisit(entry)
        checkFilm(library, entry, "morning")
        library.deactivate()
        zone("Pacific/Kiritimati")
        library.activate()
      }
      precondition(entry.day != DeliveryRequest.localDay())
      checkEnded(library)
      await library.beginVisit(entry)
      checkEnded(library)
      await library.sync()
      let fresh = MorningVisit(destination: .youtube)
      await library.beginVisit(fresh)
      checkFilm(library, fresh, "morning")
      library.endVisit(fresh.id)
      library.deactivate()
    }
  }
}
