import Foundation

private struct Failure: Error, CustomStringConvertible {
  let description: String
  init(_ message: String) { description = message }
}

@main
struct FocusTests {
  static let la = TimeZone(identifier: "America/Los_Angeles")!
  static let ny = TimeZone(identifier: "America/New_York")!
  static let hk = TimeZone(identifier: "Asia/Hong_Kong")!
  static let morning = MorningWindow(enabled: true)
  static let full = MorningWindow(enabled: true, startMinute: 0, endMinute: 1440)
  static let now = date("2026-05-10T15:30:00Z")  // 08:30 in LA, 11:30 in NY.
  static let selection = Data([91, 23, 8])
  static let both = FocusChoices(selection: selection, sites: [.instagram, .youtube])

  static func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }

  static func check(_ test: @autoclosure () throws -> Bool, line: Int = #line) throws {
    if try !test() { throw Failure("Assertion failed at line \(line)") }
  }

  static func require<T>(_ object: T?, line: Int = #line) throws -> T {
    guard let object else { throw Failure("Missing value at line \(line)") }
    return object
  }

  static func rejects(_ body: () throws -> Void, line: Int = #line) throws {
    do { try body() } catch { return }
    throw Failure("Expected an error at line \(line)")
  }

  static func main() async {
    let isWorker = CommandLine.arguments.dropFirst().first == "worker"
    do {
      if isWorker {
        try worker()
      } else {
        try await suite()
      }
    } catch {
      // Avoid turning an ordinary thrown error into an uncaught Swift trap.
      let role = isWorker ? "worker" : "suite"
      let message = "FocusTests \(role) failed: \(error)\n"
      FileHandle.standardError.write(Data(message.utf8))
      exit(EXIT_FAILURE)
    }
  }

  static func suite() async throws {
    let root = FileManager.default.temporaryDirectory
      .appendingPathComponent("focus-" + UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    func ledger(_ name: String) -> FocusLedger {
      FocusLedger(directory: root.appendingPathComponent(name, isDirectory: true))
    }
    try links()
    try configuration(ledger("settings"))
    try playback(ledger("native"), webFirst: false)
    try playback(ledger("safari"), webFirst: true)
    try lifetimes(ledger("expiry"))
    try clocks(ledger("clocks"))
    try recovery(ledger("dropped"))
    try monitor(ledger("schedule"))
    try refresh(ledger("tokens"))
    try damage(ledger("storage"))
    try await concurrent(ledger("tasks"))
    try processes(ledger("workers"))
    try abandonedResume(ledger("resume"))
    print("FocusLedger tests passed")
  }

  static func links() throws {
    let sites: [FocusSite: [String]] = [
      .instagram: ["instagram.com", "www.instagram.com"],
      .youtube: ["www.youtube.com", "m.youtube.com"], .tiktok: ["www.tiktok.com"],
      .reddit: ["www.reddit.com"], .hackerNews: ["news.ycombinator.com"],
    ]
    try check(Set(sites.keys) == Set(FocusSite.allCases))
    for (site, hosts) in sites {
      try check(FocusSite(host: site.host) == site)
      for host in hosts { try check(FocusSite(host: host.uppercased()) == site) }
    }
    for host in [
      "", "instagram.com.example.org", "www.instagram.com:443", "www.instagram.com/",
      "www.instagram.com.", "www.instagram.com@other.org", "www.instagram.com?x=1",
      "test.instagram.com", " www.instagram.com", "https://www.instagram.com",
    ] { try check(FocusSite(host: host) == nil) }

    let id = "DADAEFCA-DB21-46E4-9D8F-E6B36A7A0E76"
    let prefix = "castlefocus://watch?ticket="
    let valid = prefix + id
    let ticket = FocusTicket(site: .youtube, now: now)
    try check(ticket.link == prefix + ticket.id.uuidString)
    try check(FocusTicket.id(in: require(URL(string: ticket.link))) == ticket.id)
    try check(FocusTicket.id(in: require(URL(string: valid)))?.uuidString == id)
    for malformed in [
      prefix, prefix + "abc", prefix + id.lowercased(), prefix + id + "/", valid + "&",
      valid + "#", valid + "#watch", valid + "&ticket=" + id, valid + "&return=https://example.com",
      "castlefocus://watch?ticket", "castlefocus://watch?%74icket=" + id,
      prefix + "%44" + id.dropFirst(), "castlefocus://user@watch?ticket=" + id,
      "castlefocus://user:pass@watch?ticket=" + id, "castlefocus://watch:443?ticket=" + id,
      "castlefocus://watch/?ticket=" + id, "castlefocus://WATCH?ticket=" + id,
      "castlefocus://look?ticket=" + id, "castleam://watch?ticket=" + id,
      "https://watch?ticket=" + id,
    ] {
      try check(FocusTicket.id(in: require(URL(string: malformed))) == nil)
    }
    print("Only selected origins and canonical, single-ticket links are recognized")
  }

  static func configuration(_ ledger: FocusLedger) throws {
    let fresh = try ledger.snapshot(at: now, in: la)
    try check(!fresh.active && !fresh.window.enabled && !fresh.choices.hasTargets)
    try check(ledger.request(site: nil, at: now, in: la) == nil)
    try check(ledger.request(site: .instagram, at: now, in: la) == nil)
    try check(ledger.startHere(at: now, in: la) == nil)
    try ledger.configure(MorningWindow(), choices: FocusChoices())
    try rejects { try ledger.configure(morning, choices: FocusChoices()) }
    let short = MorningWindow(enabled: true, startMinute: 300, endMinute: 315)
    try ledger.configure(short, choices: both)
    for (start, end) in [(-1, 200), (0, 1441), (300, 314), (600, 600), (600, 500)] {
      try rejects {
        try ledger.configure(
          MorningWindow(enabled: true, startMinute: start, endMinute: end), choices: both)
      }
    }
    try check(ledger.snapshot(at: now, in: la).window == short)
    let start = date("2026-05-10T12:00:00Z")
    try check(!ledger.snapshot(at: start - 1, in: la).active)
    try check(ledger.snapshot(at: start, in: la).active)
    try check(ledger.snapshot(at: start + 899, in: la).active)
    try check(!ledger.snapshot(at: start + 900, in: la).active)
    try ledger.configure(morning, choices: FocusChoices(sites: [.instagram]))
    try check(ledger.request(site: nil, at: now, in: la) == nil)
    try check(ledger.request(site: .reddit, at: now, in: la) == nil)
    let old = try require(ledger.request(site: .instagram, at: now, in: la))
    try ledger.configure(morning, choices: FocusChoices(selection: selection))
    try check(ledger.request(site: .instagram, at: now, in: la) == nil)
    try check(ledger.request(site: nil, at: now, in: la) != nil)
    try ledger.configure(morning, choices: both)
    try check(ledger.take(webID: old.ticket.id, at: now + 1, in: la) == nil)
    try check(ledger.take(at: now + 1, in: la) == nil)
    try check(ledger.snapshot(at: now + 1, in: la).status == .unclaimed)
    print("Valid windows, explicit targets and selection changes gate every handoff")
  }

  static func playback(_ ledger: FocusLedger, webFirst: Bool) throws {
    try ledger.configure(morning, choices: both)
    let a: FocusSite? = webFirst ? .instagram : nil
    let b: FocusSite? = webFirst ? nil : .youtube
    let request = try require(ledger.request(site: a, at: now, in: la))
    try check(!request.resume && request.ticket.site == a)
    try check(ledger.snapshot(at: now, in: la).status == .unclaimed)
    let id = try require(FocusTicket.id(in: require(URL(string: request.ticket.link))))
    try check(ledger.take(webID: UUID(), at: now, in: la) == nil)
    try check(ledger.take(webID: webFirst ? nil : id, at: now, in: la) == nil)
    let first = try require(ledger.take(webID: webFirst ? id : nil, at: now + 1, in: la))
    try check(first.site == a && first.pass.seconds == 0 && first.pass.filmID == nil)
    try check(ledger.take(webID: webFirst ? id : nil, at: now + 2, in: la) == nil)
    try ledger.gate.checkpoint(first.pass, filmID: "reel-8", seconds: 7.25, at: now + 9, in: la)

    // Simulate leaving the player and a fresh process opening the other kind of destination.
    let cold = FocusLedger(directory: ledger.directory)
    let second = try require(cold.request(site: b, at: now + 10, in: la))
    try check(second.resume && second.ticket.site == b)
    try check(cold.snapshot(at: now + 10, in: la).resume)
    let webID = webFirst ? nil : second.ticket.id
    let resumed = try require(cold.take(webID: webID, at: now + 11, in: la))
    try check(resumed.site == b && resumed.pass.token != first.pass.token)
    try check(resumed.pass.filmID == "reel-8" && resumed.pass.seconds == 7.25)
    try check(cold.take(webID: webID, at: now + 12, in: la) == nil)
    try ledger.gate.checkpoint(first.pass, filmID: "reel-8", seconds: 23, at: now + 13, in: la)
    try check(!ledger.gate.finish(first.pass, at: now + 14, in: la))
    try check(!ledger.gate.skip(first.pass, at: now + 14, in: la))
    try check(ledger.gate.pending(at: now + 14, in: la) == resumed.pass)
    let outstanding = try require(ledger.request(site: .instagram, at: now + 14, in: la))
    try check(ledger.request(site: nil, at: now + 14, in: la) != nil)
    try check(cold.gate.finish(resumed.pass, at: now + 32, in: la))
    try check(ledger.take(at: now + 33, in: la) == nil)
    try check(ledger.take(webID: outstanding.ticket.id, at: now + 33, in: la) == nil)
    try check(ledger.request(site: nil, at: now + 33, in: la) == nil)
    try check(ledger.request(site: .youtube, at: now + 33, in: la) == nil)
    try check(ledger.startHere(at: now + 34, in: la) == nil)
    try ledger.configure(full, choices: both)
    let closed = try ledger.snapshot(at: now + 35, in: la)
    try check(!closed.active && !closed.resume && closed.status == .consumed)
    try check(ledger.snapshot(at: now + 86400, in: la).active)
    print(
      webFirst
        ? "Safari → native resumes exactly and finishes once"
        : "Native → Safari resumes exactly and finishes once")
  }

  static func lifetimes(_ ledger: FocusLedger) throws {
    try ledger.configure(morning, choices: both)
    let native = try require(ledger.request(site: nil, at: now, in: la))
    try check(!native.ticket.current(now - 1, zone: la))
    try check(native.ticket.current(now + 89.99, zone: la))
    try check(ledger.take(at: now + 90, in: la) == nil)
    let first = try require(ledger.request(site: .youtube, at: now + 100, in: la))
    let instagram = try require(ledger.request(site: .instagram, at: now + 102, in: la))
    let cached = try require(ledger.request(site: .youtube, at: now + 309.99, in: la))
    let renewed = try require(ledger.request(site: .youtube, at: now + 310, in: la))
    try check(cached.ticket == first.ticket && renewed.ticket.id != first.ticket.id)
    try check(ledger.take(webID: first.ticket.id, at: now + 311, in: la) == nil)
    try check(instagram.ticket.current(now + 401.99, zone: la))
    try check(ledger.take(webID: instagram.ticket.id, at: now + 402, in: la) == nil)
    try check(ledger.take(webID: renewed.ticket.id, at: now + 610, in: la) == nil)
    try check(ledger.snapshot(at: now + 610, in: la).status == .unclaimed)

    let beforeEnd = date("2026-05-10T18:59:59Z")
    let ticket = try require(ledger.request(site: .youtube, at: beforeEnd, in: la))
    try check(ledger.request(site: nil, at: beforeEnd, in: la) != nil)
    try check(ledger.take(at: beforeEnd + 1, in: la) == nil)
    try check(ledger.take(webID: ticket.ticket.id, at: beforeEnd + 1, in: la) == nil)
    try check(ledger.startHere(at: beforeEnd + 1, in: la) == nil)
    print("Native expiry, web renewal, supersession, expiry and window cutoff passed")
  }

  static func clocks(_ ledger: FocusLedger) throws {
    try ledger.configure(full, choices: both)
    let before = date("2026-05-10T06:59:59Z")  // LA midnight in one second.
    let web = try require(ledger.request(site: .youtube, at: before, in: la))
    try check(ledger.request(site: nil, at: before, in: la) != nil)
    try check(!web.ticket.current(before + 1, zone: la))
    try check(ledger.take(at: before + 1, in: la) == nil)
    try check(ledger.take(webID: web.ticket.id, at: before + 1, in: la) == nil)
    try check(ledger.snapshot(at: before + 1, in: la).status == .unclaimed)

    try ledger.configure(morning, choices: both)
    let ticket = try require(ledger.request(site: .instagram, at: now, in: la))
    try check(ledger.request(site: nil, at: now, in: la) != nil)
    try check(!ledger.snapshot(at: now + 1, in: hk).active)
    try check(ledger.take(webID: ticket.ticket.id, at: now + 1, in: hk) == nil)
    try check(ledger.take(at: now + 1, in: hk) == nil)
    try check(ledger.take(at: now + 2, in: la) == nil)
    let visit = try require(ledger.startHere(at: now + 2, in: la))
    try check(ledger.gate.finish(visit.pass, at: now + 30, in: ny))
    try check(!ledger.snapshot(at: now + 31, in: la).active)
    let morningHK = date("2026-05-11T00:30:00Z")
    try check(ledger.snapshot(at: morningHK, in: hk).active)
    try check(ledger.snapshot(at: morningHK, in: la).status == .consumed)

    // Same wall-clock time twice in fall. One completed day covers both intervals.
    try ledger.configure(
      MorningWindow(enabled: true, startMinute: 60, endMinute: 180), choices: both)
    let first = date("2026-11-01T08:30:00Z")
    let pass = try require(ledger.startHere(at: first, in: la)).pass
    try check(ledger.gate.finish(pass, at: first + 30, in: la))
    try check(!ledger.snapshot(at: first + 3600, in: la).active)
    let spring = date("2027-03-14T09:59:59Z")
    try check(ledger.snapshot(at: spring, in: la).active)
    try check(!ledger.snapshot(at: spring + 1, in: la).active)
    print("Midnight, local dates in LA, New York and Hong Kong, and both DST transitions passed")
  }

  static func recovery(_ ledger: FocusLedger) throws {
    try ledger.configure(morning, choices: both)
    try check(ledger.request(site: nil, at: now, in: la) != nil)
    let lost = try require(ledger.gate.claim(at: now + 1, in: la))
    try check(ledger.snapshot(at: now + 1, in: la).status == .claimed)
    let local = try require(ledger.startHere(at: now + 2, in: la))
    try check(local.site == nil && local.pass.token != lost)
    try check(ledger.gate.start(lost, at: now + 3, in: la) == nil)
    try check(ledger.take(at: now + 4, in: la) == nil)
    try ledger.gate.checkpoint(local.pass, filmID: "saved", seconds: 5, at: now + 7, in: la)
    // An unredeemed ticket cannot steal a live player’s progress or retire it.
    let abandoned = try require(ledger.request(site: .instagram, at: now + 8, in: la))
    try ledger.gate.checkpoint(local.pass, filmID: "saved", seconds: 9, at: now + 11, in: la)
    try check(ledger.take(webID: abandoned.ticket.id, at: now + 309, in: la) == nil)
    let retry = try require(ledger.startHere(at: now + 310, in: la))
    try check(retry.pass.seconds == 9 && retry.pass.filmID == "saved")
    try check(!ledger.gate.finish(local.pass, at: now + 311, in: la))
    try check(ledger.gate.skip(retry.pass, at: now + 312, in: la))
    try ledger.reconcile(at: now + 313, in: la) { state in
      try check(!state.active && !state.resume && state.status == .skipped)
    }
    try check(ledger.startHere(at: now + 314, in: la) == nil)
    print("Dropped launch, abandoned Safari tap, manual recovery and a deliberate skip passed")
  }

  static func abandonedResume(_ ledger: FocusLedger) throws {
    try ledger.configure(morning, choices: both)
    for manual in [true, false] {
      let start = manual ? now : now + 86400
      let original = try require(ledger.startHere(at: start, in: la)).pass
      try ledger.gate.checkpoint(original, filmID: "film", seconds: 4, at: start + 4, in: la)
      // The app dies between claiming a resume and starting the replacement player.
      let abandoned = try require(ledger.gate.claim(at: start + 5, in: la))
      try ledger.gate.checkpoint(original, filmID: "film", seconds: 4.5, at: start + 5.5, in: la)
      let cold = FocusLedger(directory: ledger.directory)
      try check(cold.snapshot(at: start + 6, in: la).status == .unfinished)
      let entry: FocusLedger.Entry?
      if manual {
        entry = try cold.startHere(at: start + 7, in: la)
      } else {
        let request = try require(cold.request(site: .youtube, at: start + 6, in: la))
        try check(request.resume)
        entry = try cold.take(webID: request.ticket.id, at: start + 7, in: la)
      }
      let resumed = try require(entry).pass
      try check(resumed.seconds == 4.5 && resumed.filmID == "film")
      try check(resumed.token != abandoned && resumed.token != original.token)
      // A duplicate with the same timestamp must not steal an active player's ownership.
      try check(cold.startHere(at: start + 7, in: la) == nil)
      try check(ledger.gate.start(abandoned, at: start + 8, in: la) == nil)
      try check(!ledger.gate.finish(original, at: start + 9, in: la))
      try check(cold.gate.finish(resumed, at: start + 40, in: la))
    }
    print("A dropped resume can be reclaimed immediately without stealing active playback")
  }

  static func monitor(_ ledger: FocusLedger) throws {
    try ledger.configure(morning, choices: both)
    var applications = [Bool]()
    func tick(_ date: Date) throws {
      try ledger.reconcile(at: date, in: la) { state in applications.append(state.active) }
    }
    try tick(now)
    let native = try require(ledger.request(site: nil, at: now, in: la))
    let web = try require(ledger.request(site: .youtube, at: now, in: la))
    try ledger.disable()
    try tick(now + 1)
    try check(ledger.snapshot(at: now + 1, in: la).choices == both)
    try check(ledger.take(at: now + 2, in: la) == nil)
    try check(ledger.take(webID: web.ticket.id, at: now + 2, in: la) == nil)
    try check(native.ticket.current(now + 2, zone: la))
    try ledger.configure(morning, choices: both)
    try tick(now + 3)
    let entry = try require(ledger.startHere(at: now + 4, in: la))
    try ledger.gate.checkpoint(entry.pass, filmID: "clip", seconds: 1.75, at: now + 6, in: la)
    try ledger.disable()
    try tick(now + 7)
    try check(ledger.gate.pending(at: now + 8, in: la) == nil)
    try ledger.configure(morning, choices: both)
    let active = try require(ledger.startHere(at: now + 9, in: la))
    try check(active.pass.filmID == "clip" && active.pass.seconds == 1.75)
    try check(ledger.gate.finish(active.pass, at: now + 39, in: la))
    try tick(now + 40)
    try tick(now + 1)  // Delayed intervalDidStart from earlier this morning.
    try tick(now + 86400)
    try ledger.disable()
    try tick(now + 86401)
    try check(applications == [true, false, true, false, false, false, true, false])
    print("Disabling, replaying monitor callbacks, re-enabling and tomorrow’s reset passed")
  }

  static func refresh(_ ledger: FocusLedger) throws {
    try ledger.configure(morning, choices: both)
    try check(ledger.request(site: nil, at: now, in: la) != nil)
    let web = try require(ledger.request(site: .youtube, at: now, in: la))
    var input: Data?
    try ledger.reconcile(
      at: now + 1, in: la,
      refresh: { bytes in
        input = bytes
        throw Failure("Expired token")
      },
      apply: { state in
        try check(state.refreshFailed && state.choices == both && state.active)
      })
    try check(input == selection)
    let reopened = FocusLedger(directory: ledger.directory)
    try check(reopened.snapshot(at: now + 2, in: la).refreshFailed)
    try check(reopened.request(site: nil, at: now + 2, in: la) == nil)
    try check(reopened.request(site: .youtube, at: now + 2, in: la)?.ticket == web.ticket)
    let replacement = Data([13, 54, 25])
    try reopened.reconcile(
      at: now + 3, in: la,
      refresh: { old in
        input = old
        return replacement
      },
      apply: { state in
        try check(state.active && !state.refreshFailed && state.choices.selection == replacement)
      })
    try check(input == selection)
    try check(ledger.snapshot(at: now + 4, in: la).choices.selection == replacement)
    try check(ledger.take(at: now + 4, in: la) == nil)  // Pre-expiry tap stays invalid.
    let accepted = try require(ledger.take(webID: web.ticket.id, at: now + 4, in: la))
    try check(accepted.site == .youtube)
    try check(ledger.request(site: nil, at: now + 5, in: la)?.resume == true)
    try ledger.configure(morning, choices: FocusChoices(sites: [.instagram]))
    input = nil
    try ledger.reconcile(
      at: now + 6, in: la,
      refresh: { old in
        input = old
        return old
      },
      apply: {
        try check($0.active && !$0.refreshFailed)
      })
    try check(input == nil)
    try rejects {
      try ledger.reconcile(at: now + 7, in: la) { _ in throw Failure("Store unavailable") }
    }
    try check(ledger.snapshot(at: now + 8, in: la).active)
    print("Native token failure and replacement preserve independent Safari access")
  }

  static func damage(_ ledger: FocusLedger) throws {
    let absent = FocusLedger(directory: URL(string: "https://example.invalid/")!)
    try rejects { _ = try absent.snapshot(at: now, in: la) }
    try rejects { try absent.disable() }
    try ledger.configure(morning, choices: both)
    let url = ledger.directory.appendingPathComponent("Focus.json")
    let schedule = ledger.directory.appendingPathComponent("Morning/window.json")
    try FileManager.default.removeItem(at: url)
    try check(!ledger.snapshot(at: now, in: la).active)
    try ledger.configure(morning, choices: both)
    try FileManager.default.removeItem(at: schedule)
    try check(!ledger.snapshot(at: now, in: la).active)
    try ledger.configure(morning, choices: both)
    try Data("{".utf8).write(to: url)
    try rejects { _ = try ledger.request(site: .instagram, at: now, in: la) }
    try rejects { _ = try ledger.take(at: now, in: la) }
    try ledger.disable()
    let repaired = try ledger.snapshot(at: now, in: la)
    try check(!repaired.active && !repaired.window.enabled && !repaired.choices.hasTargets)
    try ledger.configure(morning, choices: both)
    try Data([0, 0, 1]).write(to: schedule)
    try rejects { _ = try ledger.snapshot(at: now, in: la) }
    try ledger.disable()
    try check(!ledger.snapshot(at: now, in: la).active)
    try ledger.configure(morning, choices: both)
    try check(ledger.snapshot(at: now, in: la).active)
    print("Missing preferences, corrupt settings, unavailable groups and repair passed")
  }

  static func race(_ attempt: @Sendable @escaping (Int) throws -> String?) async throws -> [String]
  {
    try await withThrowingTaskGroup(of: String?.self) { group in
      for i in 0..<64 { group.addTask { try attempt(i) } }
      var results = [String]()
      for try await result in group { if let result { results.append(result) } }
      return results
    }
  }

  static func concurrent(_ ledger: FocusLedger) async throws {
    try ledger.configure(morning, choices: both)
    let requests = try await race { _ in
      try ledger.request(site: .youtube, at: now, in: la)?.ticket.id.uuidString
    }
    try check(requests.count == 64 && Set(requests).count == 1)
    let siteID = try require(UUID(uuidString: requests[0]))
    let open = try await race { _ in
      try ledger.take(webID: siteID, at: now + 1, in: la)?.pass.token
    }
    try check(open.count == 1)
    let pass = try require(ledger.gate.pending(at: now + 2, in: la))
    try check(open == [pass.token])
    try ledger.gate.checkpoint(pass, filmID: "morning", seconds: 12, at: now + 13, in: la)
    try check(ledger.request(site: nil, at: now + 14, in: la) != nil)
    let linked = try require(ledger.request(site: .instagram, at: now + 14, in: la)).ticket.id
    let competing = try await race { i in
      try ledger.take(webID: i.isMultiple(of: 2) ? linked : nil, at: now + 15, in: la)?.pass.token
    }
    let resumed = try require(ledger.gate.pending(at: now + 16, in: la))
    try check(competing == [resumed.token] && resumed.seconds == 12 && resumed.token != pass.token)
    let finishes = try await race { i in
      let owner = i.isMultiple(of: 2) ? pass : resumed
      return try ledger.gate.finish(owner, at: now + 35, in: la) ? owner.token : nil
    }
    try check(finishes == [resumed.token])
    let late = try await race { i in
      if i.isMultiple(of: 2) {
        try ledger.reconcile(at: now + Double(i), in: la) {
          try check(!$0.active && $0.status == .consumed)
        }
        return nil
      }
      return try ledger.request(site: nil, at: now + Double(i), in: la)?.ticket.id.uuidString
    }
    try check(late.isEmpty)
    print("64 competing tasks produced one ticket, one active player and one completion")
  }

  static func worker() throws {
    let args = CommandLine.arguments
    let ledger = FocusLedger(directory: URL(fileURLWithPath: args[2], isDirectory: true))
    if args[3] == "request" {
      let request = try require(ledger.request(site: .instagram, at: now, in: la))
      print(request.ticket.id.uuidString)
    } else if args[3] == "native" {
      if let entry = try ledger.take(at: now + 6, in: la) { print(entry.pass.token) }
    } else {
      let id = try require(UUID(uuidString: args[3]))
      if let entry = try ledger.take(webID: id, at: now + 1, in: la) { print(entry.pass.token) }
    }
  }

  static func processes(_ ledger: FocusLedger) throws {
    try ledger.configure(morning, choices: both)
    func run(_ phase: String, ticket: String? = nil) throws -> [String] {
      var jobs = [(Process, Pipe, URL)]()
      var failures = [String]()
      for index in 1...8 {
        do {
          let process = Process()
          let pipe = Pipe()
          // Stdout holds at most one UUID. Give stderr a file so a long crash
          // report can't block a worker while the parent waits for another.
          let log = ledger.directory.deletingLastPathComponent()
            .appendingPathComponent("\(phase)-\(index).stderr")
          try Data().write(to: log)
          let output = try FileHandle(forWritingTo: log)
          defer { try? output.close() }
          process.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
          process.arguments = ["worker", ledger.directory.path, ticket ?? phase]
          process.standardOutput = pipe
          process.standardError = output
          try process.run()
          jobs.append((process, pipe, log))
        } catch {
          failures.append("\(phase) worker \(index) failed to launch: \(error)")
          break
        }
      }
      // Reap every launched child before the suite removes its shared directory.
      var results = [String]()
      for (index, job) in jobs.enumerated() {
        let (process, pipe, log) = job
        process.waitUntilExit()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let label = "\(phase) worker \(index + 1) (pid \(process.processIdentifier))"
        let diagnostic: String
        do {
          let bytes = try Data(contentsOf: log)
          diagnostic = String(decoding: bytes, as: UTF8.self).trimmingCharacters(in: .newlines)
        } catch {
          failures.append("\(label) couldn't read stderr: \(error)")
          diagnostic = ""
        }
        if process.terminationReason != .exit || process.terminationStatus != 0 {
          let reason = process.terminationReason == .uncaughtSignal ? "signal" : "exit"
          let detail = diagnostic.isEmpty ? "<empty stderr>" : diagnostic
          failures.append("\(label) \(reason) \(process.terminationStatus): \(detail)")
        } else if !diagnostic.isEmpty {
          FileHandle.standardError.write(Data("\(label): \(diagnostic)\n".utf8))
        }
        if !data.isEmpty {
          results.append(String(decoding: data, as: UTF8.self).trimmingCharacters(in: .newlines))
        }
      }
      if !failures.isEmpty { throw Failure(failures.joined(separator: "\n")) }
      return results
    }
    let requests = try run("request")
    try check(requests.count == 8 && Set(requests).count == 1)
    let opening = try run("web", ticket: requests[0])
    let pass = try require(ledger.gate.pending(at: now + 2, in: la))
    try check(opening == [pass.token])
    try ledger.gate.checkpoint(pass, filmID: "saved", seconds: 2.5, at: now + 4, in: la)
    try check(ledger.request(site: nil, at: now + 5, in: la)?.resume == true)
    let returns = try run("native")
    let resumed = try require(ledger.gate.pending(at: now + 7, in: la))
    try check(returns == [resumed.token] && resumed.seconds == 2.5 && resumed.token != pass.token)
    print("Eight independent host processes shared Safari issuance and redeemed each tap once")
  }
}
