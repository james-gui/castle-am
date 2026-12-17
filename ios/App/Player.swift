import AVFoundation
import Combine
import SwiftUI

final class Surface: UIView {
  override class var layerClass: AnyClass { AVPlayerLayer.self }
  var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

struct MovieSurface: UIViewRepresentable {
  let player: AVPlayer
  func makeUIView(context: Context) -> Surface {
    let result = Surface()
    result.playerLayer.videoGravity = .resizeAspect
    result.playerLayer.player = player
    result.backgroundColor = .black
    return result
  }
  func updateUIView(_ uiView: Surface, context: Context) {
    if uiView.playerLayer.player !== player { uiView.playerLayer.player = player }
  }
  static func dismantleUIView(_ view: Surface, coordinator: ()) { view.playerLayer.player = nil }
}

struct ExportSheet: View {
  @Environment(\.dismiss) private var dismiss
  @State private var continueToExport = false
  let item: Episode
  var body: some View {
    if item.replay || continueToExport {
      VideoActivity(item: item)
    } else {
      ScrollView {
        VStack(alignment: .leading, spacing: 20) {
          Image(systemName: "lock.shield").font(.system(size: 30)).foregroundStyle(Color.mintGreen)
          Text("Keep this reel private").font(.title2.weight(.semibold))
          Text(
            "This video includes portfolio amounts and data from Massive. Save a copy for yourself. For a video you can share with others, use Reels → Replays."
          )
          .font(.body).foregroundStyle(Color.labelSoft).fixedSize(horizontal: false, vertical: true)
          Button("Continue to export") {
            continueToExport = true
          }.buttonStyle(ActionStyle())
          Button("Cancel") { dismiss() }.frame(maxWidth: .infinity, minHeight: 44)
        }.padding(24)
      }.presentationBackground(Color.base).presentationDragIndicator(.visible)
        .foregroundStyle(.white).preferredColorScheme(.dark)
        .presentationDetents([.medium, .large])
    }
  }
}

private struct VideoActivity: UIViewControllerRepresentable {
  let item: Episode
  func makeUIViewController(context: Context) -> UIActivityViewController {
    // Give Messages and Files a useful name while keeping the render cache immutable.
    let fm = FileManager.default
    let folder = URL.temporaryDirectory.appending(
      path: "Castle-export-" + UUID().uuidString, directoryHint: .isDirectory)
    let date = String(item.asOf.filter { $0.isNumber || $0 == "-" }.prefix(10))
    let file = folder.appending(path: "Castle AM - " + date + " - " + item.style.name + ".mp4")
    do {
      try fm.createDirectory(at: folder, withIntermediateDirectories: true)
      try fm.copyItem(at: item.video, to: file)
      let controller = UIActivityViewController(activityItems: [file], applicationActivities: nil)
      controller.completionWithItemsHandler = { _, _, _, _ in
        try? FileManager.default.removeItem(at: folder)
      }
      return controller
    } catch {
      try? fm.removeItem(at: folder)
      return UIActivityViewController(activityItems: [item.video], applicationActivities: nil)
    }
  }
  func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

@MainActor final class Projection: ObservableObject {
  let player = AVPlayer()
  @Published var time = 0.0
  @Published var duration = 0.0
  @Published var playing = false
  @Published var preparing = true
  @Published var done = false
  @Published var muted = false { didSet { player.isMuted = muted } }
  @Published var failed = false
  @Published var scrub: Double?
  private var observer: Any?
  private var state: NSKeyValueObservation?
  private var playbackState: NSKeyValueObservation?
  private var interruptions: AnyCancellable?
  private var timeout: Task<Void, Never>?
  private var resumed = false
  private var generation = UUID()
  private var operation = UUID()
  private(set) var intended = false
  private var requested = 0.0
  var current: Double { scrub ?? time }
  var progress: Double { min(1, max(0, current / max(0.01, duration))) }
  func load(_ item: Episode, at start: Double = 0, autoplay: Bool = true) {
    stop()
    let session = AVAudioSession.sharedInstance()
    try? session.setCategory(.playback, mode: .moviePlayback)
    try? session.setActive(true)
    let key = UUID()
    generation = key
    duration = item.duration
    requested = max(0, min(start, duration))
    time = requested
    intended = autoplay
    failed = false
    done = false
    playing = false
    preparing = true
    scrub = nil
    let next = AVPlayerItem(url: item.video)
    // A seek before the decoder is ready can leave the first frame black,
    // especially when starting from a chapter after dismissing a sheet.
    state = next.observe(\.status, options: [.initial, .new]) { [weak self, weak next] _, _ in
      Task { @MainActor in
        guard let self, let next, self.generation == key, self.player.currentItem === next else {
          return
        }
        switch next.status {
        case .readyToPlay:
          if self.preparing { self.seek(self.requested, resume: self.intended) }
        case .failed: self.fail()
        default: break
        }
      }
    }
    player.replaceCurrentItem(with: next)
    // Calls and route changes may pause AVPlayer independently of these controls.
    // Do not automatically resume a spoken portfolio update on the phone speaker.
    playbackState = player.observe(\.timeControlStatus, options: [.new]) { [weak self] _, _ in
      Task { @MainActor in
        guard let self, self.generation == key, self.playing, !self.preparing,
          self.player.timeControlStatus == .paused
        else { return }
        self.pause()
      }
    }
    let center = NotificationCenter.default
    let disconnected = center.publisher(for: AVAudioSession.routeChangeNotification)
      .filter {
        ($0.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt)
          == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue
      }
    let interrupted = center.publisher(for: AVAudioSession.interruptionNotification)
      .filter {
        ($0.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt)
          == AVAudioSession.InterruptionType.began.rawValue
      }
    interruptions = disconnected.merge(with: interrupted)
      .receive(on: DispatchQueue.main)
      .sink { [weak self] _ in
        guard let self, self.generation == key else { return }
        self.resumed = false
        self.pause()
      }
    observer = player.addPeriodicTimeObserver(
      forInterval: CMTime(seconds: 0.08, preferredTimescale: 600), queue: .main
    ) { [weak self] at in
      Task { @MainActor in
        guard let self, self.generation == key, at.seconds.isFinite, !self.preparing, !self.failed,
          !self.done
        else { return }
        self.time = at.seconds
        if self.time >= self.duration - 0.025 && self.scrub == nil { self.finish() }
      }
    }
    deadline()
  }
  private func deadline() {
    timeout?.cancel()
    let key = generation
    timeout = Task { [weak self] in
      do { try await Task.sleep(for: .seconds(9)) } catch { return }
      guard let self, self.generation == key, self.preparing else { return }
      self.fail()
    }
  }
  func fail() {
    operation = UUID()
    failed = true
    preparing = false
    pause()
  }
  func finish() {
    pause()
    done = true
    time = duration
  }
  func stop() {
    generation = UUID()
    operation = UUID()
    state?.invalidate()
    state = nil
    playbackState?.invalidate()
    playbackState = nil
    interruptions?.cancel()
    interruptions = nil
    timeout?.cancel()
    if let observer { player.removeTimeObserver(observer) }
    observer = nil
    guard player.currentItem != nil else { return }
    pause()
    player.replaceCurrentItem(with: nil)
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
  }
  func seek(_ seconds: Double, resume: Bool) {
    guard !failed, seconds.isFinite else { return }
    let pos = max(0, min(duration, seconds))
    done = false
    time = pos
    requested = pos
    intended = resume
    guard let active = player.currentItem, active.status == .readyToPlay else { return }
    let id = UUID()
    operation = id
    preparing = true
    playing = false
    player.pause()
    deadline()
    let target = CMTime(seconds: pos, preferredTimescale: 600)
    let margin = CMTime(seconds: 1.0 / 30, preferredTimescale: 600)
    player.seek(to: target, toleranceBefore: .zero, toleranceAfter: margin) { [weak self] reached in
      Task { @MainActor in
        guard let self, self.operation == id else { return }
        self.timeout?.cancel()
        self.preparing = false
        guard reached else {
          self.fail()
          return
        }
        if pos >= self.duration - 0.025 {
          self.finish()
        } else if self.intended {
          self.player.play()
          self.playing = true
        }
      }
    }
  }
  func pause() {
    intended = false
    playing = false
    player.pause()
  }
  func toggle() {
    if preparing || failed { return }
    if done {
      seek(0, resume: true)
    } else if playing {
      pause()
    } else {
      intended = true
      try? AVAudioSession.sharedInstance().setActive(true)
      player.play()
      playing = true
    }
  }
  func drag(_ f: Double) {
    if scrub == nil {
      resumed = intended
      pause()
    }
    scrub = duration * min(max(0, f), 1)
  }
  func release() {
    if let scrub {
      self.scrub = nil
      seek(scrub, resume: resumed)
    }
  }
}

struct ReelPlayer: View {
  @EnvironmentObject private var library: Library
  @Environment(\.dismiss) private var dismiss
  @Environment(\.scenePhase) private var phase
  @StateObject private var movie = Projection()
  @State private var item: Episode
  @State private var notes = false
  @State private var export = false
  @State private var switching = false
  @State private var notice = ""
  @State private var started = false
  @State private var resumeWhenVisible = true
  @State private var first: Double
  let preview: Bool
  init(item: Episode, start: Double, preview: Bool = false) {
    self.preview = preview
    _item = State(initialValue: item)
    _first = State(initialValue: start)
  }
  var playlist: [Episode] {
    preview ? Episode.included : library.all.filter { $0.replay == item.replay }
  }
  var index: Int { playlist.firstIndex(where: { $0.id == item.id }) ?? 0 }
  private var elapsed: String {
    movie.done && movie.scrub == nil ? item.watchTime : timeText(movie.current)
  }
  private var playbackAction: String {
    if movie.failed { return "Retry" }
    return movie.done ? "Replay" : movie.playing ? "Pause" : "Play"
  }
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 6) {
        RoundAction("Close reel", "chevron.down", size: 33) { dismiss() }
        VStack(alignment: .leading, spacing: 1) {
          Text(item.style.name).font(.system(size: 15, weight: .semibold))
          Text(item.label + " · " + dateLabel(item.asOf)).font(.caption).foregroundStyle(Color.hint)
        }
        Spacer()
        RoundAction(
          movie.muted ? "Unmute" : "Mute",
          movie.muted ? "speaker.slash.fill" : "speaker.wave.2.fill", size: 33
        ) { movie.muted.toggle() }
        RoundAction("Share video", "square.and.arrow.up", size: 33) {
          movie.pause()
          export = true
        }.disabled(switching || movie.failed)
      }.padding(.horizontal, 9)
      ZStack {
        MovieSurface(player: movie.player)
        if switching || movie.preparing {
          ProgressView().controlSize(.large)
        } else if !movie.playing && movie.scrub == nil && !movie.failed {
          Image(systemName: movie.done ? "arrow.counterclockwise" : "play.fill")
            .font(.system(size: 29, weight: .semibold)).padding(21).background(
              .black.opacity(0.65), in: Circle())
        }
        if !notice.isEmpty || movie.failed {
          Text(movie.failed ? "This reel could not load. Tap to retry." : notice)
            .multilineTextAlignment(.center).font(.subheadline).padding().background(
              .black, in: RoundedRectangle(cornerRadius: 16)
            ).padding()
        }
      }.contentShape(Rectangle())
        .onTapGesture { togglePlayback() }
        .gesture(
          DragGesture(minimumDistance: 32).onEnded { gesture in
            guard abs(gesture.translation.height) > max(55, abs(gesture.translation.width)) else {
              return
            }
            step(gesture.translation.height < 0 ? 1 : -1)
          }
        )
        .accessibilityElement().accessibilityLabel(playbackAction)
        .accessibilityValue(movie.failed ? "This reel could not load." : notice)
        .accessibilityAddTraits(.isButton).accessibilityAction { togglePlayback() }
        .accessibilityActions {
          if playlist.count > 1 {
            Button("Previous reel") { step(-1) }
            Button("Next reel") { step(1) }
          }
        }
      VStack(spacing: 1) {
        GeometryReader { proxy in
          ZStack(alignment: .leading) {
            Capsule().fill(Color.raised).frame(height: 4)
            Capsule().fill(Color.mintGreen).frame(
              width: max(0, proxy.size.width * movie.progress), height: 4)
            Circle().fill(Color.mintGreen).frame(width: 12, height: 12)
              .offset(x: max(0, proxy.size.width - 12) * movie.progress)
          }.frame(maxHeight: .infinity).contentShape(Rectangle())
            .gesture(
              DragGesture(minimumDistance: 0).onChanged {
                movie.drag($0.location.x / max(1, proxy.size.width))
              }.onEnded { _ in movie.release() })
        }.frame(height: 44)
          .accessibilityRepresentation {
            // Expose a numeric range even before the movie has a duration.
            Slider(
              value: Binding(
                get: { movie.progress },
                set: { movie.seek($0 * movie.duration, resume: movie.intended) })
            ) { Text("Seek in reel") }
            .accessibilityHint("\(elapsed) of \(item.watchTime). Adjust by five seconds.")
            .accessibilityAdjustableAction {
              movie.seek(movie.current + ($0 == .increment ? 5 : -5), resume: movie.intended)
            }
          }
          .disabled(switching || movie.failed)
        HStack(spacing: 7) {
          Button {
            togglePlayback()
          } label: {
            Image(
              systemName: movie.failed || movie.done
                ? "arrow.counterclockwise" : movie.playing ? "pause.fill" : "play.fill"
            ).frame(width: 44, height: 44).contentShape(Rectangle())
          }.accessibilityLabel(playbackAction + " reel").disabled(switching)
          Text(elapsed + " / " + item.watchTime)
            .font(
              .system(size: 13, weight: .medium)
            ).monospacedDigit().foregroundStyle(Color.labelSoft)
          Spacer()
          Button {
            movie.pause()
            notes = true
          } label: {
            Label("Details", systemImage: "text.alignleft").font(.system(size: 14, weight: .medium))
              .frame(height: 44)
          }.disabled(switching)
          if playlist.count > 1 {
            Button {
              step(1)
            } label: {
              Image(systemName: "forward.end.fill").frame(width: 44, height: 44)
                .contentShape(Rectangle())
            }.accessibilityLabel("Next reel").disabled(switching)
          }
        }
      }.padding(.horizontal, 19)
    }.frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(Color.black.ignoresSafeArea())
      .statusBarHidden()
      .onAppear {
        if !started || movie.player.currentItem == nil {
          movie.load(item, at: started ? movie.time : first, autoplay: resumeWhenVisible)
          started = true
        }
      }
      .onChange(of: phase) { _, value in if value != .active { movie.pause() } }
      .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemFailedToPlayToEndTime)) {
        notification in
        if let target = notification.object as? AVPlayerItem, target === movie.player.currentItem {
          movie.fail()
        }
      }
      .onDisappear {
        resumeWhenVisible = movie.intended
        remember()
        movie.stop()
      }
      .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime)) { evt in
        if let target = evt.object as? AVPlayerItem, target === movie.player.currentItem {
          movie.finish()
        }
      }
      .sheet(isPresented: $notes) {
        Transcript(item: item, current: movie.time) { t in
          notes = false
          movie.seek(t, resume: true)
        }.castleSheet()
      }
      .sheet(
        isPresented: $export,
        onDismiss: {
          Task {
            // Sharing a film back to Castle does not background the host application.
            if let dir = try? Inbox.folder(), let records = try? Inbox.pending(in: dir),
              !records.isEmpty
            {
              dismiss()
            }
          }
        }
      ) {
        ExportSheet(item: item).presentationDetents([.medium, .large])
      }
  }
  func togglePlayback() {
    guard !switching else { return }
    notice = ""
    if movie.failed || movie.player.currentItem == nil {
      movie.load(item, at: movie.time)
    } else {
      movie.toggle()
    }
  }
  func remember() {
    if preview { return }
    library.watched(item, movie.done || movie.time < 1 ? 0 : movie.time)
  }
  func step(_ amount: Int) {
    guard !switching, playlist.count > 1 else { return }
    let next = playlist[(index + amount + playlist.count) % playlist.count]
    remember()
    notice = ""
    switching = true
    movie.pause()
    Task {
      defer { switching = false }
      do {
        _ = try await Companion.download(next, video: true)
        guard movie.player.currentItem != nil, preview || library.playback != nil else { return }
        item = next
        movie.load(next, autoplay: phase == .active)
      } catch { notice = Companion.message(error) }
    }
  }
}

