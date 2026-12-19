import AVFoundation
import SwiftUI
#if CASTLE_PHONE
  import UniformTypeIdentifiers
#endif

/// A first scroll is one linear viewing. The ordinary ReelPlayer keeps its
/// transcript jumps, scrubber, share menu, and infinite playlist.
struct MorningPlayback: View {
  @EnvironmentObject private var library: Library
  @Environment(\.scenePhase) private var phase
  @StateObject private var movie = Projection()
  @AppStorage("morningMuted") private var muted = false
  #if CASTLE_SCREEN
  // Only a failed delivery or decoder offers an emergency release in Focus.
  private let allowSkip = false
  #else
  @AppStorage(MorningVisit.allowSkipKey) private var allowSkip = false
  #endif
  @State private var leaving = false
  @State private var outcome: MorningOutcome?
  @State private var progressIssue = false
  @State private var resumeOnCancel = false
  let visit: MorningVisit

  private var film: Episode? { library.visit?.id == visit.id ? library.visitFilm : nil }

  var body: some View {
    Group {
      if let outcome {
        MorningFinish(visit: visit, outcome: outcome)
      } else if leaving {
        MorningLeave(
          allowSkip: allowSkip, remaining: film.map { max(0, $0.duration - movie.time) },
          keepWatching: dismissLeave, finishLater: finishLater, skip: skip)
      } else if let film {
        player(film)
      } else {
        waiting
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color.black.ignoresSafeArea())
    .statusBarHidden()
    .onChange(of: film?.id, initial: true) { _, _ in
      guard let film, outcome == nil else { return }
      let start = library.seekingChapter
      checkpoint(at: start)
      movie.muted = muted
      movie.load(film, at: start, autoplay: !leaving && phase == .active)
      if leaving { resumeOnCancel = true }
    }
    .onChange(of: Int(movie.time)) { _, _ in
      if movie.playing { checkpoint(at: movie.time) }
    }
    .onChange(of: movie.playing) { wasPlaying, isPlaying in
      if wasPlaying && !isPlaying { checkpoint(at: movie.time) }
    }
    .onChange(of: phase) { _, state in
      if state != .active {
        movie.pause()
        checkpoint(at: movie.time)
      } else if movie.done {
        finish()
      }
    }
    .onChange(of: movie.done) { _, done in if done && phase == .active { finish() } }
    .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime)) { event in
      if let target = event.object as? AVPlayerItem, target === movie.player.currentItem {
        movie.finish()
      }
    }
    .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemFailedToPlayToEndTime)) {
      event in
      if let target = event.object as? AVPlayerItem, target === movie.player.currentItem {
        movie.fail()
      }
    }
    .onDisappear {
      checkpoint(at: movie.time)
      movie.stop()
    }
  }

  private var exitButton: some View {
    RoundAction(
      visit.preview ? "Close preview" : "Leave early",
      visit.preview ? "xmark" : "ellipsis", size: 33
    ) {
      if visit.preview {
        library.endVisit(visit.id)
      } else {
        resumeOnCancel = movie.intended
        movie.pause()
        checkpoint(at: movie.time)
        leaving = true
      }
    }
  }

  private func label(for film: Episode) -> String {
    #if CASTLE_PHONE
      return film.replay ? film.label : "Saved close"
    #else
      return film.replay || !library.personalIsSaved ? film.label : "Saved close"
    #endif
  }

  private var playerHint: String {
    if visit.preview { return "No app switch" }
    if visit.inApp { return "Morning reel" }
    if visit.destination == .previous { return "Finish to return" }
    return "Then " + visit.destination.label
  }

  private func player(_ film: Episode) -> some View {
    VStack(spacing: 0) {
      HStack(spacing: 9) {
        exitButton
        VStack(alignment: .leading, spacing: 2) {
          Text(visit.preview ? "Preview" : "Morning brief").font(
            .system(size: 15, weight: .semibold))
          Text(label(for: film) + " · " + dateLabel(film.asOf)).font(.caption).foregroundStyle(
            Color.hint)
        }
        Spacer()
        RoundAction(
          movie.muted ? "Unmute" : "Mute",
          movie.muted ? "speaker.slash.fill" : "speaker.wave.2.fill", size: 33
        ) {
          movie.muted.toggle()
          muted = movie.muted
        }
      }.padding(.horizontal, 10).padding(.bottom, 5)
      ZStack {
        MovieSurface(player: movie.player)
        if movie.failed {
          VStack(spacing: 16) {
            Heading("Playback interrupted")
            Button("Retry playback") { toggle(film) }.buttonStyle(ActionStyle())
            Button(visit.preview ? "Close preview" : "Skip today") { skip() }.frame(minHeight: 44)
          }.padding(24).background(Color.black)
        } else if movie.preparing {
          ProgressView().tint(Color.mintGreen)
        } else if !movie.playing {
          Image(systemName: "play.fill").font(.system(size: 28, weight: .semibold))
            .padding(22).background(.black.opacity(0.72), in: Circle())
        }
      }
      .contentShape(Rectangle())
      .onTapGesture { if !movie.failed { toggle(film) } }
      .accessibilityElement(children: movie.failed ? .contain : .ignore)
      .accessibilityLabel(movie.failed ? "Playback interrupted" : movie.playing ? "Pause" : "Play")
      .accessibilityAddTraits(.isButton)
      .accessibilityAction { toggle(film) }
      VStack(spacing: 5) {
        // A ProgressView is non-interactive, including for VoiceOver.
        ProgressView(value: movie.progress)
          .tint(.mintGreen).accessibilityLabel("Morning reel progress")
          .accessibilityValue(timeText(movie.time) + " of " + film.watchTime)
        HStack(spacing: 6) {
          Button {
            toggle(film)
          } label: {
            Image(
              systemName: movie.failed
                ? "arrow.clockwise" : movie.playing ? "pause.fill" : "play.fill"
            )
            .frame(width: 44, height: 44).contentShape(Rectangle())
          }.accessibilityLabel(
            movie.failed ? "Retry reel" : movie.playing ? "Pause reel" : "Play reel"
          )
          .disabled(movie.preparing)
          Text(timeText(ceil(max(0, film.duration - movie.time))) + " left")
            .monospacedDigit().foregroundStyle(Color.labelSoft)
          Spacer()
          Label(playerHint, systemImage: visit.preview ? "eye" : "lock")
            .foregroundStyle(Color.mintGreen)
        }.font(.system(size: 14, weight: .medium))
        #if CASTLE_PHONE
          if !film.replay, library.folderIssue != nil, library.dailyFolder != nil {
            SmallNote("Playing your saved brief. The daily folder hasn’t updated.")
          }
        #endif
        if progressIssue {
          SmallNote("Progress couldn’t be saved. If interrupted, the reel may restart.")
        }
      }.padding(.top, 15).padding(.horizontal, 19)
    }
  }

  private var waiting: some View {
    VStack(spacing: 0) {
      HStack {
        exitButton
        Spacer()
        Wordmark()
      }
      Spacer()
      VStack(spacing: 16) {
        if let error = library.visitError {
          Image(systemName: "film").font(.title).foregroundStyle(Color.hint)
          Heading("Reel unavailable")
          Text(error).font(.subheadline).foregroundStyle(Color.labelSoft)
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
          if library.visitNeedsNewReel {
            Button(library.connected ? "Create new reel" : "Open Reels") {
              if !library.replaceVisitFilm(visit.id) { outcome = .unsaved }
            }.buttonStyle(ActionStyle())
          } else {
            Button("Retry") { Task { await library.retryVisit(visit.id) } }.buttonStyle(
              ActionStyle())
            #if CASTLE_PHONE
              if library.canRepairVisitFolder { MorningFolderRepair(visitID: visit.id) }
            #endif
          }
          Button(visit.preview ? "Close preview" : "Skip today") { skip() }.frame(minHeight: 44)
        } else if let job = library.working, job.running {
          Heading(job.phase)
          ProgressView(value: min(1, max(0, job.progress))).tint(Color.mintGreen)
          Text("Making your reel on Mac · \(Int(job.progress * 100))%")
            .font(.footnote).foregroundStyle(Color.hint).monospacedDigit()
        } else {
          ProgressView().tint(Color.mintGreen)
          #if CASTLE_PHONE
            Heading(
              library.importingBrief
                ? "Checking your daily folder"
                : visit.preview ? "Opening preview" : "Finding your morning reel")
          #else
            Heading(visit.preview ? "Opening preview" : "Finding your morning reel")
          #endif
        }
      }.padding(.horizontal, 12)
      Spacer()
    }.padding(.horizontal, 20).padding(.vertical, 12)
  }

  private func toggle(_ film: Episode) {
    guard phase == .active, outcome == nil, !movie.done, !leaving else { return }
    if movie.failed {
      movie.load(film, at: movie.time)
    } else {
      movie.toggle()
      if !movie.playing { checkpoint(at: movie.time) }
    }
  }

  private func dismissLeave() {
    leaving = false
    if resumeOnCancel, let film, phase == .active, !movie.playing {
      if movie.preparing { movie.load(film, at: movie.time) } else { movie.toggle() }
    }
  }

  private func checkpoint(at seconds: Double) {
    guard let pass = visit.pass, let film, outcome == nil, !movie.done,
      seconds.isFinite, seconds >= 0, visit.day == DeliveryRequest.localDay()
    else { return }
    do {
      try MorningGate.device.checkpoint(pass, filmID: film.id, seconds: seconds)
      if progressIssue { progressIssue = false }
    } catch { progressIssue = true }
  }

  private func finish() {
    guard outcome == nil, let film, library.visit?.id == visit.id else { return }
    if visit.preview {
      outcome = .preview
    } else if let pass = visit.pass, visit.day == DeliveryRequest.localDay(),
      (try? MorningGate.device.finish(pass)) == true
    {
      #if CASTLE_SCREEN
      try? ScreenRules.sync()
      #endif
      library.clearInterruptedFilm()
      library.watched(film, 0)
      outcome = .watched
    } else {
      outcome = .unsaved
    }
    movie.stop()
  }

  /// Do not switch to another app until a terminal decision is durable.
  private func retire() -> Bool {
    guard !visit.preview else { return true }
    guard let pass = visit.pass, visit.day == DeliveryRequest.localDay(),
      (try? MorningGate.device.skip(pass)) == true
    else {
      outcome = .unsaved
      return false
    }
    #if CASTLE_SCREEN
    try? ScreenRules.sync()
    #endif
    return true
  }

  private func finishLater() {
    guard phase == .active, library.visit?.id == visit.id else { return }
    movie.pause()
    checkpoint(at: movie.time)
    movie.stop()
    library.pauseVisit(visit.id)
  }

  private func skip() {
    // Always provide a way out of a genuinely failed delivery or decoder.
    guard visit.preview || allowSkip || movie.failed || library.visitError != nil else { return }
    if visit.preview {
      library.endVisit(visit.id)
      return
    }
    if retire() {
      library.clearInterruptedFilm()
      library.stopVisitDelivery(visit.id)
      movie.stop()
      outcome = .skipped
    }
  }
}

