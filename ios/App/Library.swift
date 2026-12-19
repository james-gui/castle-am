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
  #if CASTLE_DELIVERY_TESTS
    private typealias Service = Stub
    private typealias LocalStore = Memory
    private static func sharedInbox() throws -> URL { try Stub.inbox() }
  #else
    private typealias Service = Companion
    private typealias LocalStore = UserDefaults
    private static func sharedInbox() throws -> URL { try Inbox.folder() }
  #endif
  #if CASTLE_PHONE
    @Published private(set) var importingBrief = false
    @Published private(set) var dailyFolder: PhoneFolder?
    @Published private(set) var folderIssue: String?
    @Published private(set) var folderCheck: Date?
    @Published private(set) var savedStyle: PhoneStyle?
    private var checkedForDelivery = false
  #endif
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
  @Published private(set) var visit: MorningVisit?
  @Published private(set) var visitFilm: Episode?
  @Published private(set) var visitError: String?
  @Published private(set) var visitNeedsNewReel = false
  @Published private(set) var reminderIssue: String?
  @Published private(set) var wantsReminder = false
  @Published private var delivery: DeliveryRequest?
  var deliveryPending: Bool { delivery != nil }
  private var sheets = Set<UUID>()
  var deliveryBlocked = false
  func openedSheet(_ key: UUID) { sheets.insert(key) }
  func closedSheet(_ key: UUID) {
    sheets.remove(key)
    if deliveryPending { Task { await resumeDelivery() } }
  }
  private var toast: Task<Void, Never>?
  private var debounce: Task<Void, Never>?
  private var uploading: Task<Void, Never>?
  private var fetching: Task<Void, Never>?
  private var timer: Task<Void, Never>?
  private var polling: Task<Void, Never>?
  private var retry: Task<Void, Never>?
  private var active = false
  private var handlingQueue = false
  private var drainRequested = false
  private var firstConnection = true
  private var morningJob: Job?
  private var retries = 0
  private var revision = 0
  private var currentRoute = false
  private var playRevision = UUID()
  private var visitJobID: String?

  init() {
    let defaults = LocalStore.standard
    let savedOptions: Options = Self.read("options") ?? Options()
    options = savedOptions
    #if CASTLE_PHONE
      // The phone schedule controls only this device’s optional notification.
      wantsReminder = true
    #else
      // Older versions always scheduled an alert alongside an enabled render.
      wantsReminder = defaults.object(forKey: "notifyForMorning") as? Bool ?? savedOptions.enabled
    #endif
    references = Self.read("references") ?? []
    activeMix = defaults.bool(forKey: "activeMix")
    #if CASTLE_PHONE
      dailyFolder = Self.read("dailyFolder")
      if dailyFolder != nil { savedStyle = Self.read("savedPhoneStyle") }
      if let edition = PhoneEdition.load() {
        personal = edition.market
        films = [edition.episode]
      }
    #else
      if let saved: Market = Self.read("market"), saved.hasDailyCloses { personal = saved }
      films = Self.read("films") ?? []
      morningJob = Self.read("morningJob")
    #endif
    usePrivacy = defaults.bool(forKey: "privacy")
    if defaults.bool(forKey: "schedulePending") { deliveryError = pendingMessage }
    lastID = defaults.string(forKey: "lastID")
    if let id = lastID, let t = defaults.object(forKey: "lastProgress") as? Double, t > 0 {
      savedTimes[id] = t
    }
  }
  static func read<T: Decodable>(_ key: String) -> T? {
    guard let data = LocalStore.standard.data(forKey: key) else { return nil }
    return try? JSONDecoder().decode(T.self, from: data)
  }
  static func save<T: Encodable>(_ value: T, _ key: String) {
    if let data = try? JSONEncoder().encode(value) { LocalStore.standard.set(data, forKey: key) }
  }
  var current: Market { options.edition == "personal" ? personal ?? Market.sample : Market.sample }
  // A valid price history can still be an old snapshot. Only the companion can
  // confirm freshness, so an offline relaunch must never imply a live check.
  var personalIsSaved: Bool {
    guard let personal else { return false }
    return !connected || personal.stale || !issue.isEmpty
  }
  var closeLabel: String { personalIsSaved ? "Saved close" : "Latest close" }
  var renderOptions: Options {
    var chosen = options
    // The first screen shows the bundled replay until a personal close is available.
    if current.replay { chosen.edition = "replay" }
    return chosen
  }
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
  var pendingSync: Bool { LocalStore.standard.bool(forKey: "pendingSync") }
  func announce(_ text: String) {
    toast?.cancel()
    withAnimation { banner = text }
    toast = Task {
      try? await Task.sleep(for: .seconds(text.count > 75 ? 6 : 3))
      if !Task.isCancelled { withAnimation { banner = nil } }
    }
  }
  private var pendingMessage: String {
    options.enabled
      ? "Schedule saved here. The Mac hasn’t confirmed the morning render."
      : "Schedule off here. Your Mac may still make reels until the change syncs."
  }
  func saveOptions(immediate: Bool = false) {
    revision += 1
    Self.save(options, "options")
    LocalStore.standard.set(activeMix, forKey: "activeMix")
    #if !CASTLE_PHONE
      LocalStore.standard.set(true, forKey: "pendingSync")
      debounce?.cancel()
      guard !immediate else { return }
      debounce = Task {
        try? await Task.sleep(for: .milliseconds(260))
        if !Task.isCancelled { await uploadOptions() }
      }
    #endif
  }
  func saveSchedule(_ candidate: Options, sendReminder: Bool = true) async {
    options = candidate
    reminderIssue = nil
    #if !CASTLE_PHONE
      wantsReminder = sendReminder
      LocalStore.standard.set(sendReminder, forKey: "notifyForMorning")
    #endif
    #if CASTLE_PHONE
      saveOptions(immediate: true)
    #else
      LocalStore.standard.set(true, forKey: "schedulePending")
      saveOptions(immediate: true)
      await uploadOptions()
    #endif
  }
  private func uploadOptions() async {
    if let uploading { return await uploading.value }
    // Never cancel an in-flight POST. An older request could otherwise finish last on the Mac.
    let writer = Task {
      defer { uploading = nil }
      while pendingSync {
        let version = revision
        do {
          try await Service.post("settings", options)
        } catch {
          if version != revision { continue }
          let failure = error as? Companion.Failure
          if error is URLError || failure?.code == "offline" { connected = false }
          if options.enabled || LocalStore.standard.bool(forKey: "schedulePending") {
            let detail = failure.flatMap { $0.code == "offline" ? nil : $0.error }
            deliveryError = pendingMessage + (detail.map { " " + $0 } ?? "")
          }
          return
        }
        guard version == revision else { continue }
        LocalStore.standard.set(false, forKey: "pendingSync")
        LocalStore.standard.set(false, forKey: "schedulePending")
        deliveryError = nil
        connected = true
      }
    }
    uploading = writer
    await writer.value
  }
  func pick(_ look: SharedLook) {
    activeMix = false
    options.style = .preset(look)
    saveOptions()
  }
  func activate() {
    active = true
    if let visit, !visit.preview, visit.day != DeliveryRequest.localDay() { endVisit(visit.id) }
    if let day = LocalStore.standard.string(forKey: "interruptedMorningDay"),
      day != DeliveryRequest.localDay()
    {
      clearInterruptedFilm()
    }
    timer?.cancel()
    timer = Task {
      if Notifications.deferred != nil { await openReminder() } else { await sync() }
      guard !Task.isCancelled else { return }
      let plan = options.notificationPlan(sendReminder: wantsReminder)
      let issue = await Notifications.reminderIssue(for: plan)
      guard !Task.isCancelled else { return }
      if plan == options.notificationPlan(sendReminder: wantsReminder) { reminderIssue = issue }
      if !deliveryPending && playback == nil && visit == nil { await drain() }
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(refreshing ? 3 : 18))
        guard !Task.isCancelled else { return }
        if !running && playback == nil { await sync() }
      }
    }
  }
  func deactivate() {
    active = false
    timer?.cancel()
    timer = nil
    polling?.cancel()
    retry?.cancel()
    retry = nil
  }
  func sync() async {
    #if !CASTLE_PHONE
      // An activation, notification and URL can all arrive on the same run-loop turn.
      if let fetching {
        await fetching.value
      } else {
        let reader = Task {
          defer { fetching = nil }
          await fetchState()
        }
        fetching = reader
        await reader.value
      }
    #endif
    await resumeDelivery()
  }
  private func fetchState() async {
    let priorID = working?.id
    do {
      let state: Companion.State = try await Service.get("state", timeout: 4)
      connected = true
      let invalidClose = state.personal?.hasDailyCloses == false
      if let market = state.personal, !invalidClose {
        personal = market
        Self.save(market, "market")
      }
      let before = films.first?.id
      films = state.episodes
      Self.save(films, "films")
      if let item = films.first, before != item.id || firstConnection {
        Task { _ = try? await Service.download(item, video: true) }
      }
      refreshing = state.refreshing
      if invalidClose {
        issue = "Missing a trading close. Refresh prices on your Mac."
      } else if state.personal == nil && personal != nil && state.issue.isEmpty {
        issue = "Showing the close saved on this device. Refresh prices to check for updates."
      } else {
        issue = state.issue
      }
      morningJob = state.morningJob?.trigger == "morning" ? state.morningJob : nil
      if let morningJob {
        Self.save(morningJob, "morningJob")
      } else {
        LocalStore.standard.removeObject(forKey: "morningJob")
      }
      // Adopt the Mac’s rendering choices once, even without a morning schedule.
      // A local edit may already be visible before its save callback runs.
      if firstConnection && !pendingSync && options == Options()
        && Self.read("options") as Options? == nil
      {
        options = state.settings
        // Keep this device’s reminder choice explicit across legacy migration.
        LocalStore.standard.set(wantsReminder, forKey: "notifyForMorning")
        Self.save(options, "options")
      }
      firstConnection = false
      // A slower state request must not erase a job just returned by POST /generate.
      if priorID == working?.id || state.job?.id == working?.id { receiveJob(state.job) }
      if pendingSync { await uploadOptions() }
    } catch is CancellationError {} catch {
      if !Task.isCancelled {
        connected = false
        refreshing = false
        if priorID == working?.id { working = nil }
      }
    }
  }
  var marketCheckSummary: String {
    #if CASTLE_PHONE
      if let personal {
        let status =
          dailyFolder != nil
          ? (folderIssue ?? "Your daily folder is checked before each new morning reel.")
          : "Import a new brief to update prices and reporting."
        return "Saved close · " + dateLabel(personal.asOf) + ". " + status
      }
    #endif
    if !connected { return Companion.offline }
    if !issue.isEmpty { return issue }
    guard let personal else { return "No market close is available yet. Try again in a minute." }
    if personal.stale {
      return personal.notice.isEmpty ? "Showing the last saved close." : personal.notice
    }
    let count = personal.news.count
    return "Checked " + dateLabel(personal.asOf) + " close  ·  \(count) "
      + (count == 1 ? "article" : "articles")
  }
  @discardableResult func refreshPrices() async -> String? {
    guard !refreshing else { return nil }
    do {
      refreshing = true
      try await Service.post("refresh", [String: String]())
      // A state request made before POST can contain the old close and idle status.
      if let fetching { await fetching.value }
      await sync()
      return connected ? nil : Companion.offline
    } catch {
      refreshing = false
      if error is URLError || (error as? Companion.Failure)?.code == "offline" { connected = false }
      return Companion.message(error)
    }
  }
  func generate(autoplay: Bool = false) {
    guard !running else { return }
    taskProgress = true
    generationError = nil
    ready = nil
    let chosen = renderOptions
    let origin = delivery
    Task {
      do {
        let job: Job = try await Service.get("generate", body: JSONEncoder().encode(chosen))
        if autoplay && origin != nil && delivery == origin { delivery = .generated(job.id) }
        connected = true
        working = job
        taskProgress = false
        if job.running {
          watchJob()
        } else {
          if let error = job.error, !autoplay {
            generationError = error
            announce(error)
          }
          await sync()
        }
      } catch {
        taskProgress = false
        generationError = Companion.message(error)
        if autoplay && delivery == origin {
          clearDelivery(Companion.message(error))
        } else {
          announce(Companion.message(error))
        }
        await sync()
      }
    }
  }
  func cancel() async {
    guard let task = working, task.running else { return }
    do {
      try await Service.post("cancel", ["id": task.id])
      announce("Stopping render…")
    } catch { announce(Companion.message(error)) }
  }
  private func receiveJob(_ job: Job?) {
    let previous = working
    working = job
    if let job, job.running {
      ready = nil
      generationError = nil
      watchJob()
      return
    }
    guard let previous, previous.running, !deliveryPending else { return }
    guard let job, previous.id == job.id else {
      announce("The Mac stopped rendering. Check your saved reels.")
      return
    }
    switch job.status {
    case "ready":
      ready = films.first { $0.id == job.episode }
    case "cancelled":
      announce("Render cancelled")
    default:
      let message = job.error ?? "Rendering stopped. Try again."
      generationError = message
      announce(message)
    }
  }
  private func watchJob() {
    guard active, polling == nil else { return }
    polling = Task {
      defer {
        polling = nil
        if active && working?.running == true { watchJob() }
      }
      var fails = 0
      while active && !Task.isCancelled, let prior = working, prior.running {
        do {
          try await Task.sleep(for: .milliseconds(700))
          let reply: Companion.Status = try await Service.get("job")
          guard !Task.isCancelled, prior.id == working?.id else { continue }
          fails = 0
          if let job = reply.job, job.id == prior.id && job.running {
            working = job
          } else {
            // A scheduled render can begin as soon as a manual one ends. Keep watching
            // the new ID and use the atomic state snapshot for terminal results.
            await sync()
          }
        } catch {
          guard !Task.isCancelled else { return }
          fails += 1
          if fails >= 3 {
            await sync()
            if !connected {
              generationError = Companion.offline
              announce(Companion.offline)
            }
            fails = 0
          }
        }
      }
    }
  }
  func removeEpisode(_ episode: Episode) async {
    guard episode.bundledFolder == nil else { return }
    do {
      #if CASTLE_PHONE
        guard !importingBrief, films.first?.id == episode.id else { return }
        try PhoneEdition.remove(episode)
        disconnectFolder()
        personal = nil
        options.edition = "replay"
        saveOptions()
      #else
        try await Service.post("delete", ["id": episode.id])
      #endif
      if ready?.id == episode.id { ready = nil }
      try? FileManager.default.removeItem(at: episode.localFolder)
      films.removeAll { $0.id == episode.id }
      if let saved: Episode = Self.read("interruptedMorningFilm"), saved.id == episode.id {
        clearInterruptedFilm()
      }
      Self.save(films, "films")
      announce("Reel removed")
    } catch { announce(Companion.message(error)) }
  }
  #if CASTLE_PHONE
    func importBrief(from source: URL) async throws {
      guard !importingBrief else { throw PhoneEdition.Issue.invalid }
      importingBrief = true
      defer { finishImport() }
      let packet = try await PhoneEdition.install(from: source)
      accept(packet, select: true)
    }

    func didSaveStyle(_ preset: PhoneStyle, in folder: PhoneFolder) {
      guard dailyFolder == folder else { return }
      savedStyle = preset
      Self.save(preset, "savedPhoneStyle")
    }

    func connectFolder(_ folder: PhoneFolder) async {
      guard !importingBrief else { return }
      selectFolder(folder)
      await updateFromFolder(select: true)
    }

    // A failed first sync should be fixable without skipping the morning or
    // changing the return destination. The retry owns the only provider read.
    var canRepairVisitFolder: Bool {
      guard let visit, !visit.preview, visitError != nil, !visitNeedsNewReel,
        visit.pass?.filmID == nil, options.edition == "personal", dailyFolder != nil
      else { return false }
      return personal == nil && !importingBrief && !deliveryPending
    }

    func repairVisitFolder(_ id: UUID, with folder: PhoneFolder) async {
      guard visit?.id == id, canRepairVisitFolder else { return }
      selectFolder(folder)
      await retryVisit(id)
    }

    private func selectFolder(_ folder: PhoneFolder) {
      if folder != dailyFolder {
        savedStyle = nil
        LocalStore.standard.removeObject(forKey: "savedPhoneStyle")
      }
      dailyFolder = folder
      folderCheck = nil
      if personal == nil && options.edition != "personal" {
        // An empty folder may get its first edition after setup has finished.
        options.edition = "personal"
        saveOptions()
      }
      Self.save(folder, "dailyFolder")
    }

    func disconnectFolder() {
      guard !importingBrief else { return }
      dailyFolder = nil
      savedStyle = nil
      LocalStore.standard.removeObject(forKey: "savedPhoneStyle")
      folderCheck = nil
      folderIssue = nil
      LocalStore.standard.removeObject(forKey: "dailyFolder")
    }

    func updateFromFolder(select: Bool = false, for request: DeliveryRequest? = nil) async {
      guard !importingBrief, let dailyFolder else { return }
      importingBrief = true
      defer { finishImport() }
      do {
        let data = try await dailyFolder.latest(wait: request == nil ? .seconds(12) : .seconds(3))
        if let request, delivery != request { return }
        let packet = try await PhoneEdition.install(data, newerOnly: true)
        accept(packet, select: select)
        folderIssue = nil
        folderCheck = Date()
      } catch is CancellationError {
        checkedForDelivery = false
      } catch {
        folderIssue =
          (error as? PhoneFolder.Issue)?.errorDescription
          ?? (error as? PhoneEdition.Issue)?.errorDescription
          ?? "Can’t open the daily folder. Check Files or choose the folder again."
      }
    }

    private func finishImport() {
      importingBrief = false
      if deliveryPending && !currentRoute { Task { await resumeDelivery() } }
    }

    private func accept(_ packet: PhoneEdition, select: Bool) {
      personal = packet.market
      films = [packet.episode]
      ready = nil
      if select {
        options.edition = "personal"
      }
      if select && savedStyle == nil && !activeMix && !makingReel {
        options.style = packet.episode.style
        options.length = packet.episode.length
        options.music = packet.episode.music
        options.voice = packet.episode.voice
        activeMix = false
      }
      if select { saveOptions() }
      let pinned = try? MorningGate.device.pending()?.filmID
      PhoneEdition.prune(keeping: [packet.episode.id, pinned, visitFilm?.id, playback?.id])
    }
  #endif
  func openReminder() async {
    guard let request = Notifications.deferred else { return }
    Notifications.deferred = nil
    await queueDelivery(request)
  }
  func openDaily() async { await queueDelivery(.shortcut) }

  /// A first open uses the same playback, job polling and cancellation rules
  /// as a notification, with its own return destination and a single film.
  func beginVisit(_ entry: MorningVisit) async {
    guard entry.preview || entry.day == DeliveryRequest.localDay() else { return }
    guard visit?.id != entry.id else { return }
    clearDelivery()
    // Let the visit start immediately, even while an earlier download finishes.
    playRevision = UUID()
    pendingPlay = nil
    visit = entry
    visitError = nil
    visitNeedsNewReel = false
    visitJobID = nil
    visitFilm = nil
    ready = nil
    banner = nil
    makingReel = false
    playback = nil
    deliveryBlocked = false
    await queueDelivery(.firstOpen(entry.id))
  }
  /// A voluntary resume is still one linear viewing. It stays in Castle at
  /// the end, even if a subsequent app-triggered visit would switch back.
  func resumeFromCard(_ shown: MorningPass) async {
    guard active, visit == nil, playback == nil, !deliveryPending, pendingPlay == nil,
      shown.filmID != nil else { return }
    do {
      guard let pass = try MorningGate.device.recoverHandoff(resuming: true, matching: shown.token)
      else { return }
      await beginVisit(MorningVisit(destination: .previous, pass: pass, inApp: true))
    } catch {
      announce("Couldn’t resume. Try again in Settings → " + MorningVisit.preferenceTitle + ".")
    }
  }

  func retryVisit(_ id: UUID) async {
    guard visit?.id == id, visitFilm == nil, !visitNeedsNewReel, !deliveryPending else { return }
    visitError = nil
    visitNeedsNewReel = false
    visitJobID = nil
    await queueDelivery(.firstOpen(id))
  }
  func stopVisitDelivery(_ id: UUID) {
    guard visit?.id == id else { return }
    clearDelivery()
  }
  /// Exit to the portfolio without confirming a watch or returning to another app.
  /// The next selected app still has to resume the same day and movie.
  func pauseVisit(_ id: UUID) {
    guard let visit, visit.id == id, !visit.preview, visit.pass != nil else { return }
    endVisit(id)
    page = .portfolio
  }

  func endVisit(_ id: UUID) {
    guard visit?.id == id else { return }
    clearDelivery()
    visitFilm = nil
    visitError = nil
    visitNeedsNewReel = false
    visit = nil
    visitJobID = nil
    deliveryBlocked = false
    // A share can arrive while the brief owns the screen. Let any replacing
    // intent install its route before attempting to present the composer.
    Task { [weak self] in
      guard let self, self.active, self.visit == nil, !self.deliveryPending,
        self.playback == nil, !self.makingReel, !self.deliveryBlocked, self.sheets.isEmpty
      else { return }
      await self.drain()
    }
  }
  func clearInterruptedFilm() {
    LocalStore.standard.removeObject(forKey: "interruptedMorningFilm")
    LocalStore.standard.removeObject(forKey: "interruptedMorningDay")
    #if CASTLE_PHONE
      if !importingBrief { PhoneEdition.prune(keeping: [films.first?.id, playback?.id]) }
    #endif
  }

  @discardableResult
  func replaceVisitFilm(_ id: UUID) -> Bool {
    guard let visit, visit.id == id, visitNeedsNewReel else { return false }
    if let pass = visit.pass {
      guard visit.day == DeliveryRequest.localDay(),
        (try? MorningGate.device.replaceMissing(pass)) == true
      else { return false }
      clearInterruptedFilm()
    }
    endVisit(id)
    page = .reels
    makingReel = connected
    return true
  }
  private func queueDelivery(_ request: DeliveryRequest) async {
    if let visit, request != .firstOpen(visit.id) { endVisit(visit.id) }
    guard request != delivery else { return }
    if request == .shortcut, case .generated = delivery { return }
    clearDelivery()
    delivery = request
    if active { await sync() }
  }
  private func clearDelivery(_ message: String? = nil) {
    #if CASTLE_PHONE
      checkedForDelivery = false
    #endif
    delivery = nil
    retry?.cancel()
    retry = nil
    retries = 0
    if let message {
      if visit != nil { visitError = message } else { announce(message) }
    }
  }
  private func retryDelivery() {
    guard retry == nil else { return }
    retries += 1
    retry = Task {
      do { try await Task.sleep(for: .seconds(1)) } catch { return }
      retry = nil
      if active && deliveryPending { await sync() }
    }
  }
  private func openSelectedFilm(_ visit: MorningVisit, request: DeliveryRequest) async {
    if let film = preferred, visit.preview || current.replay || !connected || !personalIsSaved {
      await play(film, request: request)
    } else if visit.preview {
      visitNeedsNewReel = true
      clearDelivery("There’s no reel for this close yet. Create one in Reels and try again.")
    } else if !connected {
      clearDelivery(Companion.offline)
    } else if !running {
      generate(autoplay: true)
    }
  }

  func resumeDelivery() async {
    if let visit, !visit.preview, visit.day != DeliveryRequest.localDay() {
      endVisit(visit.id)
      return
    }
    guard active, !deliveryBlocked, sheets.isEmpty, !makingReel, !currentRoute, fetching == nil,
      playback == nil, pendingPlay == nil, let request = delivery
    else { return }
    #if CASTLE_PHONE
      guard !importingBrief else { return }
    #endif
    currentRoute = true
    defer {
      currentRoute = false
      // A fast foreground return may have tried to resume while this route
      // was still waiting for cancellation. Give the same request another turn.
      if active && deliveryPending && (Task.isCancelled || delivery != request) {
        Task { await resumeDelivery() }
      }
    }
    if visit == nil { page = .reels }
    #if CASTLE_PHONE
      // A replay, preview, or resumed visit always keeps its original movie.
      if dailyFolder != nil, !checkedForDelivery, options.edition == "personal",
        request != .preview, visit?.preview != true, visit?.pass?.filmID == nil
      {
        checkedForDelivery = true
        await updateFromFolder(for: request)
        guard active, !Task.isCancelled, delivery == request, sheets.isEmpty,
          !deliveryBlocked, playback == nil
        else { return }
      }
      if options.edition == "personal", checkedForDelivery, let folderIssue, personal == nil {
        // Never substitute the historical Amazon replay for a missing personal update.
        clearDelivery(folderIssue)
        return
      }
    #endif
    let today = DeliveryRequest.localDay()
    let target: Job?
    switch request {
    case .firstOpen(let id):
      guard let visit, visit.id == id else {
        clearDelivery()
        return
      }
      if let pass = visit.pass, let filmID = pass.filmID {
        // A second chosen app can trigger a resume after the Mac has made a
        // different film. The timestamp belongs only to the pinned edition.
        let cached: Episode? = Self.read("interruptedMorningFilm")
        let saved = cached.flatMap {
          $0.id == filmID && FileManager.default.fileExists(atPath: $0.video.path) ? $0 : nil
        }
        guard let film = all.first(where: { $0.id == filmID }) ?? saved else {
          #if CASTLE_PHONE
            visitNeedsNewReel = true
            clearDelivery("The reel you started is no longer saved. Choose a new brief in Reels.")
          #else
            visitNeedsNewReel = connected
            clearDelivery(
              connected ? "The reel you started is no longer available." : Companion.offline)
          #endif
          return
        }
        let offset = pass.seconds.isFinite ? max(0, min(pass.seconds, film.duration - 0.25)) : 0
        await play(film, from: offset, request: request)
        return
      }
      if let visitJobID {
        // The scheduled render can be replaced while we poll or download.
        // Only a fresh, explicit retry may adopt its replacement.
        guard let scheduled = morningJob, scheduled.id == visitJobID, scheduled.alertDate == today
        else {
          clearDelivery("This morning’s render changed. Retry to check the latest reel.")
          return
        }
        target = scheduled
      } else if !visit.preview, visit.pass?.replacing != true, options.enabled,
        let scheduled = morningJob,
        scheduled.alertDate == today
      {
        visitJobID = scheduled.id
        target = scheduled
      } else {
        await openSelectedFilm(visit, request: request)
        return
      }
    case .preview:
      // Preview alerts never start a render or alter the daily schedule.
      if let film = preferred ?? Episode.included.first {
        await play(film, request: request)
      } else {
        clearDelivery("No preview is available.")
      }
      return
    case .shortcut:
      if options.enabled && morningJob?.alertDate == today {
        target = morningJob
      } else {
        if let film = preferred {
          await play(film, request: request)
        } else if taskProgress {
          return
        } else if connected && !running {
          generate(autoplay: true)
        } else {
          clearDelivery("No current reel yet. Open a saved reel below.")
        }
        return
      }
    case .morning(let day):
      #if CASTLE_PHONE
        if let film = preferred {
          await play(film, request: request)
        } else {
          clearDelivery("No saved brief is available. Check Market data.")
        }
        return
      #else
        guard morningJob?.alertDate == day else {
          // A late Mac may need one scheduler tick after the current manual render.
          if connected && options.enabled && day == today {
            if running { return }
            if retries < 3 {
              retryDelivery()
              return
            }
          }
          clearDelivery(
            connected
              ? "No reel was made for this reminder. Check your morning schedule or make a new reel."
              : "Reconnect to your Mac to open this morning’s reel.")
          return
        }
        target = morningJob
      #endif
    case .generated(let id):
      target = working?.id == id ? working : nil
    }
    guard let job = target else {
      clearDelivery("The requested render is no longer active. Check your saved reels.")
      return
    }
    if job.running {
      if !connected { clearDelivery(Companion.offline) }
      return
    }
    guard job.status == "ready", let id = job.episode,
      let film = films.first(where: { $0.id == id })
    else {
      // A scheduled claim survives failure and deletion until tomorrow. Retrying
      // that same job would always return this error.
      if visitJobID == job.id { visitNeedsNewReel = true }
      clearDelivery(
        job.error
          ?? (job.status == "cancelled"
            ? "Render cancelled." : "This reel is unavailable. Open Reels to make a new one."))
      return
    }
    // A scheduled job belongs to the settings at render time. An automatic
    // first open must respect a later change of edition or trading day.
    if let visit, visitJobID == job.id,
      film.provider != current.provider || film.asOf != current.asOf
    {
      visitJobID = nil
      await openSelectedFilm(visit, request: request)
      return
    }
    await play(film, request: request)
  }
  func play(_ episode: Episode, from time: Double = 0, request: DeliveryRequest? = nil) async {
    guard pendingPlay == nil, request != nil || visit == nil else { return }
    if request == nil { clearDelivery() }
    let activeRevision = playRevision
    pendingPlay = episode.id
    defer {
      if activeRevision == playRevision {
        pendingPlay = nil
        if deliveryPending && delivery != request { Task { await resumeDelivery() } }
      }
    }
    do {
      _ = try await Service.download(episode, video: true)
      guard activeRevision == playRevision, delivery == request, request != nil || visit == nil
      else { return }
      if request != nil {
        guard active, !deliveryBlocked, sheets.isEmpty, !makingReel else { return }
        if let visit, !visit.preview, visit.day != DeliveryRequest.localDay() {
          endVisit(visit.id)
          return
        }
        if let visit, !visit.preview, visit.pass?.filmID == nil,
          episode.provider != current.provider || episode.asOf != current.asOf
        {
          clearDelivery("Your portfolio changed. Retry to open the matching close.")
          return
        }
        clearDelivery()
      }
      seekingChapter = time
      if let visit {
        if visit.pass != nil {
          Self.save(episode, "interruptedMorningFilm")
          LocalStore.standard.set(visit.day, forKey: "interruptedMorningDay")
        }
        visitFilm = episode
      } else {
        playback = episode
      }
      ready = nil
    } catch {
      // A scene change cancels the activation task. Keep its alert pending
      // until the new scene is active, without reporting a connection error.
      if request != nil && Task.isCancelled { return }
      if activeRevision == playRevision && delivery == request && (active || request == nil) {
        clearDelivery(Companion.message(error))
      }
    }
  }
  func watched(_ item: Episode, _ pos: Double) {
    lastID = item.id
    savedTimes[item.id] = pos
    LocalStore.standard.set(item.id, forKey: "lastID")
    LocalStore.standard.set(pos, forKey: "lastProgress")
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
  @discardableResult
  func saveReference(_ item: Inspiration) -> Inspiration {
    func matches(_ saved: Inspiration) -> Bool {
      saved.id == item.id || (item.link != nil && saved.link == item.link)
    }
    // Saving a failed analysis for later must not erase a measured clip or
    // a chosen look for the same URL. Keep its weight and enabled state too.
    if item.failed, let saved = references.first(where: { !$0.failed && matches($0) }) {
      return saved
    }
    references.removeAll(where: matches)
    references.insert(item, at: 0)
    references = Array(references.prefix(30))
    Self.save(references, "references")
    if (item.enabled && !item.failed) || activeMix { mix() }
    return item
  }
  func toggleReference(_ id: String) {
    guard let index = references.firstIndex(where: { $0.id == id && !$0.failed }) else { return }
    guard references.mixSelection.contains(where: { $0.id == id }) else {
      // A standby clip can already be enabled. Promote it so the tap always includes it.
      var item = references[index]
      item.enabled = true
      saveReference(item)
      return
    }
    // From a preset, restore the existing mix without deselecting the tapped clip.
    if activeMix {
      references[index].enabled = false
      Self.save(references, "references")
    }
    mix()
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
    #if CASTLE_DELIVERY_TESTS
      await Stub.analysing?.hold()
    #endif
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
  private var canDrainInbox: Bool {
    active && !Task.isCancelled && visit == nil && !deliveryPending
  }
  func drain() async {
    guard canDrainInbox else { return }
    if handlingQueue {
      // Another activation can bring in shares after this batch was read.
      drainRequested = true
      return
    }
    guard let dir = try? Self.sharedInbox(),
      let pending = try? Inbox.pending(in: dir),
      !pending.isEmpty
    else { return }
    handlingQueue = true
    defer {
      handlingQueue = false
      if drainRequested {
        drainRequested = false
        Task { [weak self] in await self?.drain() }
      }
    }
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
            #if CASTLE_PHONE
              let reason =
                "Choose a look or attach a clip. YouTube analysis requires the paired simulator on your Mac."
            #else
              let reason = Companion.message(error)
            #endif
            item = Inspiration(
              name: "YouTube video", link: checked, source: "bookmark",
              summary: reason, style: style, enabled: false, failed: true)
          }
        } else {
          item = Inspiration(
            name: Reference.platform(checked) + " link", link: checked, source: "manual",
            summary: "Style selected when shared", style: style)
        }
      } else {
        continue
      }
      // Analysis may outlive the presenting sheet or be interrupted by a visit.
      // Leave the share for the next activation or visit dismissal.
      guard canDrainInbox else { return }
      item.id = ref.id
      let retained = saveReference(item)
      if let saved: [Inspiration] = Self.read("references"),
        saved.contains(where: { $0.id == retained.id && $0.failed == retained.failed })
      {
        try? FileManager.default.removeItem(at: dir.appendingPathComponent(ref.id + ".json"))
      }
      if item.failed {
        // The retry sheet can point back to the real item without persisting
        // an error over the saved look or queuing the same request forever.
        if !retained.failed {
          item.id = retained.id
          item.summary += " Your saved look is unchanged."
        }
        inspected = item
      } else if item.link != nil && inspected?.failed == true && inspected?.link == item.link {
        inspected = nil
      }
    }
    if inspected == nil && !makingReel { announce("Reference added to your mix") }
  }
}