struct Transcript: View {
  let item: Episode
  let current: Double
  var choose: (Double) -> Void
  var body: some View {
    VStack(spacing: 0) {
      SheetTop("Inside the reel")
      ScrollView {
        VStack(alignment: .leading, spacing: 18) {
          Text(item.displayTitle).font(.title2.weight(.semibold))
          SmallNote(
            item.label + " · " + dateLabel(item.asOf) + "\n" + item.style.name + " · "
              + item.voice.capitalized + " voice · " + item.directionLabel)
          Heading("Transcript")
          ForEach(Array(item.chapters.enumerated()), id: \.offset) { _, chapter in
            Button {
              choose(chapter.at)
            } label: {
              HStack(alignment: .top, spacing: 13) {
                Text(timeText(chapter.at)).font(.system(size: 13, weight: .medium))
                  .monospacedDigit()
                  .foregroundStyle(Color.mintGreen).padding(.vertical, 6).frame(width: 48)
                  .background(Color.mintGreen.opacity(0.09), in: Capsule())
                VStack(alignment: .leading, spacing: 5) {
                  Text(chapter.title).font(.subheadline.weight(.semibold)).foregroundStyle(
                    current >= chapter.at && current < chapter.at + chapter.duration
                      ? Color.mintGreen : Color.white)
                  Text(chapter.text).font(.system(size: 16)).lineSpacing(3).foregroundStyle(
                    Color.labelSoft
                  ).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 1)
              }.contentShape(Rectangle())
            }.buttonStyle(SoftPress()).multilineTextAlignment(.leading)
          }
          Heading("Sources")
          SmallNote(
            item.provider + " · " + dateLabel(item.asOf)
              + ". Daily changes use closing prices and simulated share counts.")
          ForEach(item.sources) { SourceRow(item: $0) }
        }.padding(20).padding(.bottom, 20)
      }
    }
  }
}
