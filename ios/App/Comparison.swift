import Foundation
import Observation

enum BriefFormat: String {
  case video = "Video"
  case headlines = "Headlines"
}

enum OctoberComparison {
  static let stats = ["+$440.89", "+$512.64", "18%", "66%", "+$197.52", "−$269.27", "$44,278.65"]
  static let headlines = [
    ("Portfolio gains $441 on Friday", "One stock gained more than all eight holdings combined."),
    ("Amazon climbs 9.6%", "The portfolio’s 24 shares add $513."),
    ("Amazon reports cloud earnings", "Cloud services account for 18% of sales and 66% of operating profit."),
    ("Tesla adds $198", "The other six holdings lose $269 in total, including a $145 loss on Meta."),
    ("Portfolio closes at $44,279", "Figures reflect simulated holdings and historical prices."),
  ]
}

struct RecallQuestion {
  let prompt, answer, explanation: String
  let choices: [String]

  init(_ prompt: String, _ answer: String, _ others: [String], _ explanation: String) {
    self.prompt = prompt
    self.answer = answer
    self.explanation = explanation
    choices = (others + [answer]).shuffled()
  }

  static func draw() -> [Self] {
    [
      Self(
        "About how much did Amazon add to the portfolio?", "$513", ["$198", "$269", "$145"],
        "Amazon rose 9.6%. The 24 shares gained $512.64."),
      Self(
        "About what share of Amazon’s operating profit came from its cloud business?",
        "66%", ["10%", "18%", "50%"], "Cloud services earned 66% of operating profit on 18% of sales."),
      Self(
        "How did the eight holdings finish Friday?", "Up $441",
        ["Down $441", "Up $710", "Down $710"],
        "Amazon and Tesla added $710 together. The other six lost $269, leaving a $441 gain."),
    ].shuffled()
  }
}

@Observable final class ComparisonGroup {
  struct Totals {
    var starts = 0, finishes = 0, perfect = 0, correct = 0
    var briefSeconds = 0.0, totalSeconds = 0.0

    func perStart(_ count: Int) -> String { starts == 0 ? "—" : "\(count)/\(starts)" }
    var accuracy: String {
      finishes == 0 ? "—" : String(format: "%.0f%%", Double(correct) * 100 / Double(3 * finishes))
    }
    func mean(_ seconds: Double) -> String {
      finishes == 0 ? "—" : String(format: "%.1fs", seconds / Double(finishes))
    }
  }

  // One device, one app session. No event log or individual records.
  static let shared = ComparisonGroup()
  var totals = [BriefFormat: Totals]()

  var recallGap: String? {
    guard let video = totals[.video], let text = totals[.headlines],
      video.starts > 0, text.starts > 0
    else { return nil }
    let gap = Double(video.perfect) / Double(video.starts) - Double(text.perfect) / Double(text.starts)
    return String(format: "%+.1f percentage points", gap * 100)
  }
}

struct ComparisonTrial {
  enum Stage { case welcome, brief, questions, result }
  private(set) var stage = Stage.welcome
  private(set) var format = BriefFormat.headlines
  private(set) var counted = false
  private(set) var questions = [RecallQuestion]()
  private(set) var answers = [String]()
  private(set) var briefSeconds = 0.0, seconds = 0.0
  private var since: Double?
  var paused: Bool { since == nil && (stage == .brief || stage == .questions) }
  var score: Int { zip(questions, answers).filter { $0.answer == $1 }.count }

  mutating func begin(
    in group: ComparisonGroup, count: Bool, now: Double,
    format: BriefFormat = Bool.random() ? .video : .headlines
  ) {
    guard stage == .welcome else { return }
    self.format = format
    counted = count
    questions = RecallQuestion.draw()
    stage = .brief
    since = now
    if counted { group.totals[format, default: .init()].starts += 1 }
  }

  mutating func pause(_ now: Double) {
    guard let since else { return }
    seconds += max(0, now - since)
    self.since = nil
  }

  mutating func resume(_ now: Double) {
    if paused { since = now }
  }

