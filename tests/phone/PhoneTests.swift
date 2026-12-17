import AVFoundation
import CryptoKit
import FileProvider
import Foundation

// No notifications are scheduled by this executable. The phone build uses the
// unmodified on-disk Library, delivery logic and offline Companion download path.
@MainActor enum Notifications {
  static var deferred: DeliveryRequest?
  static func reminderIssue(for options: Options) async -> String? { nil }
}

private struct Failure: Error, CustomStringConvertible {
  let description: String
  init(_ description: String) { self.description = description }
}

private func check(_ value: @autoclosure () throws -> Bool, _ message: String) throws {
  if try !value() { throw Failure(message) }
}

private struct Fixture {
  var market: Market
  var episode: Episode
  var cover: Data
  var video: Data

  init(_ folder: URL) throws {
    market = Market.sample
    market.provider = "Massive"
    market.priceSource = "https://massive.com/docs/rest/stocks/aggregates/custom-bars"
    market.notice = ""
    market.fetchedAt = "2025-10-31T21:20:00Z"
    let json = try Data(contentsOf: folder.appending(path: "episode.json"))
    episode = try JSONDecoder().decode(Episode.self, from: json)
    episode.provider = market.provider
    episode.id = "0123456789abcdef0123456789abcdef"
    episode.createdAt = "2025-10-31T21:25:00Z"
    // Match the exporter. Retain only cited reports, with no provider summary.
    for i in episode.chapters.indices {
      guard var article = episode.chapters[i].source else { continue }
      article.summary = ""
      article.id = SHA256.hash(data: Data(article.url.utf8)).prefix(12)
        .map { String(format: "%02x", $0) }.joined()
      episode.chapters[i].source = article
    }
    market.news = episode.sources
    cover = try Data(contentsOf: folder.appending(path: "cover.jpg"))
    video = try Data(contentsOf: folder.appending(path: "film.mp4"))
    try check(market.hasDailyCloses, "Missing exchange calendar or fixture dates")
  }

  func packet(replacing fields: [String: Any] = [:]) throws -> Data {
    let encoder = JSONEncoder()
    var data: [String: Any] = [
      "version": 1, "market": try encoder.encode(market), "episode": try encoder.encode(episode),
      "cover": cover, "video": video,
    ]
    data.merge(fields) { _, replacement in replacement }
    return try PropertyListSerialization.data(fromPropertyList: data, format: .binary, options: 0)
  }

  func verify(_ edition: PhoneEdition?, in root: URL) throws {
    guard let edition else { throw Failure("Cached edition disappeared") }
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    try check(encoder.encode(market) == encoder.encode(edition.market), "Market changed")
    try check(encoder.encode(episode) == encoder.encode(edition.episode), "Episode changed")
    let saved = root.appending(path: episode.id)
    try check(Data(contentsOf: saved.appending(path: "cover.jpg")) == cover, "Cover changed")
    try check(Data(contentsOf: saved.appending(path: "film.mp4")) == video, "Movie changed")
  }
}

// Mark only the replay's audio track box as unused. This preserves the exact
// outer MP4 layout, stream offsets and full video expected by the importer.
private func withoutAudio(_ original: URL, into url: URL) async throws -> Data {
  var bytes = try Data(contentsOf: original)
  guard let handler = bytes.range(of: Data("soun".utf8)),
    let audio = bytes.range(of: Data("trak".utf8), options: .backwards, in: 0..<handler.lowerBound)
  else { throw Failure("Missing fixture audio track") }
  bytes.replaceSubrange(audio, with: "free".utf8)
  try bytes.write(to: url)
  let movie = AVURLAsset(url: original)
  let output = AVURLAsset(url: url)
  guard try await output.load(.isPlayable),
    try await output.loadTracks(withMediaType: .audio).isEmpty,
    try await output.loadTracks(withMediaType: .video).count == 1,
    abs(try await output.load(.duration).seconds - movie.load(.duration).seconds) < 0.25
  else { throw Failure("Expected a complete, silent video") }
  return bytes
}

