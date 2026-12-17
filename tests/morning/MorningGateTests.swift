import Foundation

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
    try clocks(root.appendingPathComponent("clock"))
    try failures(root.appendingPathComponent("failure"))
    try await cancellation(root.appendingPathComponent("cancel"))
    try await concurrency(root.appendingPathComponent("threads"))
    #if os(macOS)
      try processes(root.appendingPathComponent("processes"))
    #endif
    print("MorningGate tests passed")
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
    print("Default off, read-only checks, boundaries, invalid windows and local-time persistence passed")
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
    try check(gate.claim(at: repeatHour, in: la) != nil)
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
    let claim = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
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
    print("100 concurrent claims and 100 redemptions produced one winner each")
  }

  #if os(macOS)
    static func worker() throws {
      let arguments = CommandLine.arguments
      let gate = MorningGate(directory: URL(fileURLWithPath: arguments[2]))
      if arguments.count == 3 {
        if let token = try gate.claim(at: now, in: la) { print(token) }
      } else if try gate.consume(arguments[3], at: now, in: la) { print("accepted") }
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
      print("Eight independent processes produced one claim and one redemption")
    }
  #endif
}