  mutating func openQuestions(_ now: Double) {
    guard stage == .brief, !paused else { return }
    pause(now)
    briefSeconds = seconds
    stage = .questions
    resume(now)
  }

  mutating func submit(_ choice: String, in group: ComparisonGroup, now: Double) {
    guard stage == .questions, !paused, questions[answers.count].choices.contains(choice) else { return }
    answers.append(choice)
    guard answers.count == questions.count else { return }
    pause(now)
    stage = .result
    guard counted, var sum = group.totals[format] else { return }
    sum.finishes += 1
    sum.correct += score
    if score == questions.count { sum.perfect += 1 }
    sum.briefSeconds += briefSeconds
    sum.totalSeconds += seconds
    group.totals[format] = sum
  }
}

#if os(iOS)
import AVFoundation
import SwiftUI

struct ComparisonSheet: View {
  @Environment(\.scenePhase) private var phase
  @State private var trial = ComparisonTrial()
  @State private var include = false
  @State private var choice = ""
  @State private var showTotals = false
  @State private var player: AVPlayer?
  @State private var elapsed = 0.0
  @State private var endedWhilePaused = false
  @State private var issue = ""
  private let group = ComparisonGroup.shared
  private static let origin = ContinuousClock.now
  private var now: Double {
    let elapsed = Self.origin.duration(to: .now).components
    return Double(elapsed.seconds) + Double(elapsed.attoseconds) / 1e18
  }
  private static let film = Episode.included.first {
    $0.id == "morning" && $0.replay && $0.asOf == "2025-10-31"
      && $0.chapters.map(\.stat) == OctoberComparison.stats
      && FileManager.default.isReadableFile(atPath: $0.video.path)
  }

