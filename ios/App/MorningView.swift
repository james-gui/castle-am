import SwiftUI

private enum WindowChoice: String, CaseIterable {
  case morning = "Morning"
  case anytime = "All day"
  case custom = "Custom"

  init(_ window: MorningWindow) {
    if window.startMinute == 0 && window.endMinute == 1440 {
      self = .anytime
    } else if window.startMinute == 300 && window.endMinute == 720 {
      self = .morning
    } else {
      self = .custom
    }
  }
}

struct MorningRedirectSettings: View {
  @EnvironmentObject private var library: Library
  @Environment(\.scenePhase) private var phase
  @AppStorage(MorningVisit.returnKey) private var destination: ReturnApp = .previous
  @AppStorage(MorningVisit.autoKey) private var automatic = false
  @State private var window = MorningWindow()
  @State private var choice = WindowChoice.morning
  @State private var status = MorningGate.Status.unclaimed
  @State private var issue = ""
  @State private var setup = false

  var body: some View {
    VStack(spacing: 0) {
      SheetTop("Morning redirect")
      ScrollView {
        VStack(alignment: .leading, spacing: 18) {
          Text(
            "Watch one portfolio reel before your first scroll. After that, your apps open as usual."
          )
          .font(.subheadline).foregroundStyle(Color.labelSoft).lineSpacing(3)
          VStack(spacing: 0) {
            Toggle(
              "Once a day",
              isOn: Binding(
                get: { window.enabled },
                set: { enabled in
                  var next = window
                  next.enabled = enabled
                  save(next)
                })
            ).font(.headline).tint(.mintGreen).padding(.vertical, 14)
            Hairline()
            Picker("Time window", selection: Binding(get: { choice }, set: select)) {
              ForEach(WindowChoice.allCases, id: \.self) { preset in Text(preset.rawValue) }
            }.pickerStyle(.segmented).padding(.vertical, 14)
            if choice == .custom {
              DatePicker(
                "From", selection: time(\.startMinute), displayedComponents: .hourAndMinute
              )
              .padding(.bottom, 12)
              DatePicker("Until", selection: time(\.endMinute), displayedComponents: .hourAndMinute)
                .padding(.bottom, 14)
            } else {
              HStack {
                Text(choice == .anytime ? "First open after midnight" : timeLabel)
                  .font(.subheadline).foregroundStyle(Color.labelSoft)
                Spacer()
                Text("Local time").font(.footnote).foregroundStyle(Color.hint)
              }.padding(.bottom, 15)
            }
          }.padding(.horizontal, 16).tile(17)
          if !issue.isEmpty {
            Text(issue).font(.footnote).foregroundStyle(Color.loss).accessibilityAddTraits(
              .isStaticText)
          }
          if window.enabled { today }
          VStack(alignment: .leading, spacing: 9) {
            VStack(spacing: 0) {
              HStack {
                Text("Return to")
                Spacer()
                Picker("Return to", selection: $destination) {
                  ForEach(ReturnApp.allCases) { app in Text(app.label).tag(app) }
                }.labelsHidden().tint(.mintGreen)
              }.frame(minHeight: 54)
              Hairline()
              Toggle("Return automatically", isOn: $automatic).tint(.mintGreen)
                .padding(.vertical, 13)
            }.font(.system(size: 16, weight: .medium)).padding(.horizontal, 16).tile(17)
            SmallNote(
              destination == .previous
                ? "Swipe along the bottom edge to go back. For automatic return, select an app here or pass its name in Shortcuts."
                : automatic
                  ? "When your reel ends, you have three seconds to cancel the switch back to \(destination.label)."
                  : "Tap \(destination.label) in the player to switch back, even before the reel ends."
            )
          }
          VStack(spacing: 10) {
            Button {
              setup = true
            } label: {
              Label("Set up in Shortcuts", systemImage: "arrow.triangle.turn.up.right.diamond")
            }.buttonStyle(ActionStyle())
            Button {
              let visit = MorningVisit(destination: destination, preview: true)
              Task { await library.beginVisit(visit) }
            } label: {
              Label("Preview reel", systemImage: "play.fill")
            }.buttonStyle(ActionStyle(filled: false))
          }
          SmallNote(
            "Choose your apps in Apple Shortcuts. Preview plays a saved reel without using today’s redirect or switching apps automatically."
          )
        }.padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 28)
      }.scrollIndicators(.hidden)
    }
    .onAppear {
      do {
        window = try MorningGate.device.load()
        choice = WindowChoice(window)
        status = try MorningGate.device.status()
      } catch {
        issue = "Couldn’t read your redirect settings. Try again after unlocking your iPhone."
      }
    }
    .onChange(of: phase) { _, state in
      if state == .active { refreshStatus() }
    }
    .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
      refreshStatus()
    }
    .sheet(isPresented: $setup) { MorningSetup().castleSheet() }
  }

  @ViewBuilder private var today: some View {
    switch status {
    case .unclaimed:
      HStack(spacing: 8) {
        Image(systemName: "sunrise").foregroundStyle(Color.mintGreen)
        Text("Requires Shortcuts").font(.subheadline)
        Spacer()
        Button("Skip today") {
          do {
            try MorningGate.device.skipToday()
            refreshStatus()
          } catch { issue = "Couldn’t skip today. Try again." }
        }.font(.subheadline.weight(.medium)).foregroundStyle(Color.mintGreen).frame(minHeight: 44)
      }
    case .claimed:
      SmallNote(
        "Shortcuts checked today but Castle didn’t open. Check the action’s Open When Run setting. Use Preview reel to watch now."
      )
    case .consumed:
      SmallNote("Done for today. Your next redirect is tomorrow.")
    case .skipped:
      SmallNote("Skipped for today. Your apps will open as usual until tomorrow.")
    }
  }

  private func refreshStatus() {
    do { status = try MorningGate.device.status() } catch {
      issue = "Couldn’t check today’s redirect."
    }
  }

  private func select(_ next: WindowChoice) {
    var candidate = MorningWindow(enabled: window.enabled)
    if next == .anytime {
      candidate.startMinute = 0
      candidate.endMinute = 1440
    }
    if next == .custom && choice == .custom { return }
    if save(candidate) { choice = next }
  }

  // Editing a clock time must work even if that hour is missing today due to DST.
  private func date(_ minutes: Int) -> Date {
    let calendar = Calendar(identifier: .gregorian)
    let base = calendar.date(from: DateComponents(year: 2025, month: 1, day: 15)) ?? Date()
    return calendar.date(byAdding: .minute, value: minutes, to: base) ?? base
  }

  private var timeLabel: String {
    date(window.startMinute).formatted(date: .omitted, time: .shortened) + " – "
      + date(window.endMinute).formatted(date: .omitted, time: .shortened)
  }

  private func time(_ key: WritableKeyPath<MorningWindow, Int>) -> Binding<Date> {
    Binding(
      get: { date(window[keyPath: key]) },
      set: { value in
        let parts = Calendar.current.dateComponents([.hour, .minute], from: value)
        var next = window
        next[keyPath: key] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        save(next)
      })
  }

  @discardableResult private func save(_ next: MorningWindow) -> Bool {
    guard next.isValid else {
      issue = "Choose an end time later than the start. Your previous times are still saved."
      return false
    }
    do {
      if next != window { try MorningGate.device.save(next) }
      window = next
      issue = ""
      return true
    } catch {
      issue = "Couldn’t save on this iPhone. Your previous setting still applies."
      return false
    }
  }
}