private struct MorningLeave: View {
  @Environment(\.scenePhase) private var phase
  @State private var seconds = 5
  let allowSkip: Bool
  let remaining: Double?
  let keepWatching: () -> Void
  let finishLater: () -> Void
  let skip: () -> Void
  #if CASTLE_SCREEN
  private let pauseNote = "Your selected apps and sites stay paused until you finish the reel or your focus window ends."
  #else
  private let pauseNote = "Opening any app on your list during your morning window will bring you back to this reel."
  #endif

  var body: some View {
    VStack(alignment: .leading, spacing: 20) {
      Wordmark()
      Spacer()
      Image(systemName: "pause.circle").font(.system(size: 38, weight: .medium))
        .foregroundStyle(Color.mintGreen).accessibilityHidden(true)
      Text(allowSkip ? "Pause for today?" : "Finish later?")
        .font(.largeTitle.weight(.semibold)).tracking(-1)
      Text(pauseNote)
        .foregroundStyle(Color.labelSoft).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
      if allowSkip {
        Text("Skip today to turn off the redirect until tomorrow.")
          .font(.subheadline).foregroundStyle(Color.hint).lineSpacing(3)
      } else if let remaining {
        Label(timeText(ceil(remaining)) + " left", systemImage: "clock")
          .font(.subheadline.monospacedDigit()).foregroundStyle(Color.mintGreen)
      }
      Spacer()
      Button("Keep watching", action: keepWatching).buttonStyle(ActionStyle())
      if allowSkip {
        Button(action: { if seconds == 0 && phase == .active { skip() } }) {
          Text(seconds == 0 ? "Skip today" : "Skip today in \(seconds)s")
            .monospacedDigit().font(.subheadline.weight(.medium))
            .foregroundStyle(seconds == 0 ? Color.white : Color.hint)
            .frame(maxWidth: .infinity, minHeight: 48)
        }.disabled(seconds > 0)
      } else {
        Button("Finish later", action: finishLater)
          .buttonStyle(ActionStyle(filled: false))
      }
    }.padding(24).background(Color.base.ignoresSafeArea())
      .task(id: phase) {
        seconds = 5
        guard allowSkip, phase == .active else { return }
        for value in (0..<5).reversed() {
          do { try await Task.sleep(for: .seconds(1)) } catch { return }
          guard !Task.isCancelled, phase == .active else { return }
          seconds = value
        }
      }
  }
}

