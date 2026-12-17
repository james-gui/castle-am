import FileProvider
import Foundation

/// An opt-in Files bookmark. Touch only the two Castle files in this folder.
struct PhoneFolder: Codable, Sendable, Equatable {
  static let filename = "Latest.castlebrief"
  let name: String
  private let bookmark: Data?

  enum Issue: LocalizedError {
    case denied, missing, busy, unavailable
    var errorDescription: String? {
      switch self {
      case .denied: "Folder access changed. Choose the folder again in Settings."
      case .missing: "Waiting for Latest.castlebrief. Check that the Mac saved it in this folder."
      case .busy: "Files is still syncing. Try again once Latest.castlebrief is downloaded."
      case .unavailable:
        "The brief is unavailable. Check your connection and open Files to sign in if needed."
      }
    }
  }

  /// Finder transfers land here without granting access to another app's files.
  static var onPhone: PhoneFolder { Self(name: "On this iPhone", bookmark: nil) }

  static func choose(_ url: URL) throws -> PhoneFolder {
    guard url.isFileURL else { throw Issue.denied }
    if url.standardizedFileURL == URL.documentsDirectory.standardizedFileURL { return onPhone }
    let access = url.startAccessingSecurityScopedResource()
    defer { if access { url.stopAccessingSecurityScopedResource() } }
    #if os(iOS)
      guard access else { throw Issue.denied }
    #endif
    let info = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
    guard info.isDirectory == true, info.isSymbolicLink != true else { throw Issue.denied }
    let data = try url.bookmarkData(
      options: .minimalBookmark,
      includingResourceValuesForKeys: nil, relativeTo: nil)
    return Self(name: url.lastPathComponent, bookmark: data)
  }

  /// A provider may need to download a file before granting a coordinated read.
  /// A late read is discarded. No background worker has permission to install a movie.
  func latest(wait: Duration = .seconds(3)) async throws -> Data {
    try await Self.bounded(wait: wait) { coordinator in
      try withFolder { folder in
        try Self.coordinatedPacket(
          folder.appending(path: Self.filename, directoryHint: .notDirectory), using: coordinator)
      }
    }
  }

  static func bounded(
    wait: Duration, operation: @escaping @Sendable (NSFileCoordinator) throws -> Data
  ) async throws -> Data {
    try Task.checkCancellation()
    let coordinator = NSFileCoordinator(filePresenter: nil)
    let (results, send) = AsyncStream<Result<Data, Error>>.makeStream()
    let reader = Task.detached(priority: .userInitiated) {
      let result = Result {
        try Task.checkCancellation()
        return try operation(coordinator)
      }
      if !Task.isCancelled { send.yield(result) }
    }
    let deadline = Task {
      try await Task.sleep(for: wait)
      send.yield(.failure(Issue.busy))
    }
    defer {
      send.finish()
      reader.cancel()
      // Swift task cancellation alone cannot interrupt a provider waiting to
      // grant access. cancel() may be called from any thread for this one read.
      coordinator.cancel()
      deadline.cancel()
    }
    for await result in results {
      try Task.checkCancellation()
      return try result.get()
    }
    throw CancellationError()
  }

  var allowsStyle: Bool { bookmark != nil }

  func withFolder<T>(_ body: (URL) throws -> T) throws -> T {
    var folder = URL.documentsDirectory
    var access = false
    if let bookmark {
      var stale = false
      do {
        folder = try URL(
          resolvingBookmarkData: bookmark, options: [.withoutUI],
          relativeTo: nil, bookmarkDataIsStale: &stale)
      } catch {
        throw Self.readIssue(error, resolvingFolder: true)
      }
      guard !stale, folder.isFileURL else { throw Issue.denied }
      access = folder.startAccessingSecurityScopedResource()
      #if os(iOS)
        guard access else { throw Issue.denied }
      #endif
    }
    defer { if access { folder.stopAccessingSecurityScopedResource() } }
    try Task.checkCancellation()
    return try body(folder)
  }

  static func readIssue(_ error: Error, resolvingFolder: Bool = false) -> Issue {
    switch error {
    case CocoaError.fileReadNoPermission, POSIXError.EACCES, POSIXError.EPERM:
      return .denied
    case CocoaError.fileReadNoSuchFile, CocoaError.fileNoSuchFile, POSIXError.ENOENT,
      NSFileProviderError.noSuchItem:
      // A missing folder bookmark requires a new selection. A missing file
      // can simply mean the Mac hasn't published the first brief yet.
      return resolvingFolder ? .denied : .missing
    case is NSFileProviderError, is URLError, CocoaError.ubiquitousFileUnavailable,
      CocoaError.ubiquitousFileUbiquityServerNotAvailable:
      return .unavailable
    default:
      return resolvingFolder ? .denied : .unavailable
    }
  }