private struct MorningSetup: View {
  @Environment(\.openURL) private var openURL
  @State private var unavailable = false
  var body: some View {
    VStack(spacing: 0) {
      SheetTop("Set up in Shortcuts")
      ScrollView {
        VStack(alignment: .leading, spacing: 23) {
          SmallNote(
            "Your iPhone controls which apps trigger Castle. Set this up once on this device.")
          step(
            "1", "Turn on Once a day",
            "In Castle, pick a time window. Choose a return app if you’d like a back button.")
          step(
            "2", "Choose your apps",
            "In Shortcuts, open Automation, tap + and choose App. Select Instagram or any apps you like."
          )
          step("3", "Use Is Opened", "Select Is Opened and Run Immediately, then tap Next.")
          step(
            "4", "Add Check morning brief",
            "Create a blank shortcut and add Castle AM’s Check morning brief action. Leave Open When Run on if shown, then save."
          )
          SmallNote(
            "For several apps, add Get Current App first and pass its name to App name. Unknown apps use the app switcher. Leave Castle AM out of your list."
          )
          Button {
            if let url = URL(string: "shortcuts://") {
              openURL(url) { accepted in unavailable = !accepted }
            }
          } label: {
            Label("Open Shortcuts", systemImage: "arrow.up.right")
          }.buttonStyle(ActionStyle())
          if unavailable { SmallNote("Open Apple Shortcuts on your iPhone to continue.") }
          SmallNote(
            "Turn off Once a day to pause. To remove the trigger, delete it in Shortcuts. Your daily reminder works separately."
          )
        }.padding(20)
      }
    }
  }

  private func step(_ number: String, _ title: String, _ body: String) -> some View {
    HStack(alignment: .top, spacing: 14) {
      Text(number).font(.subheadline.weight(.semibold)).foregroundStyle(Color.mintGreen)
        .frame(width: 28, height: 28).background(Color.mintGreen.opacity(0.1), in: Circle())
      VStack(alignment: .leading, spacing: 6) {
        Text(title).font(.system(size: 17, weight: .semibold))
        Text(body).font(.subheadline).foregroundStyle(Color.labelSoft).lineSpacing(3)
          .fixedSize(horizontal: false, vertical: true)
      }
    }.accessibilityElement(children: .combine)
  }
}
struct MorningPlayback: View {
  @EnvironmentObject private var library: Library
  let visit: MorningVisit

