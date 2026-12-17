import Foundation

// Exercise the original one-step acceptance cases through the production
// two-step contract. An intent alone must never be able to close a day.
extension MorningGate {
  fileprivate func consume(_ nonce: String, at now: Date, in zone: TimeZone) throws -> Bool {
    guard let pass = try start(nonce, at: now, in: zone) else { return false }
    return try finish(pass, at: now, in: zone)
  }

  fileprivate func handledToday(at now: Date, in zone: TimeZone) throws -> Bool {
    try status(at: now, in: zone) != .unclaimed
  }
}

private struct Problem: Error, CustomStringConvertible {
  let description: String
  init(_ message: String) { description = message }
}

@main
struct MorningGateTests {
  static let la = TimeZone(identifier: "America/Los_Angeles")!
  static let ny = TimeZone(identifier: "America/New_York")!
  static let now = date("2026-05-10T15:30:00Z")  // 08:30 in LA, 11:30 in New York.
  static let on = MorningWindow(enabled: true)

  static func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }

  static func check(_ value: @autoclosure () throws -> Bool, line: Int = #line) throws {
    if try !value() { throw Problem("Assertion failed at line \(line)") }
  }

  static func fails(_ block: () throws -> Void, line: Int = #line) throws {
    do { try block() } catch { return }
    throw Problem("Expected a failure at line \(line)")
  }

  static func main() async throws {
    #if os(macOS)
      if CommandLine.arguments.dropFirst().first == "worker" {
        try worker()
        return
      }
    #endif
    let root = FileManager.default.temporaryDirectory
      .appendingPathComponent("morning-gate-" + UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    try windows(root.appendingPathComponent("window"))
    try lifecycle(root.appendingPathComponent("lifecycle"))
    try playback(root.appendingPathComponent("playback"))
    try replacement(root.appendingPathComponent("replacement"))
    try handoffs(root.appendingPathComponent("handoffs"))
    try recover(root.appendingPathComponent("recovery"))
    try recoverResume(root.appendingPathComponent("resume"))
    try boundaries(root.appendingPathComponent("boundaries"))
    try clocks(root.appendingPathComponent("clock"))
    try failures(root.appendingPathComponent("failure"))
    try await cancellation(root.appendingPathComponent("cancel"))
    try await concurrency(root.appendingPathComponent("threads"))
    #if os(macOS)
      try processes(root.appendingPathComponent("processes"))
    #endif
    print("MorningGate tests passed")
  }

  static func replacement(_ directory: URL) throws {
    let gate = MorningGate(directory: directory)
    try gate.save(on)
    let token = try gate.claim(at: now, in: la)!
    let initial = try gate.start(token, at: now, in: la)!
    try gate.checkpoint(initial, filmID: "removed", seconds: 5, at: now + 5, in: la)
    try check(gate.replaceMissing(initial, at: now + 6, in: la))
    try check(!gate.finish(initial, at: now + 7, in: la))
    try check(!gate.skip(initial, at: now + 7, in: la))
    try gate.checkpoint(initial, filmID: "removed", seconds: 9, at: now + 9, in: la)
    let pending = try gate.pending(at: now + 10, in: la)!
    try check(pending.filmID == nil && pending.seconds == 0 && pending.replacing == true)
    try check(gate.status(at: now + 11, in: la) == .unfinished)
    let reopened = MorningGate(directory: directory)
    let next = try reopened.claim(at: now + 12, in: la)!
    let active = try reopened.start(next, at: now + 13, in: la)!
    try check(active.replacing == true && active.token != pending.token)
    try reopened.checkpoint(active, filmID: "replacement", seconds: 1, at: now + 14, in: la)
    let saved = try reopened.pending(at: now + 15, in: la)!
    try check(saved.filmID == "replacement" && saved.replacing == nil)
    try check(reopened.finish(active, at: now + 20, in: la))
    try check(!gate.replaceMissing(active, at: now + 21, in: la))
    print("Replacement is unfinished until the next reel completes")
  }

  static func playback(_ folder: URL) throws {
    let gate = MorningGate(directory: folder)
    try gate.save(on)
    let token = try gate.claim(at: now, in: la)!
    try check(gate.pending(at: now, in: la) == nil)
    let first = try gate.start(token, at: now, in: la)!
    try check(first == MorningPass(token: token, filmID: nil, seconds: 0))
    try check(gate.status(at: now, in: la) == .unfinished)
    try check(gate.start(token, at: now, in: la) == nil)
    try check(gate.claim(at: now, in: la) == nil)
    for id in ["", "../secret", "file://path", String(repeating: "a", count: 65)] {
      try gate.checkpoint(first, filmID: id, seconds: 1, at: now, in: la)
    }
    for invalid in [Double.nan, .infinity, -1, 3601] {
      try gate.checkpoint(first, filmID: "other", seconds: invalid, at: now, in: la)
    }
    try check(gate.pending(at: now, in: la) == first)
    try gate.checkpoint(first, filmID: "tape_1", seconds: 0, at: now, in: la)
    try gate.checkpoint(first, filmID: "other", seconds: 20, at: now + 1, in: la)
    try gate.checkpoint(first, filmID: "tape_1", seconds: 8.5, at: now + 10, in: la)
    try gate.checkpoint(first, filmID: "tape_1", seconds: 22, at: now + 9, in: la)
    try gate.checkpoint(first, filmID: "tape_1", seconds: 3, at: now + 11, in: la)
    let reopen = MorningGate(directory: folder)
    let saved = MorningPass(token: token, filmID: "tape_1", seconds: 8.5)
    try check(reopen.pending(at: now + 11, in: ny) == saved)
    try check(!reopen.finish(first, at: now + 9, in: la))
    try check(reopen.claim(at: now + 9, in: la) == nil)

    let resume = try reopen.claim(at: now + 12, in: ny)!
    try check(reopen.claim(at: now + 12.1, in: la) == nil)
    // A background checkpoint may arrive after issuing the resume nonce.
    try gate.checkpoint(first, filmID: "tape_1", seconds: 10.25, at: now + 12.2, in: la)
    let second = try reopen.start(resume, at: now + 12.3, in: la)!
    try check(second == MorningPass(token: resume, filmID: "tape_1", seconds: 10.25))
    try check(second.token != first.token)
    try check(reopen.start(resume, at: now + 13, in: la) == nil)
    try check(!gate.finish(first, at: now + 14, in: la))
    try check(!gate.skip(first, at: now + 14, in: la))
    try gate.checkpoint(first, filmID: "tape_1", seconds: 60, at: now + 14, in: la)
    try check(gate.pending(at: now + 14, in: la) == second)
    let last = try gate.claim(at: now + 15, in: la)!
    try check(gate.finish(second, at: now + 16, in: la))
    try check(!gate.finish(second, at: now + 17, in: la))
    try check(!gate.skip(second, at: now + 17, in: la))
    try check(gate.start(last, at: now + 17, in: la) == nil)
    try check(reopen.claim(at: now + 18, in: la) == nil)
    try check(reopen.pending(at: now + 18, in: la) == nil)
    try check(reopen.status(at: now + 18, in: la) == .consumed)
    let files = try FileManager.default.contentsOfDirectory(atPath: folder.path)
    try check(files.sorted() == ["2026-5-10.consumed", "window.json"])
    print("Pinned progress, cold resume, late checkpoints, stale players and finish passed")
  }

  static func recover(_ directory: URL) throws {
    let gate = MorningGate(directory: directory)
    try gate.save(on)
    try check(gate.recoverHandoff(at: now, in: la) == nil)
    for day in 0..<3 {
      let start = now + Double(day) * 86400
      let key = try gate.claim(at: start, in: la)!
      if day == 1 {
        try check(gate.start(key, at: start + 180, in: la) == nil)
        try gate.save(MorningWindow())
        try check(gate.recoverHandoff(at: start + 200, in: la) == nil)
        try gate.save(on)
      }
      if day == 2 {
        try gate.skipToday(at: start + 1, in: la)
        try check(gate.recoverHandoff(at: start + 2, in: la) == nil)
        continue
      }
      let now = start + Double(day) * 36000 + 1
      try check(gate.status(at: now, in: la) == .claimed)
      let pass = try gate.recoverHandoff(at: now, in: la)!
      try check(pass.token != key && gate.start(key, at: now, in: la) == nil)
      try check(gate.recoverHandoff(at: now, in: la) == nil)
      try check(gate.status(at: now, in: la) == .unfinished)
      try check(gate.pending(at: now, in: la) == pass)
      try check(gate.finish(pass, at: now + 1, in: la))
      try check(gate.recoverHandoff(at: now + 2, in: la) == nil)
    }
    print("Manual recovery for lost handoffs without reopening skipped or completed days passed")
  }

  static func recoverResume(_ directory: URL) throws {
    let gate = MorningGate(directory: directory)
    try gate.save(on)
    for i in 0..<5 {
      let date = now + Double(i) * 86400
      let first = try gate.claim(at: date, in: la)!
      if i == 0 {
        // The OS didn't foreground Castle at all. A later app can try again.
        try check(gate.claim(at: date + 119.999, in: la) == nil)
        let next = try gate.claim(at: date + 120, in: la)!
        try check(gate.start(first, at: date + 120, in: la) == nil)
        let player = try gate.start(next, at: date + 121, in: la)!
        try check(player.filmID == nil && player.seconds == 0)
        try check(gate.finish(player, at: date + 122, in: la))
        continue
      }
      let a = try gate.start(first, at: date, in: la)!
      try gate.checkpoint(a, filmID: "first", seconds: 9.25, at: date + 10, in: la)
      if i == 4 { try check(gate.replaceMissing(a, at: date + 11, in: la)) }
      let b = try gate.claim(at: date + 12, in: la)!
      try check(gate.claim(at: date + 131, in: la) == nil)
      if i == 2 { try check(gate.start(b, at: date + 132, in: la) == nil) }
      let time = date + (i == 2 ? 134.0 : 16.0)
      let c: MorningPass
      if i == 3 {
        let token = try gate.claim(at: date + 132, in: la)!
        c = try gate.start(token, at: date + 133, in: la)!
      } else {
        try check(gate.recoverHandoff(at: time, in: la) == nil)
        c = try gate.recoverHandoff(resuming: true, at: time, in: la)!
      }
      let later = i == 3 ? date + 134 : time + 1
      try check(c.token != first && c.token != b)
      try check(gate.start(b, at: later, in: la) == nil)
      try check(!gate.finish(a, at: later, in: la))
      if i == 4 {
        try check(c.replacing == true && c.seconds == 0 && c.filmID == nil)
      } else {
        try check(c.seconds == 9.25 && c.filmID == "first")
      }
      let last = try gate.claim(at: later + 1, in: la)!
      try check(gate.claim(at: later + 2, in: la) == nil)
      let d = try gate.start(last, at: later + 3, in: la)!
      try check(d.filmID == c.filmID && d.seconds == c.seconds && d.replacing == c.replacing)
      try check(gate.finish(d, at: later + 4, in: la))
      try check(gate.recoverHandoff(resuming: true, at: later + 5, in: la) == nil)
      try check(gate.claim(at: later + 180, in: la) == nil)
    }
    print("Interrupted handoffs recover across consecutive selected apps without losing progress")
  }

  static func handoffs(_ folder: URL) throws {
    let gate = MorningGate(directory: folder)
    try gate.save(on)
    for i in 0..<4 {
      let date = now + Double(i) * 86400
      let token = try gate.claim(at: date, in: la)!
      let first = try gate.start(token, at: date, in: la)!
      let next = try gate.claim(at: date + 0.001, in: la)!
      switch i {
      case 0:
        try check(gate.claim(at: date + 119, in: la) == nil)
        try check(gate.start(next, at: date + 180, in: la) == nil)
        try check(gate.start(next, at: date + 30, in: la) == nil)
        try check(gate.pending(at: date + 180, in: la) == first)
        try check(gate.finish(first, at: date + 181, in: la))
      case 1:
        try gate.skipToday(at: date + 1, in: la)
      case 2:
        try check(gate.skip(first, at: date + 1, in: la))
      default:
        try gate.save(MorningWindow())
        try check(gate.pending(at: date + 1, in: la) == nil)
        try gate.save(on)
        try check(gate.start(next, at: date + 1, in: la) == nil)
        try check(gate.pending(at: date + 2, in: la) == first)
        try check(gate.skip(first, at: date + 2, in: la))
      }
      try check(gate.start(next, at: date + 3, in: la) == nil)
      try check(gate.claim(at: date + 300, in: la) == nil)
      try check(!gate.finish(first, at: date + 300, in: la))
      try gate.checkpoint(first, filmID: "tape", seconds: 2, at: date + 300, in: la)
      try check(gate.pending(at: date + 300, in: la) == nil)
      try check(gate.status(at: date + 300, in: la) == (i == 0 ? .consumed : .skipped))
    }
    print("Immediate return, failed handoffs, manual recovery, edits and skips passed")
  }

  static func boundaries(_ folder: URL) throws {
    let gate = MorningGate(directory: folder)
    try gate.save(on)
    let token = try gate.claim(at: now, in: la)!
    let first = try gate.start(token, at: now, in: la)!
    let noonNY = date("2026-05-10T16:00:00Z")
    try check(gate.claim(at: noonNY, in: ny) == nil)
    let next = try gate.claim(at: noonNY, in: la)!
    try check(gate.start(next, at: noonNY, in: ny) == nil)
    try check(gate.start(next, at: noonNY, in: la) == nil)
    try check(gate.pending(at: noonNY, in: ny) == first)
    try check(gate.finish(first, at: noonNY, in: ny))

    try gate.save(MorningWindow(enabled: true, startMinute: 60, endMinute: 120))
    let repeatHour = date("2026-11-01T08:30:00Z")
    let morning = try gate.claim(at: repeatHour, in: la)!
    let pass = try gate.start(morning, at: repeatHour, in: la)!
    try gate.checkpoint(pass, filmID: "noir", seconds: 3, at: repeatHour + 3, in: la)
    let repeated = try gate.claim(at: repeatHour + 3600, in: la)!
    let resumed = try gate.start(repeated, at: repeatHour + 3600, in: la)!
    try check(resumed.seconds == 3 && resumed.filmID == "noir")
    try check(gate.pending(at: repeatHour + 86400, in: la) == nil)
    try check(!gate.finish(resumed, at: repeatHour + 86400, in: la))
    try check(!gate.skip(resumed, at: repeatHour + 86400, in: la))
    try check(gate.claim(at: repeatHour + 86400, in: la) == nil)  // 00:30 after fall-back.
    try check(gate.claim(at: repeatHour + 25 * 3600, in: la) != nil)
    print("Window boundaries, explicit continuation, time zone, DST and day rollover passed")
  }

  static func windows(_ folder: URL) throws {
    let gate = MorningGate(directory: folder)
    try check(gate.load() == MorningWindow(enabled: false, startMinute: 300, endMinute: 720))
    try check(gate.claim(at: now, in: la) == nil)
    try check(!gate.handledToday(at: now, in: la))
    try check(gate.status(at: now, in: la) == .unclaimed)
    try check(!FileManager.default.fileExists(atPath: folder.path))
    for (start, end) in [(-1, 1), (1, 1441), (330, 330), (800, 300)] {
      let invalid = MorningWindow(enabled: true, startMinute: start, endMinute: end)
      try check(!invalid.isValid && !invalid.contains(at: now, in: la))
      try fails { try gate.save(invalid) }
    }
    try check(!on.contains(at: date("2026-05-10T11:59:59Z"), in: la))
    try check(on.contains(at: date("2026-05-10T12:00:00Z"), in: la))
    try check(on.contains(at: date("2026-05-10T18:59:59Z"), in: la))
    try check(!on.contains(at: date("2026-05-10T19:00:00Z"), in: la))
    let early = MorningWindow(enabled: true, startMinute: 510, endMinute: 511)
    try gate.save(early)
    let reopened = MorningGate(directory: folder)
    try check(reopened.load() == early)
    try check(reopened.claim(at: now, in: ny) == nil)
    try check(reopened.claim(at: now, in: la) != nil)
    try check(reopened.load() == early)
    print(
      "Default off, read-only checks, boundaries, invalid windows and local-time persistence passed"
    )
  }

  static func lifecycle(_ folder: URL) throws {
    let gate = MorningGate(directory: folder)
    try gate.save(on)
    let token = try gate.claim(at: now, in: la)!
    let reopen = MorningGate(directory: folder)
    try check(reopen.status(at: now, in: ny) == .claimed)
    try check(reopen.claim(at: now, in: ny) == nil)
    try check(!reopen.consume("not-a-token", at: now, in: la))
    try check(!reopen.consume(UUID().uuidString, at: now, in: la))
    try check(reopen.consume(token, at: now + 119.9, in: la))
    try check(!gate.consume(token, at: now + 119.95, in: la))
    try check(gate.status(at: now, in: la) == .consumed)
    try gate.skipToday(at: now, in: la)
    try gate.skipToday(at: now, in: ny)
    try check(reopen.status(at: now, in: la) == .skipped)
    try check(reopen.handledToday(at: now, in: la))
    try check(gate.claim(at: now - 600, in: la) == nil)
    let later = now + 86400
    let pending = try gate.claim(at: later, in: la)!
    try reopen.skipToday(at: later, in: la)
    try check(!gate.consume(pending, at: later, in: la))
    try check(gate.claim(at: now, in: la) == nil)
    try gate.skipToday(at: later + 86400, in: la)
    try check(gate.claim(at: later + 86400, in: la) == nil)
    try check(gate.claim(at: later + 172800, in: la) != nil)
    print("Shared daily claim, one-time handoff, explicit skip, day change and rewind passed")
  }

  static func clocks(_ folder: URL) throws {
    let gate = MorningGate(directory: folder)
    try gate.save(on)
    for (i, delta) in [-1.0, 120.0, 3600.0].enumerated() {
      let issue = now + Double(i) * 86400
      let token = try gate.claim(at: issue, in: la)!
      try check(!gate.consume(token, at: issue + delta, in: la))
      try check(!gate.consume(token, at: issue + 1, in: la))
      try check(gate.claim(at: issue + 1, in: la) == nil)
    }
    let next = now + 3 * 86400
    let disabled = try gate.claim(at: next, in: la)!
    try gate.save(MorningWindow())
    try check(gate.claim(at: next + 86400, in: la) == nil)
    try gate.save(on)
    try check(!gate.consume(disabled, at: next + 1, in: la))
    let edge = date("2026-05-21T18:59:50Z")
    let late = try gate.claim(at: edge, in: la)!
    try check(!gate.consume(late, at: edge + 10, in: la))
    try gate.save(MorningWindow(enabled: true, startMinute: 150, endMinute: 240))
    let jump = date("2026-03-08T10:00:00Z")
    try check(gate.claim(at: jump - 1, in: la) == nil)
    try check(gate.claim(at: jump, in: la) != nil)
    try gate.save(MorningWindow(enabled: true, startMinute: 60, endMinute: 120))
    let repeatHour = date("2026-11-01T08:30:00Z")
    let repeated = try gate.claim(at: repeatHour, in: la)!
    try check(gate.consume(repeated, at: repeatHour + 30, in: la))
    try check(gate.claim(at: repeatHour + 3600, in: la) == nil)
    try gate.save(MorningWindow(enabled: true, startMinute: 0, endMinute: 1440))
    let last = date("2027-01-01T07:59:59Z")
    let endToken = try gate.claim(at: last, in: la)!
    try check(!gate.consume(endToken, at: last + 1, in: la))
    try check(!gate.consume(endToken, at: last, in: ny))
    try check(gate.claim(at: last + 1, in: la) != nil)
    print("Expiry, settings changes, DST gaps and repeats, time zones and midnight passed")
  }

  static func failures(_ folder: URL) throws {
    let gate = MorningGate(directory: folder)
    try Data([0]).write(to: folder)
    try fails { try gate.save(on) }
    try fails { try gate.skipToday(at: now, in: la) }
    try FileManager.default.removeItem(at: folder)
    try gate.save(on)
    try fails { try gate.save(MorningWindow(enabled: true, startMinute: 600, endMinute: 500)) }
    try check(gate.load() == on)
    try Data([0]).write(to: folder.appendingPathComponent("window.json"))
    try fails { _ = try gate.load() }
    try fails { _ = try gate.claim(at: now, in: la) }
    try check(!gate.handledToday(at: now, in: la))
    try gate.save(on)
    let token = try gate.claim(at: now, in: la)!
    let claim = try FileManager.default.contentsOfDirectory(
      at: folder, includingPropertiesForKeys: nil
    )
    .first { $0.pathExtension == "claimed" }!
    try Data([0]).write(to: claim)
    try fails { _ = try gate.consume(token, at: now, in: la) }
    try check(gate.claim(at: now, in: la) == nil)
    print("Invalid storage, malformed preferences and damaged claim fail closed")
  }

  static func cancellation(_ folder: URL) async throws {
    let gate = MorningGate(directory: folder)
    try gate.save(on)
    let cancelled = Task.detached {
      withUnsafeCurrentTask { $0?.cancel() }
      do { _ = try gate.claim(at: now, in: la) } catch is CancellationError { return true }
      return false
    }
    let didCancel = try await cancelled.value
    try check(didCancel)
    let token = try gate.claim(at: now, in: la)!
    let cancelledOpen = Task.detached {
      withUnsafeCurrentTask { $0?.cancel() }
      do { _ = try gate.consume(token, at: now, in: la) } catch is CancellationError { return true }
      return false
    }
    let openCancelled = try await cancelledOpen.value
    try check(openCancelled)
    try check(gate.claim(at: now, in: la) == nil)
    try check(gate.consume(token, at: now, in: la))
    print("Cancelled intents leave a stable claim and no second interruption")
  }

  static func race(_ attempt: @Sendable @escaping () throws -> String?) async throws -> [String] {
    try await withThrowingTaskGroup(of: String?.self) { group in
      for _ in 0..<100 { group.addTask { try attempt() } }
      var accepted = [String]()
      for try await token in group { if let token { accepted.append(token) } }
      return accepted
    }
  }

  static func concurrency(_ folder: URL) async throws {
    try MorningGate(directory: folder).save(on)
    let issued = try await race { try MorningGate(directory: folder).claim(at: now, in: la) }
    try check(issued.count == 1)
    let accepted = try await race {
      try MorningGate(directory: folder).consume(issued[0], at: now, in: la) ? "ok" : nil
    }
    try check(accepted.count == 1)
    let gate = MorningGate(directory: folder)
    let day = now + 86400
    let token = try gate.claim(at: day, in: la)!
    let original = try gate.start(token, at: day, in: la)!
    let resumed = try await race {
      guard let nonce = try gate.claim(at: day + 1, in: la) else { return nil }
      return try gate.start(nonce, at: day + 1, in: la)?.token
    }
    try check(resumed.count == 1)
    let current = try gate.pending(at: day + 1, in: la)!
    try check(current.token == resumed[0])
    try await withThrowingTaskGroup(of: Void.self) { group in
      for i in 1...100 {
        group.addTask {
          let pass = i.isMultiple(of: 2) ? original : current
          try gate.checkpoint(pass, filmID: "noir", seconds: Double(i), at: day + 101, in: la)
        }
      }
      try await group.waitForAll()
    }
    try check(gate.pending(at: day + 101, in: la)?.seconds == 99)
    let completed = try await race {
      try gate.finish(current, at: day + 102, in: la) ? "ok" : nil
    }
    try check(completed.count == 1)
    // Whichever action acquires the record first owns the day. A background
    // callback cannot retire the new pass or resurrect a finished day.
    let tomorrow = day + 86400
    let first = try gate.claim(at: tomorrow, in: la)!
    let old = try gate.start(first, at: tomorrow, in: la)!
    let next = try gate.claim(at: tomorrow + 1, in: la)!
    async let switched = gate.start(next, at: tomorrow + 2, in: la)
    async let finished = gate.finish(old, at: tomorrow + 2, in: la)
    let (handoff, end) = try await (switched, finished)
    try check((handoff == nil) == end)
    try check(gate.status(at: tomorrow + 3, in: la) == (end ? .consumed : .unfinished))
    try check(gate.pending(at: tomorrow + 3, in: la) == handoff)
    print("Concurrent claims, redemptions, resumes, progress and finish passed across 100 tasks")
  }

  #if os(macOS)
    static func worker() throws {
      let arguments = CommandLine.arguments
      let gate = MorningGate(directory: URL(fileURLWithPath: arguments[2]))
      if arguments.count == 3 {
        if let token = try gate.claim(at: now, in: la) { print(token) }
      } else if arguments[3] == "resume" {
        if let token = try gate.claim(at: now + 86401, in: la) { print(token) }
      } else if arguments[3] == "start" {
        if let pass = try gate.start(arguments[4], at: now + 86401, in: la) { print(pass.token) }
      } else if try gate.consume(arguments[3], at: now, in: la) {
        print("accepted")
      }
    }

    static func processes(_ folder: URL) throws {
      try MorningGate(directory: folder).save(on)
      func run(_ argument: [String]) throws -> [String] {
        var workers: [(Process, Pipe)] = []
        for _ in 0..<8 {
          let child = Process()
          let pipe = Pipe()
          child.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
          child.arguments = ["worker", folder.path] + argument
          child.standardOutput = pipe
          try child.run()
          workers.append((child, pipe))
        }
        var answers = [String]()
        for (child, pipe) in workers {
          child.waitUntilExit()
          try check(child.terminationStatus == 0)
          let data = pipe.fileHandleForReading.readDataToEndOfFile()
          if !data.isEmpty {
            answers.append(String(decoding: data, as: UTF8.self).trimmingCharacters(in: .newlines))
          }
        }
        return answers
      }
      let issued = try run([])
      try check(issued.count == 1)
      try check(run(issued) == ["accepted"])
      let gate = MorningGate(directory: folder)
      let token = try gate.claim(at: now + 86400, in: la)!
      let pass = try gate.start(token, at: now + 86400, in: la)!
      try gate.checkpoint(pass, filmID: "noir", seconds: 0.75, at: now + 86400.75, in: la)
      let resumed = try run(["resume"])
      try check(resumed.count == 1)
      try check(run(["start"] + resumed) == resumed)
      try check(gate.pending(at: now + 86402, in: la)?.seconds == 0.75)
      print("Eight independent processes produced one winner per claim, start and resume")
    }
  #endif
}
