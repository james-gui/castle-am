import Foundation

/// The entire phone-to-Mac format. Never serialize Options or Inspiration here.
/// Personal scheduling, price source, narration text, clips and URLs stay out.
struct PhoneStyle: Codable, Equatable, Sendable {
  static let filename = "MorningStyle.json"
  let version: Int
  let style: ReelStyle?
  let voice: String?
  let music: Bool?
  let length: String?
  let useMac: Bool?

  init(_ choices: Options?) {
    version = 1
    style = choices?.style
    voice = choices?.voice
    music = choices?.music
    length = choices?.length
    useMac = choices == nil ? true : nil
  }

  enum Issue: LocalizedError {
    case invalid, conflict
    var errorDescription: String? {
      switch self {
      case .invalid: "Choose a supported style and voice before saving."
      case .conflict:
        "A different file uses MorningStyle.json. Move it out of the folder and try again."
      }
    }
  }

  func encoded() throws -> Data {
    guard version == 1 else { throw Issue.invalid }
    if let style {
      guard useMac == nil, music != nil, voice == "heart" || voice == "michael",
        length == "quick" || length == "full", SharedLook(rawValue: style.treatment) != nil,
        ["spring", "smooth", "snap"].contains(style.motion),
        ["clean", "grain", "halftone"].contains(style.texture),
        ["steady", "kinetic"].contains(style.type),
        ["hard", "wipe", "dissolve"].contains(style.cut),
        (0.9...1.15).contains(style.pace), style.palette.count == 3,
        style.palette.allSatisfy({ $0.wholeMatch(of: #/#[a-fA-F0-9]{6}/#) != nil })
      else { throw Issue.invalid }
    } else {
      guard self == Self(nil) else { throw Issue.invalid }
    }
    let writer = JSONEncoder()
    writer.outputFormatting = [.sortedKeys]
    return try writer.encode(self)
  }

  private func existingPreset(_ url: URL) throws -> Bool {
    let attrs: [FileAttributeKey: Any]
    do { attrs = try FileManager.default.attributesOfItem(atPath: url.path) } catch CocoaError
      .fileReadNoSuchFile
    { return false }
    guard attrs[.type] as? FileAttributeType == .typeRegular,
      attrs[.referenceCount] as? Int == 1, let size = attrs[.size] as? Int,
      (1...4096).contains(size)
    else { throw Issue.conflict }
    let file = try FileHandle(forReadingFrom: url)
    defer { try? file.close() }
    guard let bytes = try file.read(upToCount: size + 1), bytes.count == size,
      let prior = try? JSONDecoder().decode(Self.self, from: bytes),
      // Only an exact, canonical Castle write can replace a prior file. Re-encoding
      // through JSONSerialization changes the precision of values like 0.9.
      let expected = try? prior.encoded(), bytes == expected
    else { throw Issue.conflict }
    return true
  }

  /// This is a foreground Save operation. Only track a receipt after Files has
  /// confirmed the write. It does not claim the Mac has finished syncing.
  func write(to folder: PhoneFolder) async throws {
    guard folder.allowsStyle else { throw PhoneFolder.Issue.denied }
    let bytes = try encoded()
    try folder.withFolder { base in
      let file = base.appending(path: Self.filename, directoryHint: .notDirectory)
      guard (try? file.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) != true
      else { throw Issue.conflict }
      var error: NSError?
      var result: Result<Void, Error>?
      NSFileCoordinator(filePresenter: nil).coordinate(
        writingItemAt: file, options: .forReplacing, error: &error
      ) { output in
        result = Result {
          try Task.checkCancellation()
          let replace = try existingPreset(output)
          try bytes.write(to: output, options: replace ? .atomic : .withoutOverwriting)
        }
      }
      if let error { throw error }
      guard let result else { throw PhoneFolder.Issue.denied }
      try result.get()
    }
  }
}

#if os(iOS)
  import SwiftUI

  struct PhoneStyleControls: View {
    @EnvironmentObject private var library: Library
    @State private var connect = false
    @State private var saving = false
    @State private var error: String?
    @State private var reset = false

    private var chosen: PhoneStyle { PhoneStyle(library.options) }

    var body: some View {
      VStack(alignment: .leading, spacing: 10) {
        if let folder = library.dailyFolder, folder.allowsStyle {
          if let error {
            Text(error).font(.footnote).foregroundStyle(Color.loss)
          } else if let last = library.savedStyle, last == chosen || last.useMac == true {
            HStack(spacing: 8) {
              Label(
                last.useMac == true ? "Mac defaults saved" : "Style saved to folder",
                systemImage: "checkmark.circle.fill"
              )
              .font(.footnote).foregroundStyle(Color.mintGreen)
              Spacer()
              if last.useMac != true { resetButton }
            }
          } else {
            SmallNote(
              "Save the style, voice, music and length for scheduled personal reels. Clips and links stay on this phone."
            )
          }
          Button {
            save(chosen, in: folder)
          } label: {
            if saving {
              HStack {
                ProgressView()
                Text("Saving…")
              }
            } else {
              Label("Save for mornings", systemImage: "sunrise.fill")
            }
          }.buttonStyle(ActionStyle())
          if library.savedStyle != chosen && library.savedStyle?.useMac != true {
            resetButton.frame(maxWidth: .infinity)
          }
        } else {
          SmallNote(
            "Connect a synced daily folder to use this style for morning reels rendered on your Mac."
          )
          Button {
            connect = true
          } label: {
            Label("Daily folder", systemImage: "folder")
          }.buttonStyle(ActionStyle())
        }
      }
      .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 12)
      .disabled(saving || library.importingBrief)
      .sheet(isPresented: $connect) { DailyFolderSheet().castleSheet() }
      .confirmationDialog(
        "Use the settings on your Mac for future morning reels?",
        isPresented: $reset, titleVisibility: .visible
      ) {
        Button("Use Mac settings") {
          if let folder = library.dailyFolder { save(PhoneStyle(nil), in: folder) }
        }
        Button("Cancel", role: .cancel) {}
      }
    }
    private var resetButton: some View {
      Button("Use Mac settings") { reset = true }.font(.footnote.weight(.medium))
        .foregroundStyle(Color.labelSoft).frame(minHeight: 36)
    }
    private func save(_ preset: PhoneStyle, in folder: PhoneFolder) {
      error = nil
      saving = true
      Task {
        defer { saving = false }
        do {
          try await preset.write(to: folder)
          library.didSaveStyle(preset, in: folder)
        } catch {
          self.error =
            (error as? PhoneStyle.Issue)?.errorDescription
            ?? (error as? PhoneFolder.Issue)?.errorDescription
            ?? "Couldn’t save. Check that your daily folder is writable in Files."
        }
      }
    }
  }
#endif
