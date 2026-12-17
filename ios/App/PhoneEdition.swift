import AVFoundation
import Foundation
import ImageIO

/// A portable, offline market close from a picked file or an opted-in folder.
/// No URLs in the document are requested while opening it.
struct PhoneEdition: Codable, Sendable {
  let market: Market
  let episode: Episode

  static let directory = URL.applicationSupportDirectory
    .appending(path: "PhoneBriefs", directoryHint: .isDirectory)

  enum Issue: LocalizedError {
    case invalid, tooLarge, mismatch, media, conflict, older
    var errorDescription: String? {
      switch self {
      case .invalid: "Choose a .castlebrief file from Prepare iPhone Brief on your Mac."
      case .tooLarge: "The brief is too large. Export a shorter reel on your Mac."
      case .mismatch: "The reel doesn’t match the portfolio. Export the brief again."
      case .media: "The video, narration or cover is incomplete. Export the brief again."
      case .older: "The brief in this folder is older than the one on your phone."
      case .conflict:
        "A different movie already uses this identifier. Make a fresh reel on your Mac."
      }
    }
  }

  private struct Packet: Decodable {
    let version: Int
    let market: Data
    let episode: Data
    let cover: Data
    let video: Data
  }

  static func load(in root: URL = directory) -> PhoneEdition? {
    guard root.isFileURL,
      let data = try? Data(contentsOf: root.appending(path: "current.json")),
      let edition = try? JSONDecoder().decode(PhoneEdition.self, from: data),
      (try? edition.validate()) != nil
    else { return nil }
    let folder = root.appending(path: edition.episode.id, directoryHint: .isDirectory)
    guard
      ["film.mp4", "cover.jpg"].allSatisfy({
        FileManager.default.fileExists(atPath: folder.appending(path: $0).path)
      })
    else { return nil }
    return edition
  }

  static func install(from source: URL, in root: URL = directory) async throws -> PhoneEdition {
    guard source.isFileURL, root.isFileURL else { throw Issue.invalid }
    let packet = try await PhoneFolder.bounded(wait: .seconds(15)) { coordinator in
      let permission = source.startAccessingSecurityScopedResource()
      defer { if permission { source.stopAccessingSecurityScopedResource() } }
      return try PhoneFolder.coordinatedPacket(source, using: coordinator)
    }
    return try await install(packet, in: root)
  }

  // iCloud calls the stale local copy "downloaded". Only "current" confirms
  // freshness. Local transfers and other providers may omit these keys.
  static func checkDownload(_ status: URLUbiquitousItemDownloadingStatus?, error: NSError?) throws {
    if error != nil { throw PhoneFolder.Issue.unavailable }
    if let status, status != .current { throw PhoneFolder.Issue.busy }
  }

  static func readPacket(_ source: URL) throws -> Data {
    guard source.isFileURL else { throw Issue.invalid }
    var current = source
    current.removeAllCachedResourceValues()
    let info = try current.resourceValues(forKeys: [
      .isRegularFileKey, .fileSizeKey, .isSymbolicLinkKey,
      .ubiquitousItemDownloadingStatusKey, .ubiquitousItemDownloadingErrorKey,
    ])
    guard info.isSymbolicLink != true else { throw PhoneFolder.Issue.denied }
    try checkDownload(
      info.ubiquitousItemDownloadingStatus, error: info.ubiquitousItemDownloadingError)
    guard info.isRegularFile == true else { throw Issue.invalid }
    let mb = 1_048_576
    guard let size = info.fileSize, size > 0 else { throw Issue.invalid }
    guard size <= 88 * mb else { throw Issue.tooLarge }
    try Task.checkCancellation()
    let file = try FileHandle(forReadingFrom: source)
    defer { try? file.close() }
    var raw = Data()
    raw.reserveCapacity(size)
    while raw.count <= size {
      try Task.checkCancellation()
      guard let chunk = try file.read(upToCount: min(mb, size + 1 - raw.count)), !chunk.isEmpty
      else { break }
      raw.append(chunk)
    }
    guard raw.count == size else { throw Issue.invalid }
    return raw
  }