  var body: some View {
    VStack(spacing: 0) {
      SheetTop("Test the format")
      if trial.paused {
        VStack(spacing: 20) {
          Heading("Test paused")
          if !issue.isEmpty { SmallNote(issue) }
          Button(issue.isEmpty ? "Resume" : "Try again", action: resume).buttonStyle(ActionStyle())
        }.padding(20).frame(maxHeight: .infinity)
      } else if trial.stage == .brief {
        brief
      } else {
        ScrollView {
          VStack(alignment: .leading, spacing: 20) {
            switch trial.stage {
            case .welcome: welcome
            case .questions: question
            case .result: result
            case .brief: EmptyView()
            }
          }.padding(20)
        }.id(trial.stage == .questions ? trial.answers.count : -1)
      }
    }
    .sheet(isPresented: $showTotals) { GroupResults(group: group).castleSheet() }
    .onDisappear {
      trial.pause(now)
      stopFilm()
    }
    .onChange(of: phase) { _, next in if next != .active { pause() } }
    .onReceive(
      NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification).receive(on: RunLoop.main)
    ) { event in
      if player != nil,
        event.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue
      {
        pause()
      }
    }
    .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime).receive(on: RunLoop.main)) { e in
      guard let item = e.object as? AVPlayerItem, item === player?.currentItem else { return }
      if trial.paused { endedWhilePaused = true } else { openQuestions() }
    }
    .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemFailedToPlayToEndTime).receive(on: RunLoop.main))
    { event in
      if let item = event.object as? AVPlayerItem, item === player?.currentItem { failedPlayback() }
    }
    .onReceive(Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()) { _ in
      guard let player, !trial.paused else { return }
      if player.currentItem?.status == .failed || player.status == .failed {
        failedPlayback()
      } else if player.timeControlStatus == .paused {
        pause()
      } else if player.currentTime().seconds.isFinite {
        elapsed = player.currentTime().seconds
      }
    }
  }

  @ViewBuilder private var welcome: some View {
    Overline("Oct 31, 2025  ·  Historical replay").foregroundStyle(Color.mintGreen)
    Text("What will you remember?").font(.title.bold()).tracking(-0.8)
    Text("We’ll randomly assign a video or headlines about a simulated portfolio. Then answer three questions from memory.")
      .foregroundStyle(Color.labelSoft).lineSpacing(3)
    Label("Allow a minute and turn on sound.", systemImage: "speaker.wave.2")
      .font(.subheadline.weight(.medium))
    VStack(alignment: .leading, spacing: 10) {
      Toggle("Include in group totals", isOn: $include).font(.headline)
      SmallNote(
        include
          ? "First time only. Anyone here can see totals for starts, scores and time until the app quits or totals are cleared. Leaving early still counts as a start."
          : "Your practice score and time appear here only. Closing clears your answers. Nothing is sent or saved.")
    }.padding(16).tile()
    if let film = Self.film {
      Button(include ? "Agree and start" : "Start practice") {
        trial.begin(in: group, count: include, now: now)
        if trial.format == .video {
          player = AVPlayer(url: film.video)
          resume()
        }
      }.buttonStyle(ActionStyle())
    } else {
      SmallNote("The October replay is missing or has changed. This test needs the original film.")
    }
    totalsButton
  }

  private var totalsButton: some View {
    Button("View group totals") { showTotals = true }.buttonStyle(ActionStyle(filled: false))
  }

  private var brief: some View {
    VStack(spacing: 12) {
      HStack {
        Overline("Oct 31, 2025  ·  Replay").foregroundStyle(Color.mintGreen)
        Spacer()
        RoundAction("Pause test", "pause.fill", size: 34) { pause() }
      }
      if let player, let film = Self.film {
        MovieSurface(player: player).frame(maxWidth: .infinity, maxHeight: .infinity)
          .clipShape(.rect(cornerRadius: 16))
          .accessibilityLabel("Narrated portfolio update")
        HStack {
          ProgressView(value: min(elapsed, film.duration), total: film.duration)
          Text(timeText(elapsed) + " / " + film.watchTime).font(.caption.monospacedDigit())
        }
      } else if trial.format == .headlines {
        ScrollView {
          VStack(alignment: .leading, spacing: 14) {
            ForEach(OctoberComparison.headlines.indices, id: \.self) { i in
              if i > 0 { Hairline() }
              let line = OctoberComparison.headlines[i]
              headline(line.0, line.1)
            }
          }.padding(.vertical, 12)
        }
      }
      Button("Start questions", action: openQuestions).buttonStyle(ActionStyle())
    }.padding(.horizontal, 20).padding(.bottom, 12)
  }

  private func headline(_ title: String, _ detail: String) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Heading(title)
      Text(detail).foregroundStyle(Color.labelSoft).lineSpacing(2)
    }.frame(maxWidth: .infinity, alignment: .leading)
  }

  @ViewBuilder private var question: some View {
    let index = trial.answers.count
    let item = trial.questions[index]
    Overline("Question \(index + 1) of 3").foregroundStyle(Color.mintGreen)
    Text(item.prompt).font(.title2.bold()).fixedSize(horizontal: false, vertical: true)
    VStack(spacing: 10) {
      ForEach(item.choices, id: \.self) { answer in
        let selected = choice == answer
        Button {
          choice = answer
        } label: {
          HStack {
            Text(answer).font(.headline)
            Spacer()
            Image(systemName: selected ? "largecircle.fill.circle" : "circle")
              .foregroundStyle(selected ? Color.mintGreen : Color.hint)
          }.padding(17).tile(15)
        }.buttonStyle(SoftPress()).accessibilityAddTraits(selected ? .isSelected : [])
      }
    }
    Button(index == 2 ? "See results" : "Next question") {
      trial.submit(choice, in: group, now: now)
      choice = ""
    }.buttonStyle(ActionStyle()).disabled(choice.isEmpty).opacity(choice.isEmpty ? 0.45 : 1)
  }

  @ViewBuilder private var result: some View {
    Overline(trial.format.rawValue + (trial.counted ? "  ·  Group attempt" : "  ·  Practice"))
      .foregroundStyle(Color.mintGreen)
    Text("\(trial.score) of 3 correct").font(.largeTitle.bold()).tracking(-1)
    SmallNote(String(format: "%.1fs on the brief  ·  %.1fs including questions", trial.briefSeconds, trial.seconds))
    ForEach(trial.questions.indices, id: \.self) { i in
      let item = trial.questions[i]
      let right = item.answer == trial.answers[i]
      HStack(alignment: .top, spacing: 12) {
        Image(systemName: right ? "checkmark.circle.fill" : "xmark.circle.fill")
          .foregroundStyle(right ? Color.mintGreen : Color.loss)
        VStack(alignment: .leading, spacing: 6) {
          Text(right ? item.answer : "You chose \(trial.answers[i])").font(.headline)
          if !right { Text("Answer  ·  \(item.answer)").font(.subheadline.bold()).foregroundStyle(Color.mintGreen) }
          Text(item.explanation).font(.subheadline).foregroundStyle(Color.labelSoft)
        }
      }
    }
    SmallNote("One attempt can’t tell us which format works better. Give the next turn to someone new.")
    Button("New participant") {
      trial = ComparisonTrial()
      include = false
      elapsed = 0
    }.buttonStyle(ActionStyle())
    totalsButton
  }

  private func pause() {
    trial.pause(now)
    player?.pause()
  }

  private func resume() {
    issue = ""
    if endedWhilePaused {
      endedWhilePaused = false
      trial.resume(now)
      openQuestions()
      return
    }
    if let player {
      do {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .moviePlayback)
        try session.setActive(true)
        player.play()
      } catch {
        issue = "Audio is unavailable. Check your audio output and try again."
        pause()
        return
      }
    }
    trial.resume(now)
  }

  private func failedPlayback() {
    pause()
    issue = "The film couldn’t play. Retry from the beginning or close to end this attempt."
    if let film = Self.film {
      player = AVPlayer(url: film.video)
      elapsed = 0
    }
  }

  private func stopFilm() {
    guard let player else { return }
    player.pause()
    if trial.stage != .brief { self.player = nil }
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
  }

  private func openQuestions() {
    guard trial.stage == .brief, !trial.paused else { return }
    trial.openQuestions(now)
    stopFilm()
  }
}