#if CASTLE_PHONE
  /// Keep the original visit and its return app while the user reauthorizes Files.
  private struct MorningFolderRepair: View {
    @EnvironmentObject private var library: Library
    @State private var picking = false
    @State private var issue = false
    let visitID: UUID

    var body: some View {
      Button {
        issue = false
        picking = true
      } label: {
        Label("Choose daily folder", systemImage: "folder")
      }
      .buttonStyle(ActionStyle(filled: false))
      .fileImporter(isPresented: $picking, allowedContentTypes: [.folder]) { result in
        do {
          let folder = try PhoneFolder.choose(result.get())
          Task { await library.repairVisitFolder(visitID, with: folder) }
        } catch CocoaError.userCancelled {} catch {
          issue = true
        }
      }
      .alert("Couldn’t open that folder", isPresented: $issue) {
        Button("OK", role: .cancel) {}
      } message: {
        Text("Choose the private folder containing Latest.castlebrief in Files.")
      }
    }
  }
#endif

private enum MorningOutcome {
  case preview, watched, skipped, unsaved

  var title: String {
    switch self {
    case .preview: "Preview complete"
    case .watched: "You’re caught up"
    case .skipped: "Skipped for today"
    case .unsaved: "Couldn’t save progress"
    }
  }
  var detail: String {
    switch self {
    #if CASTLE_SCREEN
    case .preview: "Your focus settings and watch progress are unchanged."
    case .watched, .skipped: "Your selected apps and sites are open for the rest of today."
    #else
    case .preview: "Your daily redirect is unchanged."
    case .watched, .skipped: "Your apps will open as usual for the rest of today."
    #endif
    case .unsaved:
      "Castle couldn’t confirm today’s status. Check " + MorningVisit.preferenceTitle + " in Settings before switching apps."
    }
  }
}