  static func coordinatedPacket(_ file: URL, using coordinator: NSFileCoordinator) throws -> Data {
    try Task.checkCancellation()
    var error: NSError?
    var result: Result<Data, Error>?
    coordinator.coordinate(
      readingItemAt: file, options: [.withoutChanges], error: &error
    ) { url in
      result = Result {
        try Task.checkCancellation()
        return try PhoneEdition.readPacket(url)
      }
    }
    try Task.checkCancellation()
    if let error { throw readIssue(error) }
    guard let result else { throw Issue.unavailable }
    do { return try result.get() }
    catch where error is Issue || error is PhoneEdition.Issue || error is CancellationError {
      throw error
    } catch {
      throw readIssue(error)
    }
  }
}
#if os(iOS)
  import SwiftUI
  import UniformTypeIdentifiers

  struct DailyFolderSheet: View {
    @EnvironmentObject private var library: Library
    @State private var picking = false
    @State private var error: String?
    @State private var disconnecting = false
    @State private var finderTransfer = false

    var body: some View {
      VStack(spacing: 0) {
        SheetTop("Daily folder")
        ScrollView {
          VStack(alignment: .leading, spacing: 21) {
            if let folder = library.dailyFolder {
              VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 13) {
                  Image(systemName: "folder.fill").foregroundStyle(Color.mintGreen)
                    .font(.title2).frame(width: 42, height: 42)
                    .background(Color.mintGreen.opacity(0.1), in: Circle())
                  VStack(alignment: .leading, spacing: 4) {
                    Text(folder.name).font(.headline).lineLimit(2)
                    if library.importingBrief {
                      Text("Checking for an update…").foregroundStyle(Color.hint).font(.subheadline)
                    } else if let last = library.folderCheck, library.folderIssue == nil {
                      Text("Checked " + last.formatted(date: .abbreviated, time: .shortened))
                        .foregroundStyle(Color.labelSoft).font(.footnote)
                    } else {
                      Text(PhoneFolder.filename).font(.subheadline).foregroundStyle(Color.hint)
                    }
                  }
                }
                if let market = library.personal {
                  Hairline()
                  Label("Saved close · " + dateLabel(market.asOf), systemImage: "checkmark.circle")
                    .font(.subheadline).foregroundStyle(Color.labelSoft)
                }
                if let issue = library.folderIssue, !library.importingBrief {
                  SmallNote(issue)
                }
              }.padding(16).tile(17)
              Button {
                Task { await library.updateFromFolder() }
              } label: {
                if library.importingBrief {
                  HStack {
                    ProgressView()
                    Text("Checking…")
                  }
                } else {
                  Label("Check for updates", systemImage: "arrow.clockwise")
                }
              }.buttonStyle(ActionStyle()).disabled(library.importingBrief)
              if library.options.edition != "personal" {
                SmallNote(
                  "Replay is selected. Choose Saved close in Market data to use folder updates.")
              }
              SmallNote(
                "Castle checks for a newer close before the morning reel. If Files is slow, your saved brief still plays. An unfinished reel always resumes where you left off."
              )
              if folder.allowsStyle {
                SmallNote(
                  "To change upcoming reels, go to Reels → Morning style. Only choices you save there are written to this folder."
                )
              }
              Button("Disconnect folder", role: .destructive) { disconnecting = true }
                .font(.subheadline.weight(.medium)).frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(Color.loss).disabled(library.importingBrief)
            } else {
              Heading("Wake up to a fresh reel")
              step(
                "1", "Choose a private folder on your Mac",
                "Run Share iPhone Briefs. Pick an empty folder in iCloud Drive or another service you use in Files."
              )
              step(
                "2", "Make a personal reel",
                "Leave your Mac awake with Castle running. Each finished personal reel updates Latest.castlebrief."
              )
              step(
                "3", "Choose the same folder here",
                "Castle checks the file before your first morning reel. Your place is saved if you leave early."
              )
              Button {
                error = nil
                picking = true
              } label: {
                Label("Choose folder", systemImage: "folder")
              }.buttonStyle(ActionStyle())
              if finderTransfer {
                Button("Use Castle’s iPhone folder") {
                  Task { await library.connectFolder(.onPhone) }
                }.buttonStyle(ActionStyle(filled: false))
                SmallNote(
                  "For USB transfers, replace Latest.castlebrief in Castle AM using Finder.")
              }
              SmallNote(
                "Only use a folder you control. The file includes your simulated holdings and video. Anyone with access to the folder can read it."
              )
            }
            if let error { Text(error).font(.footnote).foregroundStyle(Color.loss) }
          }.padding(20).padding(.bottom, 16)
        }.scrollIndicators(.hidden)
      }
      .onAppear {
        finderTransfer = FileManager.default.fileExists(
          atPath: URL.documentsDirectory.appending(path: PhoneFolder.filename).path)
      }
      .fileImporter(isPresented: $picking, allowedContentTypes: [.folder]) { result in
        do {
          let folder = try PhoneFolder.choose(result.get())
          Task { await library.connectFolder(folder) }
        } catch CocoaError.userCancelled {} catch {
          self.error = "Couldn’t open this folder. Choose a private folder in Files."
        }
      }
      .confirmationDialog(
        "Disconnect this folder?", isPresented: $disconnecting, titleVisibility: .visible
      ) {
        Button("Disconnect", role: .destructive) {
          error = nil
          library.disconnectFolder()
        }
        Button("Cancel", role: .cancel) {}
      } message: {
        Text(
          "Your saved brief stays on this iPhone. Existing style choices stay in the folder. To stop writing new briefs, disable sharing on your Mac too."
        )
      }
    }

    private func step(_ number: String, _ title: String, _ detail: String) -> some View {
      HStack(alignment: .top, spacing: 13) {
        Text(number).font(.subheadline.bold()).foregroundStyle(Color.mintGreen)
          .frame(width: 27, height: 27).background(Color.mintGreen.opacity(0.11), in: Circle())
        VStack(alignment: .leading, spacing: 5) {
          Text(title).font(.body.weight(.semibold))
          Text(detail).font(.subheadline).foregroundStyle(Color.labelSoft)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
    }
  }
#endif