private struct GroupResults: View {
  let group: ComparisonGroup
  @State private var clear = false

  var body: some View {
    VStack(spacing: 0) {
      SheetTop("Group totals")
      ScrollView {
        VStack(alignment: .leading, spacing: 18) {
          Overline("This device  ·  Current session").foregroundStyle(Color.mintGreen)
          if let gap = group.recallGap {
            VStack(alignment: .leading, spacing: 5) {
              Heading(gap)
              SmallNote("All three correct per start, video minus headlines")
            }
          } else {
            SmallNote("The comparison appears once someone starts in each format.")
          }
          Grid(alignment: .trailing, horizontalSpacing: 12, verticalSpacing: 16) {
            row("") { $0.rawValue }
            metric("Started") { "\($0.starts)" }
            metric("Finished") { $0.perStart($0.finishes) }
            metric("All correct") { $0.perStart($0.perfect) }
            Hairline().gridCellUnsizedAxes(.horizontal)
            metric("Accuracy") { $0.accuracy }
            metric("Brief time") { $0.mean($0.briefSeconds) }
            metric("Total time") { $0.mean($0.totalSeconds) }
          }.font(.subheadline.weight(.semibold)).monospacedDigit().padding(16).tile()
          SmallNote(
            "Finished and all correct include everyone who opted in and started. Accuracy is the share of correct answers among finishers. Times are averages for finishers, excluding pauses."
          )
          SmallNote(
            "Time on screen can’t tell us who paid attention. Small groups and repeat attempts can distort the comparison."
          )
          if !group.totals.isEmpty {
            Button("Clear totals", role: .destructive) { clear = true }
              .confirmationDialog("Clear both groups?", isPresented: $clear, titleVisibility: .visible) {
                Button("Clear totals", role: .destructive) { group.totals.removeAll() }
              }
          }
        }.padding(20)
      }
    }
  }

  private func row(_ label: String, _ value: (BriefFormat) -> String) -> some View {
    GridRow {
      Text(label).foregroundStyle(Color.labelSoft).frame(maxWidth: .infinity, alignment: .leading)
      Text(value(.video))
      Text(value(.headlines))
    }
  }

  private func metric(_ label: String, _ value: (ComparisonGroup.Totals) -> String) -> some View {
    row(label) { value(group.totals[$0] ?? .init()) }
  }
}
#endif