  var body: some View {
    if let film = library.visitFilm {
      ReelPlayer(item: film, start: 0, visit: visit).tint(.white)
    } else {
      VStack(spacing: 0) {
        HStack {
          Wordmark()
          Spacer()
          RoundAction("Close morning brief", "xmark", size: 34) { library.endVisit(visit.id) }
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
                library.replaceVisitFilm(visit.id)
              }.buttonStyle(ActionStyle())
            } else {
              Button("Retry") { Task { await library.retryVisit(visit.id) } }
                .buttonStyle(ActionStyle())
            }
          } else if let job = library.working, job.running {
            Heading(job.phase)
            ProgressView(value: min(1, max(0, job.progress))).tint(Color.mintGreen)
            Text("Making your reel on Mac · \(Int(job.progress * 100))%")
              .font(.footnote).foregroundStyle(Color.hint).monospacedDigit()
          } else {
            ProgressView().tint(Color.mintGreen)
            Heading(visit.preview ? "Opening preview" : "Finding your morning reel")
          }
        }.padding(.horizontal, 12)
        Spacer()
        MorningReturn(visit: visit, finished: false, pause: {})
        Button("Stay in Castle") { library.endVisit(visit.id) }
          .font(.subheadline.weight(.medium)).frame(minHeight: 50)
      }.padding(.horizontal, 20).padding(.vertical, 12).background(Color.base.ignoresSafeArea())
    }
  }
}

/// Only fixed destinations are allowed. Prefer the installed app's universal link,
/// then its URL scheme. No web fallback, arbitrary URL or access to the user's feed.
struct MorningReturn: View {
  @EnvironmentObject private var library: Library
  @Environment(\.scenePhase) private var phase
  @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
  @State private var remaining: Int?
  @State private var trying = false
  @State private var failed = false
  @State private var interrupted = false
  let visit: MorningVisit
  let finished: Bool
  var compact = false
  let pause: () -> Void

  var body: some View {
    Group {
      if visit.destination == .previous {
        Label("Swipe right along the bottom edge to switch back.", systemImage: "arrow.right")
          .font(.subheadline).foregroundStyle(Color.labelSoft)
          .fixedSize(horizontal: false, vertical: true).frame(minHeight: 44)
      } else if compact {
        Button(action: open) {
          Label(visit.destination.label, systemImage: "arrow.up.right")
            .font(.system(size: 13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
            .foregroundStyle(Color.mintGreen).padding(.horizontal, 10).frame(minHeight: 34)
            .background(Color.mintGreen.opacity(0.10), in: Capsule()).frame(minHeight: 44)
        }.buttonStyle(SoftPress())
          .accessibilityLabel("Back to " + visit.destination.label)
          .fixedSize(horizontal: true, vertical: false)
      } else {
        Button(action: open) {
          Label(
            "Back to " + visit.destination.label + (remaining.map { " · \($0)" } ?? ""),
            systemImage: "arrow.up.right"
          )
          .monospacedDigit()
        }.buttonStyle(ActionStyle())
          .accessibilityHint(
            remaining != nil ? "Select Stay in Castle to cancel the countdown." : "")
      }
    }
    .disabled(trying)
    .alert("Couldn’t open \(visit.destination.label)", isPresented: $failed) {
      Button("Stay in Castle") { library.endVisit(visit.id) }
      Button("Close", role: .cancel) {}
    } message: {
      Text(
        "Check that \(visit.destination.label) is installed. You can also swipe right along the bottom edge to switch back."
      )
    }
    .onChange(of: phase) { _, state in
      if state != .active {
        interrupted = true
        remaining = nil
      }
    }
    .task(id: voiceOver) {
      guard finished, !compact, !visit.preview, visit.autoReturn, !voiceOver, !interrupted,
        phase == .active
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

  private func open() {
    guard !trying, phase == .active, library.visit?.id == visit.id else { return }
    pause()
    interrupted = true
    remaining = nil
    trying = true
    Task { @MainActor in
      defer { trying = false }
      for url in visit.destination.routes {
        guard phase == .active, library.visit?.id == visit.id else { return }
        let options: [UIApplication.OpenExternalURLOptionsKey: Any] =
          url.scheme == "https" ? [.universalLinksOnly: true] : [:]
        if await UIApplication.shared.open(url, options: options) {
          library.endVisit(visit.id)
          return
        }
      }
      failed = true
    }
  }
}

struct MorningFinish: View {
  @EnvironmentObject private var library: Library
  let visit: MorningVisit
  var body: some View {
    ZStack {
      Color.black
      VStack(spacing: 18) {
        Image(systemName: "checkmark.circle").font(.system(size: 35, weight: .medium))
          .foregroundStyle(Color.mintGreen).accessibilityHidden(true)
        Text(visit.preview ? "Preview complete" : "You’re caught up")
          .font(.title2.weight(.semibold)).tracking(-0.5)
        Text(
          visit.preview
            ? "Your daily redirect is unchanged."
            : "Your apps will open as usual for the rest of today."
        )
        .font(.subheadline).foregroundStyle(Color.labelSoft).multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        MorningReturn(visit: visit, finished: true, pause: {})
        Button("Stay in Castle") { library.endVisit(visit.id) }
          .buttonStyle(ActionStyle(filled: false))
      }.padding(.horizontal, 30)
    }.background(Color.black)
  }
}