  static func install(_ raw: Data, in root: URL = directory, newerOnly: Bool = false)
    async throws -> PhoneEdition
  {
    try Task.checkCancellation()
    let mb = 1_048_576
    let fm = FileManager.default
    guard root.isFileURL, raw.count <= 88 * mb, raw.starts(with: "bplist00".utf8),
      let packet = try? PropertyListDecoder().decode(Packet.self, from: raw),
      packet.version == 1
    else { throw Issue.invalid }
    guard packet.market.count <= 2 * mb, packet.episode.count <= 2 * mb,
      packet.video.count <= 80 * mb, packet.cover.count <= 3 * mb
    else { throw Issue.tooLarge }
    let decoder = JSONDecoder()
    guard let book = try? decoder.decode(Market.self, from: packet.market),
      let film = try? decoder.decode(Episode.self, from: packet.episode)
    else { throw Issue.invalid }
    let edition = PhoneEdition(market: book, episode: film)
    try edition.validate()
    if newerOnly {
      guard let stamped = Self.timestamp(film.createdAt) else { throw Issue.invalid }
      if let saved = load(in: root) {
        if saved.episode.id == film.id { return saved }
        let previous = Self.timestamp(saved.episode.createdAt) ?? Date.distantPast
        guard
          film.asOf > saved.episode.asOf
            || (film.asOf == saved.episode.asOf && stamped > previous)
        else { throw Issue.older }
      }
    }

    // Never unpack a supplied path. Only the fixed media names and an already
    // validated opaque ID can be written below Application Support.
    try fm.createDirectory(at: root, withIntermediateDirectories: true)
    // Stage on the destination volume in a unique temporary directory. A kill
    // during validation leaves no half-built movie in permanent app storage.
    let workspace = try fm.url(
      for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: root, create: true)
    defer { try? fm.removeItem(at: workspace) }
    let temp = workspace.appending(path: "Media", directoryHint: .isDirectory)
    try fm.createDirectory(at: temp, withIntermediateDirectories: false)
    let video = temp.appending(path: "film.mp4")
    try packet.video.write(to: video)
    try packet.cover.write(to: temp.appending(path: "cover.jpg"))
    try await edition.validateMedia(video, cover: packet.cover, bytes: packet.video)
    try Task.checkCancellation()
    let final = root.appending(path: film.id, directoryHint: .isDirectory)
    if fm.fileExists(atPath: final.path) {
      guard fm.contentsEqual(atPath: video.path, andPath: final.appending(path: "film.mp4").path),
        fm.contentsEqual(
          atPath: temp.appending(path: "cover.jpg").path,
          andPath: final.appending(path: "cover.jpg").path)
      else { throw Issue.conflict }
    } else {
      try fm.moveItem(at: temp, to: final)
    }
    // Commit only after the files are playable. An interrupted or invalid
    // import always leaves the prior close available on the next launch.
    let index = try JSONEncoder().encode(edition)
    try Task.checkCancellation()
    try index.write(to: root.appending(path: "current.json"), options: .atomic)
    return edition
  }

  private static func timestamp(_ raw: String) -> Date? {
    guard raw.utf8.count <= 50 else { return nil }
    let iso = ISO8601DateFormatter()
    if let date = iso.date(from: raw) { return date }
    iso.formatOptions.insert(.withFractionalSeconds)
    return iso.date(from: raw)
  }