@main
struct PhoneTests {
  static func main() async {
    do { try await run() } catch {
      FileHandle.standardError.write(Data("Phone edition tests failed: \(error)\n".utf8))
      exit(1)
    }
  }

  private static func styleTransfer(_ folder: PhoneFolder, in shared: URL) async throws {
    let fm = FileManager.default
    let file = shared.appending(path: "MorningStyle.json")
    var options = Options()
    options.edition = "replay"
    options.enabled = true
    options.direct = true
    options.minute = 601
    for look in SharedLook.allCases {
      options.style = .preset(look)
      for pace in [0.9, 0.96, 1, 1.15] {
        options.style.pace = pace
        let expected = PhoneStyle(options)
        try await expected.write(to: folder)
        let bytes = try Data(contentsOf: file)
        let object = try JSONSerialization.jsonObject(with: bytes) as! [String: Any]
        try check(
          Set(object.keys) == ["version", "style", "voice", "length", "music"],
          "Only visual choices, voice, music and length may leave the device")
        try check(
          try JSONDecoder().decode(PhoneStyle.self, from: bytes) == expected,
          "Style changed on save")
      }
    }
    let revert = PhoneStyle(nil)
    try await revert.write(to: folder)
    let reset = try Data(contentsOf: file)
    try check(
      String(decoding: reset, as: UTF8.self) == #"{"useMac":true,"version":1}"#,
      "Unexpected reset payload")
    try await PhoneStyle(options).write(to: folder)
    options.voice = "user-input"
    do {
      try await PhoneStyle(options).write(to: folder)
      throw Failure("Unexpected voice passed validation")
    } catch PhoneStyle.Issue.invalid {}
    do {
      try await revert.write(to: .onPhone)
      throw Failure("A local Finder folder cannot reach the Mac")
    } catch PhoneFolder.Issue.denied {}
    for invalid in [
      Data(repeating: 32, count: 4097), Data("other".utf8),
      Data(#"{"version":1,"useMac":true,"unrecognized":true}"#.utf8),
    ] {
      try invalid.write(to: file, options: .atomic)
      do {
        try await revert.write(to: folder)
        throw Failure("An unrelated file was overwritten")
      } catch PhoneStyle.Issue.conflict {}
      try check(Data(contentsOf: file) == invalid, "Foreign file changed")
    }
    try fm.removeItem(at: file)
    let unrelated = shared.appending(path: "Other.json")
    try reset.write(to: unrelated)
    try fm.createSymbolicLink(at: file, withDestinationURL: unrelated)
    do {
      try await revert.write(to: folder)
      throw Failure("A style symlink was followed")
    } catch PhoneStyle.Issue.conflict {}
    try check(Data(contentsOf: unrelated) == reset, "Linked data changed")
    try fm.removeItem(at: file)
    try fm.removeItem(at: unrelated)
    print("Style save, replacement, privacy, reset and unrelated-file protection passed")
  }

  private static func providerStatus() throws {
    // Files on this device and third-party providers need no iCloud metadata.
    try PhoneEdition.checkDownload(nil, error: nil)
    try PhoneEdition.checkDownload(.current, error: nil)
    for status in [URLUbiquitousItemDownloadingStatus.notDownloaded, .downloaded] {
      do {
        try PhoneEdition.checkDownload(status, error: nil)
        throw Failure("Accepted a stale or undownloaded iCloud file")
      } catch PhoneFolder.Issue.busy {}
    }
    let offline = NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet)
    do {
      try PhoneEdition.checkDownload(.downloaded, error: offline)
      throw Failure("Ignored a download failure on the cached copy")
    } catch PhoneFolder.Issue.unavailable {}
    let cases: [(Error, PhoneFolder.Issue)] = [
      (CocoaError(.fileReadNoPermission), .denied),
      (POSIXError(.EACCES), .denied),
      (CocoaError(.fileReadNoSuchFile), .missing),
      (CocoaError(.fileNoSuchFile), .missing),
      (NSFileProviderError(.noSuchItem), .missing),
      (NSFileProviderError(.notAuthenticated), .unavailable),
      (NSFileProviderError(.serverUnreachable), .unavailable),
      (CocoaError(.ubiquitousFileUnavailable), .unavailable),
      (CocoaError(.ubiquitousFileUbiquityServerNotAvailable), .unavailable),
      (offline, .unavailable),
    ]
    for (error, expected) in cases {
      try check(PhoneFolder.readIssue(error as NSError) == expected, "Misclassified \(error)")
      try check(
        PhoneFolder.readIssue(error as NSError, resolvingFolder: true)
          == (expected == .missing ? .denied : expected), "Misclassified folder access \(error)")
    }
    print("iCloud cache status, provider errors and local file fallback passed")
  }

