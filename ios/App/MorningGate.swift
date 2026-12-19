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

/// Only the active player may update progress or finish. A resume rotates its token.
struct MorningPass: Codable, Equatable, Sendable {
  let token: String
  let filmID: String?
  let seconds: Double
  // Optional to keep existing checkpoints readable across upgrades.
  var replacing: Bool? = nil
}

/// Allow one foreground request at a time. If iOS never opens the player,
/// a future app open can try again once the first request expires.
struct MorningGate: Sendable {
  enum Status: String, Sendable { case unclaimed, claimed, unfinished, consumed, skipped }
  enum Failure: Error { case invalidWindow, invalidDate, invalidDirectory }

  private struct Settings: Codable {
    let window: MorningWindow
    let revision: UUID
  }
  private struct Claim: Codable {
    // A fresh nonce is outstanding until start promotes it to the player's
    // token. Nil retires a failed handoff without erasing the previous pass.
    var nonce: UUID?
    let revision: UUID
    let issuedAt: Date
    var pass: MorningPass?
    var updatedAt: Date?

    var started: Bool { nonce != nil && pass?.token == nonce?.uuidString }
    var progressDate: Date { updatedAt ?? issuedAt }

    func isValid(_ settings: Settings?, at now: Date, in zone: TimeZone) -> Bool {
      (0..<MorningGate.lifetime).contains(now.timeIntervalSince(issuedAt))
        && settings?.revision == revision && settings?.window.contains(at: now, in: zone) == true
    }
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
    try transaction {
      try prepare()
      // Saving a new schedule invalidates any handoff issued under the old one.
      let data = try JSONEncoder().encode(Settings(window: window, revision: UUID()))
      try data.write(to: directory.appendingPathComponent("window.json"), options: .atomic)
    }
  }

  func claim(at now: Date = Date(), in zone: TimeZone = .current) throws -> String? {
    try transaction {
      try Task.checkCancellation()
      guard let settings = try settings(), settings.window.contains(at: now, in: zone) else {
        return nil
      }
      let day = try key(now, zone)
      guard try closed(day) == nil else { return nil }
      let nonce = UUID()
      var claim = Claim(nonce: nonce, revision: settings.revision, issuedAt: now)
      if let data = try read(file(day, .claimed)) {
        // A check already in flight at the last start or checkpoint cannot
        // create a second handoff. No fixed delay penalizes a quick return.
        guard let previous = try? JSONDecoder().decode(Claim.self, from: data),
          now > previous.progressDate,
          previous.started || now.timeIntervalSince(previous.issuedAt) >= Self.lifetime
        else { return nil }
        claim.pass = previous.pass
        claim.updatedAt = previous.updatedAt
        try store(claim, day)
      } else {
        guard try mark(day, .claimed, JSONEncoder().encode(claim)) else { return nil }
      }
      return nonce.uuidString
    }
  }

  /// A successful handoff transfers ownership. Until then the old player can
  /// still send its final checkpoint or finish and cancel the pending handoff.
  func start(_ token: String, at now: Date = Date(), in zone: TimeZone = .current) throws
    -> MorningPass?
  {
    guard let id = UUID(uuidString: token) else { return nil }
    return try transaction {
      try Task.checkCancellation()
      let day = try key(now, zone)
      guard var claim = try openClaim(day), claim.nonce == id, !claim.started else { return nil }
      guard try claim.isValid(settings(), at: now, in: zone), now >= claim.progressDate else {
        claim.nonce = nil
        try store(claim, day)
        return nil
      }
      let pass = MorningPass(
        token: id.uuidString, filmID: claim.pass?.filmID, seconds: claim.pass?.seconds ?? 0,
        replacing: claim.pass?.replacing)
      claim.pass = pass
      claim.updatedAt = now
      try store(claim, day)
      return pass
    }
  }

  /// A person who opened Settings can rescue a failed foreground handoff.
  /// Retire the old nonce without resetting a watched or deliberately skipped day.
  func recoverHandoff(
    resuming: Bool = false, matching token: String? = nil, onlyIfUnstarted: Bool = false,
    at now: Date = Date(), in zone: TimeZone = .current
  ) throws -> MorningPass? {
    try transaction {
      let day = try key(now, zone)
      guard try settings()?.window.enabled == true, var claim = try openClaim(day),
        !onlyIfUnstarted || !claim.started,
        (claim.pass != nil) == resuming, token == nil || claim.pass?.token == token,
        now >= claim.progressDate
      else { return nil }
      let nonce = UUID()
      // A second app may have requested a resume without reaching the foreground.
      // Retain the position but make the manual player the only active owner.
      let pass = MorningPass(
        token: nonce.uuidString, filmID: claim.pass?.filmID, seconds: claim.pass?.seconds ?? 0,
        replacing: claim.pass?.replacing)
      claim.nonce = nonce
      claim.pass = pass
      claim.updatedAt = now
      try store(claim, day)
      return pass
    }
  }

  /// Explicit in-app continuation can cross the window's end on the same day.
  func pending(at now: Date = Date(), in zone: TimeZone = .current) throws -> MorningPass? {
    try Self.lock.withLock {
      guard try settings()?.window.enabled == true,
        let claim = try openClaim(key(now, zone)), now >= claim.progressDate
      else { return nil }
      return claim.pass
    }
  }