  private func validate() throws {
    let book = market
    let film = episode
    let count = book.dates.count
    func close(_ a: Double, _ b: Double) -> Bool { abs(a - b) <= 0.021 }
    func price(_ value: Double) -> Bool { value.isFinite && (0.0001...1e10).contains(value) }
    let positions = Dictionary(
      uniqueKeysWithValues: Market.sample.holdings.map { ($0.symbol, $0.shares) })
    guard book.provider == "Massive", film.provider == book.provider, !book.stale,
      book.hasDailyCloses,
      (2...2500).contains(count), book.history.count == count, book.history.allSatisfy(price),
      book.dates.allSatisfy({ $0.wholeMatch(of: #/[0-9]{4}-[0-9]{2}-[0-9]{2}/#) != nil }),
      zip(book.dates, book.dates.dropFirst()).allSatisfy({ $0 < $1 }),
      book.holdings.count == positions.count,
      Set(book.holdings.map(\.symbol)) == Set(positions.keys),
      positions[book.lead] != nil, film.lead == book.lead,
      close(book.history[count - 1], book.total),
      close(book.history[count - 2], book.previousTotal),
      close(book.total - book.previousTotal, book.change),
      close(book.changePct, book.change * 100 / book.previousTotal),
      film.id.wholeMatch(of: #/[a-f0-9]{32}/#) != nil, film.asOf == book.asOf,
      close(film.total, book.total), close(film.change, book.change),
      (1...90).contains(film.duration), (1...40).contains(film.chapters.count),
      film.title.count <= 240, ["full", "quick"].contains(film.length),
      SharedLook(rawValue: film.style.treatment) != nil, film.style.palette.count == 3,
      film.style.palette.allSatisfy({ $0.wholeMatch(of: #/#[a-fA-F0-9]{6}/#) != nil }),
      (0.5...2).contains(film.style.pace)
    else { throw Issue.mismatch }
    for asset in book.holdings {
      guard positions[asset.symbol] == asset.shares, asset.history.count == count,
        asset.name.count <= 128, asset.history.allSatisfy(price),
        close(asset.price, asset.history[count - 1]),
        close(asset.previousPrice, asset.history[count - 2]),
        close(asset.price * Double(asset.shares), asset.value),
        close((asset.price - asset.previousPrice) * Double(asset.shares), asset.change),
        close(asset.changePct, (asset.price - asset.previousPrice) * 100 / asset.previousPrice),
        close(asset.weight, asset.value * 100 / book.total)
      else { throw Issue.mismatch }
    }
    let iso = ISO8601DateFormatter()
    iso.formatOptions = [.withFullDate]
    iso.timeZone = .gmt
    for i in book.dates.indices {
      let date = book.dates[i]
      let sum = book.holdings.reduce(0.0) { $0 + $1.history[i] * Double($1.shares) }
      guard let parsed = iso.date(from: date), iso.string(from: parsed) == date,
        abs(sum - book.history[i]) <= 0.041
      else { throw Issue.mismatch }
    }
    guard close(book.total, book.holdings.reduce(0) { $0 + $1.value }),
      close(book.change, book.holdings.reduce(0) { $0 + $1.change }),
      book.news.count <= 120, Set(book.news.map(\.id)).count == book.news.count
    else { throw Issue.mismatch }
    var end = 0.0
    for chapter in film.chapters {
      guard chapter.at >= 0, abs(chapter.at - end) <= 0.15, chapter.duration > 0,
        chapter.text.count < 2048, chapter.title.count <= 240
      else { throw Issue.mismatch }
      end = chapter.at + chapter.duration
    }
    guard abs(end - film.duration) <= 0.15 else { throw Issue.mismatch }
    for article in book.news + film.chapters.compactMap(\.source) {
      guard article.url.utf8.count <= 2048, article.title.count < 2048,
        article.summary.count < 8192,
        let url = URLComponents(string: article.url), url.scheme == "https",
        let host = url.host?.lowercased(),
        host.wholeMatch(of: #/(?:[a-z0-9][a-z0-9-]{0,62}\.)+[a-z]{2,63}/#) != nil,
        ![".local", ".localhost", ".lan", ".internal"].contains(where: host.hasSuffix),
        url.query == nil, url.fragment == nil, url.port == nil, url.user == nil, url.password == nil
      else { throw Issue.invalid }
    }
  }

  private func validateMedia(_ file: URL, cover: Data, bytes: Data) async throws {
    // Fast-start MP4s can look playable from their headers even after a
    // transfer cut off halfway through the movie. Check every outer box.
    var offset = bytes.startIndex
    for tag in ["ftyp", "moov", "free", "mdat"] {
      guard bytes.endIndex - offset >= 8,
        bytes[(offset + 4)..<(offset + 8)].elementsEqual(tag.utf8)
      else { throw Issue.media }
      let length = bytes[offset..<(offset + 4)].reduce(0) { ($0 << 8) | Int($1) }
      guard length >= (tag == "mdat" ? 1024 : 8), length <= bytes.endIndex - offset else {
        throw Issue.media
      }
      offset += length
    }
    guard offset == bytes.endIndex, cover.starts(with: [0xff, 0xd8, 0xff]),
      cover.suffix(2).elementsEqual([0xff, 0xd9]),
      let src = CGImageSourceCreateWithData(cover as CFData, nil),
      let info = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
      let width = info[kCGImagePropertyPixelWidth] as? Int,
      let height = info[kCGImagePropertyPixelHeight] as? Int,
      (1...4096).contains(width), (1...4096).contains(height), width < height,
      CGImageSourceCreateImageAtIndex(
        src, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) != nil
    else { throw Issue.media }
    let asset = AVURLAsset(
      url: file,
      options: [
        AVURLAssetReferenceRestrictionsKey: AVAssetReferenceRestrictions.forbidAll.rawValue
      ])
    guard try await asset.load(.isPlayable),
      abs(try await asset.load(.duration).seconds - episode.duration) < 0.25,
      let video = try await asset.loadTracks(withMediaType: .video).first,
      let audio = try await asset.loadTracks(withMediaType: .audio).first,
      try await audio.load(.timeRange).duration.seconds >= episode.duration - 0.25,
      try await video.load(.timeRange).duration.seconds >= episode.duration - 0.25
    else { throw Issue.media }
    let size = try await video.load(.naturalSize)
    guard size.width > 0, size.width < size.height, size.height <= 4096 else { throw Issue.media }
  }
}

extension PhoneEdition {
  static func remove(_ episode: Episode, in root: URL = directory) throws {
    guard let edition = load(in: root), edition.episode.id == episode.id else {
      throw Issue.invalid
    }
    try FileManager.default.removeItem(at: root.appending(path: "current.json"))
  }

  // Retain at most the active close plus a film still being watched. Only
  // opaque IDs under our own media directory can be retired.
  static func prune(keeping ids: [String?]) {
    let fm = FileManager.default
    let keep = Set(ids.compactMap { $0 })
    guard let children = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
    else { return }
    for child in children {
      let name = child.lastPathComponent
      if name.wholeMatch(of: #/[a-f0-9]{32}/#) != nil && !keep.contains(name) {
        try? fm.removeItem(at: child)
      }
    }
  }
}

#if os(iOS)
  import SwiftUI
  import UniformTypeIdentifiers

  struct ImportPhoneBrief: View {
    @EnvironmentObject private var library: Library
    @State private var choosing = false
    @State private var showTransfers = false
    @State private var transfers: [URL] = []
    @State private var message = ""
    var didImport: () -> Void = {}

    var body: some View {
      VStack(alignment: .leading, spacing: 10) {
        Button {
          message = ""
          transfers = Self.transferredBriefs()
          if transfers.isEmpty {
            choosing = true
          } else {
            showTransfers = true
          }
        } label: {
          if library.importingBrief {
            HStack {
              ProgressView()
              Text("Checking brief…")
            }
          } else {
            Label("Import brief", systemImage: "square.and.arrow.down")
          }
        }.buttonStyle(ActionStyle(filled: false)).disabled(library.importingBrief)
        if !message.isEmpty {
          Text(message).font(.footnote).foregroundStyle(Color.loss)
        } else {
          SmallNote(
            "Choose a .castlebrief from your Mac to replace the saved close and reel."
          )
        }
      }
      .confirmationDialog(
        "Choose a transferred brief", isPresented: $showTransfers, titleVisibility: .visible
      ) {
        ForEach(transfers, id: \.self) { url in
          Button(url.deletingPathExtension().lastPathComponent) { handle(.success(url)) }
        }
        Button("Browse Files") { choosing = true }
        Button("Cancel", role: .cancel) {}
      }
      .fileImporter(
        isPresented: $choosing,
        allowedContentTypes: [
          UTType(exportedAs: "com.jamesgui.castleam.brief", conformingTo: .data)
        ], onCompletion: handle
      )
    }

    // The Files picker may open in a different provider. List Finder transfers
    // already in this app's private Documents folder without a second browse.
    private static func transferredBriefs() -> [URL] {
      let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey]
      let items = try? FileManager.default.contentsOfDirectory(
        at: .documentsDirectory, includingPropertiesForKeys: Array(keys),
        options: [.skipsHiddenFiles])
      return (items ?? []).filter { item in
        guard item.pathExtension.lowercased() == "castlebrief",
          let info = try? item.resourceValues(forKeys: keys)
        else { return false }
        return info.isRegularFile == true && info.isSymbolicLink != true
      }.sorted {
        $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedDescending
      }
    }

    private func handle(_ result: Result<URL, Error>) {
      Task {
        do {
          let source = try result.get()
          try await library.importBrief(from: source)
          didImport()
          if let market = library.personal {
            library.announce("Saved " + dateLabel(market.asOf) + " close and reel")
          }
        } catch CocoaError.userCancelled {} catch {
          message =
            (error as? PhoneEdition.Issue)?.errorDescription
            ?? "Couldn’t read this brief. Make sure it’s downloaded in Files and try again."
        }
      }
    }
  }
#endif
