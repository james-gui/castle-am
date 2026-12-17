import Foundation

/// Local wall-clock minutes. The start is inclusive and the end is exclusive.
struct MorningWindow: Codable, Equatable, Sendable {
  var enabled = false
  var startMinute = 5 * 60
  var endMinute = 12 * 60

  var isValid: Bool {
    startMinute >= 0 && startMinute < endMinute && endMinute <= 24 * 60
  }

  func contains(at now: Date = Date(), in zone: TimeZone = .current) -> Bool {
    guard enabled, isValid, now.timeIntervalSinceReferenceDate.isFinite else { return false }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    let components = calendar.dateComponents([.hour, .minute], from: now)
    guard let hour = components.hour, let minute = components.minute else { return false }
    return (startMinute..<endMinute).contains(hour * 60 + minute)
  }
}

/// An intent claims a day before foregrounding. The app redeems the opaque nonce once.
/// A failed handoff leaves the day claimed to prevent an automatic interruption loop.
struct MorningGate: Sendable {
  enum Status: String, Sendable { case unclaimed, claimed, consumed, skipped }
  enum Failure: Error { case invalidWindow, invalidDate, invalidDirectory }

  private struct Settings: Codable {
    let window: MorningWindow
    let revision: UUID
  }
  private struct Claim: Codable {
    let nonce: UUID
    let revision: UUID
    let issuedAt: Date
  }

  private let directory: URL
  private static let lock = NSLock()
  private static let lifetime: TimeInterval = 120

  init(directory: URL) {
    self.directory = directory
  }

  func load() throws -> MorningWindow {
    try Self.lock.withLock { try settings()?.window ?? MorningWindow() }
  }

  func save(_ window: MorningWindow) throws {
    guard window.isValid else { throw Failure.invalidWindow }
    try Self.lock.withLock {
      try prepare()
      // Saving a new schedule invalidates any handoff issued under the old one.
      let data = try JSONEncoder().encode(Settings(window: window, revision: UUID()))
      try data.write(to: directory.appendingPathComponent("window.json"), options: .atomic)
    }
  }

  func claim(at now: Date = Date(), in zone: TimeZone = .current) throws -> String? {
    try Self.lock.withLock {
      try Task.checkCancellation()
      guard let settings = try settings(), settings.window.contains(at: now, in: zone) else {
        return nil
      }
      let day = try key(now, zone)
      guard try decision(day) == .unclaimed else { return nil }
      let claim = Claim(nonce: UUID(), revision: settings.revision, issuedAt: now)
      let data = try JSONEncoder().encode(claim)
      guard try mark(day, .claimed, data) else { return nil }
      return claim.nonce.uuidString
    }
  }

  func consume(_ nonce: String, at now: Date = Date(), in zone: TimeZone = .current) throws -> Bool {
    guard let id = UUID(uuidString: nonce) else { return false }
    return try Self.lock.withLock {
      try Task.checkCancellation()
      let day = try key(now, zone)
      guard try decision(day) == .claimed, let data = try read(file(day, .claimed)) else {
        return false
      }
      let claim = try JSONDecoder().decode(Claim.self, from: data)
      guard claim.nonce == id else { return false }
      let current = try settings()
      // Retire the matching nonce even when it expired or the clock moved backwards.
      guard try mark(day, .consumed) else { return false }
      let age = now.timeIntervalSince(claim.issuedAt)
      return (0..<Self.lifetime).contains(age) && current?.revision == claim.revision
        && current?.window.contains(at: now, in: zone) == true
    }
  }

  func skipToday(at now: Date = Date(), in zone: TimeZone = .current) throws {
    try Self.lock.withLock {
      let day = try key(now, zone)
      try prepare()
      _ = try mark(day, .skipped)
    }
  }

  func status(at now: Date = Date(), in zone: TimeZone = .current) throws -> Status {
    try Self.lock.withLock { try decision(key(now, zone)) }
  }

  func handledToday(at now: Date = Date(), in zone: TimeZone = .current) throws -> Bool {
    try status(at: now, in: zone) != .unclaimed
  }

  private func settings() throws -> Settings? {
    guard let data = try read(directory.appendingPathComponent("window.json")) else { return nil }
    let saved = try JSONDecoder().decode(Settings.self, from: data)
    guard saved.window.isValid else { throw Failure.invalidWindow }
    return saved
  }

  private func key(_ date: Date, _ zone: TimeZone) throws -> String {
    guard date.timeIntervalSinceReferenceDate.isFinite else { throw Failure.invalidDate }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    let parts = calendar.dateComponents([.year, .month, .day], from: date)
    guard let year = parts.year, let month = parts.month, let day = parts.day else {
      throw Failure.invalidDate
    }
    return "\(year)-\(month)-\(day)"
  }

  private func file(_ day: String, _ status: Status) -> URL {
    directory.appendingPathComponent(day + "." + status.rawValue)
  }

  private func decision(_ day: String) throws -> Status {
    for status in [Status.skipped, .consumed, .claimed] {
      if try read(file(day, status)) != nil { return status }
    }
    return .unclaimed
  }

  private func prepare() throws {
    guard directory.isFileURL else { throw Failure.invalidDirectory }
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  }

  private func read(_ url: URL) throws -> Data? {
    guard url.isFileURL else { throw Failure.invalidDirectory }
    do { return try Data(contentsOf: url) }
    catch CocoaError.fileReadNoSuchFile { return nil }
  }

  // Create-only writes also exclude a second process racing to register the same action.
  private func mark(_ day: String, _ status: Status, _ data: Data = Data([1])) throws -> Bool {
    do {
      try data.write(to: file(day, status), options: .withoutOverwriting)
      return true
    } catch CocoaError.fileWriteFileExists { return false }
  }
}