  private static func waitingRead(_ file: URL) async throws {
    // Hold a real writer while the reader times out. Simply abandoning a
    // detached task would leave that reader blocked until the writer exits.
    func signaled(_ semaphore: DispatchSemaphore) async -> Bool {
      await withCheckedContinuation { continuation in
        DispatchQueue.global().async {
          continuation.resume(returning: semaphore.wait(timeout: .now() + 2) == .success)
        }
      }
    }
    let acquired = DispatchSemaphore(value: 0)
    let release = DispatchSemaphore(value: 0)
    DispatchQueue.global(qos: .userInitiated).async {
      var error: NSError?
      NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: file, error: &error) { _ in
        acquired.signal()
        _ = release.wait(timeout: .now() + 8)
      }
    }
    defer { release.signal() }
    guard await signaled(acquired) else { throw Failure("Failed to coordinate a test writer") }
    let readerDone = DispatchSemaphore(value: 0)
    do {
      _ = try await PhoneFolder.bounded(wait: .milliseconds(300)) { coordinator in
        defer { readerDone.signal() }
        return try PhoneFolder.coordinatedPacket(file, using: coordinator)
      }
      throw Failure("A read escaped the exclusive writer")
    } catch PhoneFolder.Issue.busy {}
    guard await signaled(readerDone) else {
      throw Failure("A timed-out read kept its file coordinator waiting")
    }
    print("Waiting file coordinator released while the writer remained active")
  }

  private static func dailyFolder(_ sample: Fixture, in scratch: URL) async throws {
    let fm = FileManager.default
    let shared = scratch.appending(path: "Daily", directoryHint: .isDirectory)
    try fm.createDirectory(at: shared, withIntermediateDirectories: false)
    let endpoint = shared.appending(path: "Latest.castlebrief")
    let cache = scratch.appending(path: "FolderCache", directoryHint: .isDirectory)
    let initial = try PhoneFolder.choose(shared)
    let saved = try JSONEncoder().encode(initial)
    let folder = try JSONDecoder().decode(PhoneFolder.self, from: saved)
    try await styleTransfer(folder, in: shared)
    let other = shared.appending(path: "Other.castlebrief")
    try sample.packet().write(to: other, options: .atomic)
    do {
      _ = try await folder.latest()
      throw Failure("Used a different filename")
    } catch PhoneFolder.Issue.missing {}
    try fm.createSymbolicLink(at: endpoint, withDestinationURL: other)
    do {
      _ = try await folder.latest()
      throw Failure("Followed a symbolic link")
    } catch PhoneFolder.Issue.denied {}
    try fm.removeItem(at: endpoint)
    func checkFolder() async throws -> PhoneEdition {
      let data = try await folder.latest()
      return try await PhoneEdition.install(data, in: cache, newerOnly: true)
    }
    try sample.packet().write(to: endpoint, options: .atomic)
    let original = try await checkFolder()
    try sample.verify(original, in: cache)
    let repeated = try await checkFolder()
    try sample.verify(repeated, in: cache)
    var update = sample
    update.episode.id = "11111111111111111111111111111111"
    update.episode.createdAt = "2025-10-31T21:26:05.120Z"
    try update.packet().write(to: endpoint, options: .atomic)
    let fresh = try await checkFolder()
    try update.verify(fresh, in: cache)
    try sample.packet().write(to: endpoint, options: .atomic)
    do {
      _ = try await checkFolder()
      throw Failure("A delayed folder update replaced a newer reel")
    } catch PhoneEdition.Issue.older {}
    var invalid = sample
    invalid.episode.createdAt = "not a date"
    try invalid.packet().write(to: endpoint, options: .atomic)
    do {
      _ = try await checkFolder()
      throw Failure("Accepted an undated folder update")
    } catch PhoneEdition.Issue.invalid {}
    try Data([0]).write(to: endpoint, options: .atomic)
    do {
      _ = try await checkFolder()
      throw Failure("Accepted a partially synced file")
    } catch PhoneEdition.Issue.invalid {}
    try update.verify(PhoneEdition.load(in: cache), in: cache)
    try await waitingRead(endpoint)
    let afterTimeout = try await folder.latest()
    try check(afterTimeout == Data([0]), "A cancelled read affected a subsequent retry")
    let release = DispatchSemaphore(value: 0)
    do {
      defer { release.signal() }
      _ = try await PhoneFolder.bounded(wait: .milliseconds(30)) { _ in
        _ = release.wait(timeout: .now() + 2)
        return Data([0])
      }
      throw Failure("A stalled provider blocked the deadline")
    } catch PhoneFolder.Issue.busy {}
    let task = Task {
      try await PhoneFolder.bounded(wait: .seconds(4)) { _ in
        _ = release.wait(timeout: .now() + 2)
        return Data([0])
      }
    }
    task.cancel()
    release.signal()
    do {
      _ = try await task.value
      throw Failure("A cancelled folder read still returned data")
    } catch is CancellationError {}
    print(
      "Folder selection, relaunch, named file, symlink refusal, update order, cancellation and timeout passed"
    )
  }

  @MainActor
  private static func phoneMorning(_ sample: Fixture, in scratch: URL) async throws {
    let home = FileManager.default.currentDirectoryPath
    let privateHome = URL(fileURLWithPath: home).resolvingSymlinksInPath().path + "/home/"
    try check(
      URL.applicationSupportDirectory.resolvingSymlinksInPath().path.hasPrefix(privateHome)
        && URL.documentsDirectory.resolvingSymlinksInPath().path.hasPrefix(privateHome),
      "The phone checks require the isolated home in run.sh")
    try FileManager.default.createDirectory(at: .documentsDirectory, withIntermediateDirectories: true)
    let transfer = URL.documentsDirectory.appending(path: PhoneFolder.filename)
    let bytes = try sample.packet()
    try bytes.write(to: transfer, options: .withoutOverwriting)
    let local = try PhoneFolder.choose(.documentsDirectory)
    let imported = try await local.latest()
    try check(local == .onPhone && imported == bytes, "Lost the Finder transfer in Documents")
    try FileManager.default.removeItem(at: transfer)
    let folder = scratch.appending(path: "Selected folder", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    let endpoint = folder.appending(path: PhoneFolder.filename)
    let link = try PhoneFolder.choose(folder)
    let gate = MorningGate.device
    try gate.save(MorningWindow(enabled: true, startMinute: 0, endMinute: 1440))
    let first = Library()
    first.activate()
    await first.connectFolder(local)
    try check(first.folderIssue != nil && first.personal == nil, "Folder should start empty")
    guard let key = try gate.claim(), let pass = try gate.start(key) else {
      throw Failure("Couldn't start the daily handoff")
    }
    let original = MorningVisit(destination: .instagram, autoReturn: true, pass: pass)
    await first.beginVisit(original)
    try check(
      first.visitFilm == nil && first.visitError != nil && !first.deliveryPending,
      "Never substitute a historical replay for an unavailable personal brief")
    await first.retryVisit(original.id)
    try check(first.canRepairVisitFolder, "Stalled first update should offer folder access")
    try sample.packet().write(to: endpoint, options: .atomic)
    await first.repairVisitFolder(UUID(), with: link)
    try check(first.dailyFolder == local, "A superseded visit must not replace the folder")
    await first.repairVisitFolder(original.id, with: link)
    try check(
      first.visitFilm?.id == sample.episode.id && first.visitError == nil
        && first.folderIssue == nil && !first.deliveryPending && !first.canRepairVisitFolder
        && first.visit == original && first.dailyFolder == link,
      "Repair didn't open the new personal edition for the original app")
    try check(try gate.pending() == pass, "Repair changed or retired the original pass")
    await first.repairVisitFolder(original.id, with: local)
    try check(first.dailyFolder == link, "An active film must reject a late change of folder")
    print("Retry and folder repair preserve the active app, reel requirement and destination")
    try gate.checkpoint(pass, filmID: sample.episode.id, seconds: 8.125)
    first.options.voice = "michael"
    first.options.length = "quick"
    first.options.music = false
    first.options.style = .preset(.editorial)
    first.saveOptions(immediate: true)
    let style = PhoneStyle(first.options)
    try await style.write(to: link)
    first.didSaveStyle(style, in: link)
    first.page = .settings
    first.pauseVisit(UUID())
    try check(first.visit == original && first.page == .settings, "A different visit paused this one")
    first.pauseVisit(original.id)
    try check(
      first.visit == nil && first.visitFilm == nil && first.page == .portfolio
        && !first.deliveryPending, "Finish later didn't return to the portfolio")
    let saved = try gate.pending()
    try check(
      saved?.filmID == sample.episode.id && saved?.seconds == 8.125,
      "Finish later cleared the requirement or lost the current position")
    guard let saved else { throw Failure("No checkpoint to display on the portfolio") }
    await first.resumeFromCard(saved)
    guard let resumed = first.visit else { throw Failure("Resume button didn't open the player") }
    try check(
      resumed.inApp && !resumed.autoReturn && resumed.destination == .previous
        && resumed.pass?.token != saved.token && first.seekingChapter == 8.125
        && first.visitFilm?.id == sample.episode.id,
      "Manual resume lost the original movie, position or in-app return")
    first.pauseVisit(resumed.id)
    await first.resumeFromCard(saved)
    try check(first.visit == nil, "A stale tap replaced a newer morning session")
    first.deactivate()
    print("Paused portfolio card resumed in Castle and rejected a stale second tap")

    var later = sample
    later.episode.id = "22222222222222222222222222222222"
    later.episode.createdAt = "2025-10-31T22:00:00Z"
    try later.packet().write(to: endpoint, options: .atomic)
    let app = Library()
    try check(
      app.dailyFolder == link && app.savedStyle == style && !app.connected,
      "The phone forgot its selected folder or mix after relaunch")
    app.activate()
    let preview = MorningVisit(destination: .previous, preview: true)
    await app.beginVisit(preview)
    try check(app.visitFilm?.id == sample.episode.id, "Preview shouldn't refresh the daily edition")
    app.endVisit(preview.id)
    Notifications.deferred = .morning(DeliveryRequest.localDay())
    await app.openReminder()
    try check(
      app.playback?.id == later.episode.id && PhoneStyle(app.options) == style,
      "The reminder must fetch a new brief without altering the phone mix")
    app.playback = nil
    guard let again = try gate.claim(), let continued = try gate.start(again) else {
      throw Failure("Couldn't resume from a different app")
    }
    let second = MorningVisit(destination: .youtube, autoReturn: true, pass: continued)
    await app.beginVisit(second)
    try check(
      app.visitFilm?.id == sample.episode.id && app.seekingChapter == 8.125
        && app.visit?.destination == .youtube && app.playback == nil,
      "A switched app must resume the original movie, even after an updated reminder")
    try check(try gate.finish(continued), "Couldn't finish the resumed movie")
    app.clearInterruptedFilm()
    app.endVisit(second.id)
    try check(try gate.claim() == nil, "The return must leave the second app open")
    try check(
      !FileManager.default.fileExists(atPath: sample.episode.video.path)
        && FileManager.default.fileExists(atPath: later.episode.video.path),
      "Only the finished, retired edition should be removed")
    try Data([0]).write(to: endpoint, options: .atomic)
    await app.openDaily()
    try check(
      app.playback?.id == later.episode.id && app.folderIssue != nil,
      "An incomplete sync should play the last saved close")
    app.playback = nil
    app.options.edition = "replay"
    await app.openDaily()
    try check(app.playback?.replay == true, "A selected replay should stay a replay")
    app.playback = nil
    await app.removeEpisode(later.episode)
    try check(
      app.dailyFolder == nil && app.personal == nil && app.savedStyle == nil
        && PhoneEdition.load() == nil && FileManager.default.fileExists(atPath: endpoint.path),
      "Deleting a local edition should disconnect without deleting the original")
    app.deactivate()
    print(
      "Phone folder, retry, relaunch, updated reminder, pinned cross-app resume, cleanup and fallback passed"
    )

    // Developers can opt in to a local movie from the real Mac renderer. CI
    // never needs a key, a user file, a provider connection or this variable.
    if let path = ProcessInfo.processInfo.environment["CASTLE_PHONE_TEST_INPUT"] {
      try check(path.hasPrefix("/"), "Use an absolute path to a local brief")
      try FileManager.default.removeItem(at: endpoint)
      try FileManager.default.copyItem(at: URL(fileURLWithPath: path), to: endpoint)
      let phone = Library()
      phone.activate()
      await phone.connectFolder(link)
      await phone.openDaily()
      guard let saved = phone.playback, !saved.replay, saved.id == phone.preferred?.id,
        saved.asOf == phone.current.asOf, saved.total == phone.current.total,
        saved.change == phone.current.change, phone.folderIssue == nil
      else {
        throw Failure("The real render did not reach the phone player")
      }
      let movie = AVURLAsset(url: saved.video)
      let playable = try await movie.load(.isPlayable)
      try check(playable, "The real film could not be decoded")
      print(
        "Real Mac file reached the phone player with matching totals and \(saved.watchTime) duration"
      )
      phone.deactivate()
    }
  }

  static func run() async throws {
    let fm = FileManager.default
    let scratch = fm.temporaryDirectory.appending(
      path: UUID().uuidString, directoryHint: .isDirectory)
    try fm.createDirectory(at: scratch, withIntermediateDirectories: false)
    defer { try? fm.removeItem(at: scratch) }
    let root = scratch.appending(path: "PhoneBriefs", directoryHint: .isDirectory)
    // NSURL caches resource values, including size. Use a distinct URL for
    // each import so changing file sizes cannot mask content validation.
    func source() -> URL { scratch.appending(path: UUID().uuidString + ".castlebrief") }
    let folder = Bundle.main.bundleURL.appending(path: "Reels/morning")
    let good = try Fixture(folder)
    try check(PhoneEdition.load(in: root) == nil, "Expected an empty test container")

    func install(_ fixture: Fixture, cachedSize: Bool = false) async throws {
      let incoming = source()
      if cachedSize {
        try Data([0]).write(to: incoming)
        _ = try incoming.resourceValues(forKeys: [.fileSizeKey])
      }
      try fixture.packet().write(to: incoming, options: .atomic)
      let installed = try await PhoneEdition.install(from: incoming, in: root)
      try fm.removeItem(at: incoming)
      try fixture.verify(installed, in: root)
      try fixture.verify(PhoneEdition.load(in: root), in: root)
    }
    try await install(good)
    // A different process might still own a staging directory from an older app.
    let other = root.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    try fm.createDirectory(at: other, withIntermediateDirectories: false)
    let marker = other.appending(path: "film.mp4")
    try Data([42]).write(to: marker)
    try await install(good, cachedSize: true)
    try check(Data(contentsOf: marker) == Data([42]), "Removed another import's media")
    try fm.removeItem(at: other)
    print("Offline binary import, repeat import and cached relaunch passed")
    try providerStatus()
    try await dailyFolder(good, in: scratch)
    try await phoneMorning(good, in: scratch)

    var failures = [String]()
    var checks = 0
    func reject(_ name: String, _ packet: Data, reason: PhoneEdition.Issue? = nil) async throws {
      let incoming = source()
      defer { try? fm.removeItem(at: incoming) }
      try packet.write(to: incoming, options: .atomic)
      checks += 1
      do {
        _ = try await PhoneEdition.install(from: incoming, in: root)
      } catch {
        if let reason {
          try check(error as? PhoneEdition.Issue == reason, "\(name) rejected for the wrong reason")
        }
        try good.verify(PhoneEdition.load(in: root), in: root)
        let contents = try fm.contentsOfDirectory(atPath: root.path)
        try check(Set(contents) == [good.episode.id, "current.json"], "\(name) left staged files")
        return
      }
      failures.append(name)
      try fm.removeItem(at: root)
      try await install(good)
    }

    // Use a fresh ID for invalid imports. Existing-ID conflict handling must
    // not accidentally mask a missing packet, ledger, URL or media check.
    var probe = good
    probe.episode.id = "fedcba9876543210fedcba9876543210"
    try await reject("broken property list", Data("bplist00".utf8))
    try await reject("version", probe.packet(replacing: ["version": 2]))
    try await reject("market JSON", probe.packet(replacing: ["market": Data("[]".utf8)]))
    try await reject("episode JSON", probe.packet(replacing: ["episode": Data([0])]))
    guard let cited = probe.episode.chapters.firstIndex(where: { $0.source != nil }),
      let last = probe.episode.chapters.lastIndex(where: { $0.source != nil })
    else { throw Failure("Missing fixture citations") }
    let cases: [(String, (inout Fixture) -> Void)] = [
      ("wrong provider", { $0.market.provider = "Historical replay" }),
      ("replay film", { $0.episode.provider = "Historical replay" }),
      ("stale close", { $0.market.stale = true }),
      ("wrong market date", { $0.episode.asOf = "2025-10-30" }),
      ("wrong film lead", { $0.episode.lead = "MSFT" }),
      ("wrong film total", { $0.episode.total += 10 }),
      ("wrong film change", { $0.episode.change *= -1 }),
      ("wrong holding value", { $0.market.holdings[0].value += 5 }),
      ("wrong holding move", { $0.market.holdings[0].change += 10 }),
      ("wrong holding weight", { $0.market.holdings[0].weight += 2 }),
      ("wrong shares", { $0.market.holdings[0].shares += 1 }),
      ("duplicate position", { $0.market.holdings[0] = $0.market.holdings[1] }),
      ("portfolio vector length", { $0.market.history.removeFirst() }),
      ("holding vector length", { $0.market.holdings[0].history.removeFirst() }),
      ("incorrect last close", { $0.market.holdings[0].history[$0.market.dates.count - 1] += 1 }),
      ("inconsistent historical total", { $0.market.history[0] += 100 }),
      ("misordered dates", { $0.market.dates.swapAt(0, 1) }),
      ("invalid date", { $0.market.dates[0] = "2024-02-31" }),
      (
        "nonadjacent daily close",
        {
          $0.market.dates.remove(at: $0.market.dates.count - 3)
          $0.market.dates[$0.market.dates.count - 2] = "2025-10-29"
          $0.market.previousDate = "2025-10-29"
          $0.market.history.remove(at: $0.market.history.count - 3)
          for i in $0.market.holdings.indices {
            $0.market.holdings[i].history.remove(at: $0.market.dates.count - 2)
          }
        }
      ),
      ("unsafe identifier", { $0.episode.id = "../outside" }),
      ("non-hex identifier", { $0.episode.id = String(repeating: "g", count: 32) }),
      ("overlapping narration", { $0.episode.chapters[1].at = 0 }),
      ("broken article URL", { $0.market.news[0].url = "https:///missing-host" }),
      ("unsafe article URL", { $0.market.news[0].url = "javascript:void(0)" }),
      ("local article host", { $0.market.news[0].url = "https://host.local/story" }),
      ("URL with credentials", { $0.market.news[0].url = "https://name@example.invalid/story" }),
      ("chapter link", { $0.episode.chapters[cited].source?.url = "file:///invalid" }),
      ("second citation link", { $0.episode.chapters[last].source?.url = "data:,invalid" }),
      ("invalid cover", { $0.cover = Data([0xff, 0xd8, 0xff, 0x00]) }),
      ("truncated cover", { $0.cover = $0.cover.prefix($0.cover.count / 2) }),
      ("broken video", { $0.video = Data([0, 1, 2, 3]) }),
      ("truncated video", { $0.video = $0.video.prefix($0.video.count / 2) }),
    ]
    for (name, mutate) in cases {
      var bad = probe
      mutate(&bad)
      try await reject(name, bad.packet())
    }
    let silent = try await withoutAudio(
      folder.appending(path: "film.mp4"), into: scratch.appending(path: "silent.mp4"))
    try await reject("missing audio", probe.packet(replacing: ["video": silent]), reason: .media)
    var different = good.cover
    different.insert(contentsOf: [0xff, 0xfe, 0, 3, 65], at: 2)  // A valid JPEG comment.
    try await reject(
      "same ID, different cover", good.packet(replacing: ["cover": different]), reason: .conflict)

    // Python prices a position in decimal cents, then differences the two
    // saved values. On 24 shares, opposite $0.0002 moves change neither
    // position in cents, but the unrounded delta differs by almost a cent.
    var asset = probe.market.holdings[0]
    asset.price += 0.0002
    asset.previousPrice -= 0.0002
    asset.history[asset.history.count - 1] = asset.price
    asset.history[asset.history.count - 2] = asset.previousPrice
    let percent = (asset.price - asset.previousPrice) * 100 / asset.previousPrice
    asset.changePct = (percent * 1_000_000).rounded() / 1_000_000
    probe.market.holdings[0] = asset
    probe.episode.change = probe.market.total - probe.market.previousTotal
    try await install(probe)
    do {
      try PhoneEdition.remove(good.episode, in: root)
      throw Failure("An old episode removed the new close")
    } catch PhoneEdition.Issue.invalid {}
    try probe.verify(PhoneEdition.load(in: root), in: root)
    try PhoneEdition.remove(probe.episode, in: root)
    try check(PhoneEdition.load(in: root) == nil, "Removed edition still surfaced")
    try await install(probe)
    let saved = root.appending(path: probe.episode.id)
    try fm.removeItem(at: saved.appending(path: "film.mp4"))
    try check(PhoneEdition.load(in: root) == nil, "Missing cached movie still surfaced")
    try await install(good)
    try Data([0]).write(to: root.appending(path: "current.json"), options: .atomic)
    try check(PhoneEdition.load(in: root) == nil, "Corrupt cached metadata still surfaced")
    print("Valid replacement, currency rounding, removal, missing movie and corrupt index passed")
    try check(failures.isEmpty, "Unexpectedly accepted \(failures.joined(separator: ", "))")
    print("\(checks) invalid imports rejected with previous media and metadata intact")
  }
}