  func checkpoint(
    _ pass: MorningPass, filmID: String, seconds: Double, at now: Date = Date(),
    in zone: TimeZone = .current
  ) throws {
    guard filmID.wholeMatch(of: #/[A-Za-z0-9_-]{1,64}/#) != nil,
      seconds.isFinite, (0...3600).contains(seconds)
    else { return }
    try transaction {
      let day = try key(now, zone)
      guard var claim = try openClaim(day), let current = claim.pass, current.token == pass.token,
        now >= claim.progressDate,
        current.filmID == nil || (current.filmID == filmID && seconds > current.seconds)
      else { return }
      claim.pass = MorningPass(token: current.token, filmID: filmID, seconds: seconds)
      claim.updatedAt = now
      try store(claim, day)
    }
  }

  /// The selected movie is missing and the viewer requested a replacement.
  /// Reset the movie identity while keeping today's requirement unfinished.
  func replaceMissing(_ pass: MorningPass, at now: Date = Date(), in zone: TimeZone = .current)
    throws -> Bool
  {
    try transaction {
      let day = try key(now, zone)
      guard var claim = try openClaim(day), claim.pass?.token == pass.token,
        now >= claim.progressDate
      else { return false }
      let nonce = UUID()
      claim.nonce = nonce
      claim.pass = MorningPass(token: nonce.uuidString, filmID: nil, seconds: 0, replacing: true)
      claim.updatedAt = now
      try store(claim, day)
      return true
    }
  }

  @discardableResult
  func finish(_ pass: MorningPass, at now: Date = Date(), in zone: TimeZone = .current) throws
    -> Bool
  {
    try close(pass, as: .consumed, at: now, in: zone)
  }

  @discardableResult
  func skip(_ pass: MorningPass, at now: Date = Date(), in zone: TimeZone = .current) throws -> Bool
  {
    try close(pass, as: .skipped, at: now, in: zone)
  }

  private func close(_ pass: MorningPass, as status: Status, at now: Date, in zone: TimeZone) throws
    -> Bool
  {
    try transaction {
      let day = try key(now, zone)
      guard let claim = try openClaim(day), claim.pass?.token == pass.token,
        now >= claim.progressDate
      else { return false }
      return try retire(day, status)
    }
  }

  func skipToday(at now: Date = Date(), in zone: TimeZone = .current) throws {
    try transaction {
      let day = try key(now, zone)
      try prepare()
      _ = try retire(day, .skipped)
    }
  }

  func status(at now: Date = Date(), in zone: TimeZone = .current) throws -> Status {
    try Self.lock.withLock {
      let day = try key(now, zone)
      if let status = try closed(day) { return status }
      guard let data = try read(file(day, .claimed)) else { return .unclaimed }
      return (try? JSONDecoder().decode(Claim.self, from: data))?.pass == nil
        ? .claimed : .unfinished
    }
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

  private func closed(_ day: String) throws -> Status? {
    for status in [Status.skipped, .consumed] {
      if try read(file(day, status)) != nil { return status }
    }
    return nil
  }

  private func openClaim(_ day: String) throws -> Claim? {
    guard try closed(day) == nil, let data = try read(file(day, .claimed)) else { return nil }
    return try JSONDecoder().decode(Claim.self, from: data)
  }

  private func store(_ claim: Claim, _ day: String) throws {
    try JSONEncoder().encode(claim).write(to: file(day, .claimed), options: .atomic)
  }

  private func retire(_ day: String, _ status: Status) throws -> Bool {
    // Write the terminal marker first. Progress and tokens can then be removed
    // without reopening the day, even if the process ends during cleanup.
    guard try mark(day, status) else { return false }
    try? FileManager.default.removeItem(at: file(day, .claimed))
    return true
  }

  // A checkpoint and a new handoff both replace the same tiny day record.
  // Serialize the read-modify-write across callers, including other processes.
  private func transaction<T>(_ body: () throws -> T) throws -> T {
    guard directory.isFileURL else { throw Failure.invalidDirectory }
    return try Self.lock.withLock {
      var error: NSError?
      var result: Result<T, Error>?
      NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: directory, error: &error) {
        _ in
        result = Result { try body() }
      }
      if let error { throw error }
      guard let result else { throw CocoaError(.fileWriteUnknown) }
      return try result.get()
    }
  }

  private func prepare() throws {
    guard directory.isFileURL else { throw Failure.invalidDirectory }
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  }

  private func read(_ url: URL) throws -> Data? {
    guard url.isFileURL else { throw Failure.invalidDirectory }
    do { return try Data(contentsOf: url) } catch CocoaError.fileReadNoSuchFile { return nil }
  }

  // Create-only writes also exclude a second process racing to register the same action.
  private func mark(_ day: String, _ status: Status, _ data: Data = Data([1])) throws -> Bool {
    do {
      try data.write(to: file(day, status), options: .withoutOverwriting)
      return true
    } catch CocoaError.fileWriteFileExists { return false }
  }
}