private struct MorningFinish: View {
  @EnvironmentObject private var library: Library
  @Environment(\.scenePhase) private var phase
  @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
  @State private var remaining: Int?
  @State private var trying = false
  @State private var missing = false
  @State private var interrupted = false
  let visit: MorningVisit
  let outcome: MorningOutcome

  private var canReturn: Bool { outcome == .watched || outcome == .skipped }

  var body: some View {
    VStack(spacing: 18) {
      Wordmark().frame(maxWidth: .infinity, alignment: .leading)
      Spacer()
      Image(
        systemName: outcome == .unsaved
          ? "exclamationmark.circle"
          : outcome == .skipped ? "pause.circle" : "checkmark.circle"
      )
      .font(.system(size: 42, weight: .medium)).foregroundStyle(Color.mintGreen)
      .accessibilityHidden(true)
      Text(outcome.title).font(.title.weight(.semibold)).tracking(-0.7)
      Text(outcome.detail).font(.body).foregroundStyle(Color.labelSoft)
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
      Spacer()
      if canReturn && !visit.inApp {
        if visit.destination == .previous {
          Label("Swipe right along the bottom edge to switch back.", systemImage: "arrow.right")
            .font(.subheadline).foregroundStyle(Color.labelSoft)
            .fixedSize(horizontal: false, vertical: true).frame(minHeight: 44)
        } else {
          Button(action: open) {
            Label(
              "Back to " + visit.destination.label + (remaining.map { " · \($0)" } ?? ""),
              systemImage: "arrow.up.right"
            ).monospacedDigit()
          }.buttonStyle(ActionStyle()).disabled(trying)
        }
      }
      Button(canReturn && !visit.inApp ? "Stay in Castle" : "Close") {
        interrupted = true
        library.endVisit(visit.id)
      }.buttonStyle(ActionStyle(filled: !canReturn || visit.destination == .previous))
        .disabled(trying)
    }
    .padding(24).background(Color.base.ignoresSafeArea())
    .alert("Couldn’t open \(visit.destination.label)", isPresented: $missing) {
      Button("Stay in Castle") { library.endVisit(visit.id) }
      Button("Close", role: .cancel) {}
    } message: {
      if visit.destination.isSite {
        Text("You’re done for today. Reopen the site in Safari or swipe right along the bottom edge to switch back.")
      } else {
        Text("Check that \(visit.destination.label) is installed. You can also swipe right along the bottom edge to switch back.")
      }
    }
    .onChange(of: phase) { _, state in
      if state != .active {
        interrupted = true
        remaining = nil
      }
    }
    .task(id: voiceOver) {
      guard canReturn, visit.autoReturn, !voiceOver, !interrupted, phase == .active
      else {
        remaining = nil
        return
      }
      defer { remaining = nil }
      for second in (1...3).reversed() {
        remaining = second
        do { try await Task.sleep(for: .seconds(1)) } catch { return }
        guard !Task.isCancelled, !interrupted, !trying, phase == .active,
          visit.day == DeliveryRequest.localDay()
        else { return }
      }
      open()
    }
  }

  /// Only a site handoff can return to a fixed web origin. Installed app
  /// choices use universal links or schemes and never fall back to a web feed.
  private func open() {
    guard canReturn, !trying, phase == .active, library.visit?.id == visit.id else { return }
    interrupted = true
    remaining = nil
    trying = true
    Task { @MainActor in
      defer { trying = false }
      for url in visit.destination.routes {
        guard phase == .active, library.visit?.id == visit.id else { return }
        let options: [UIApplication.OpenExternalURLOptionsKey: Any] =
          url.scheme == "https" && !visit.destination.isSite ? [.universalLinksOnly: true] : [:]
        if await UIApplication.shared.open(url, options: options) {
          library.endVisit(visit.id)
          return
        }
      }
      missing = true
    }
  }
}
