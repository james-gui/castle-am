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
  @AppStorage(MorningVisit.autoKey) private var automatic = true
  @AppStorage(MorningVisit.allowSkipKey) private var allowSkip = false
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
            "Finish one reel before your first scroll. If you leave early, the next app on your list brings you back where you left off."
          )
          .font(.subheadline).foregroundStyle(Color.labelSoft).lineSpacing(3)
          VStack(spacing: 0) {
            Toggle(
              "Watch before scrolling",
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
          if window.enabled {
            today
            VStack(alignment: .leading, spacing: 7) {
              Toggle("Allow skipping", isOn: $allowSkip)
                .font(.system(size: 16, weight: .medium)).tint(.mintGreen)
              SmallNote(
                allowSkip
                  ? "Leave early and wait five seconds to skip for the day."
                  : "Only finishing clears today’s reel. You can pause and come back later."
              )
            }.padding(16).tile(17)
          }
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
                ? "Choose an app or pass its name from Shortcuts to switch back when the reel ends. Other apps use the app switcher."
                : automatic
                  ? "When your reel ends, you have three seconds to cancel the switch back to \(destination.label)."
                  : "The button to return to \(destination.label) appears once you finish the reel."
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
        Text("App selection happens in Shortcuts.").font(.subheadline)
      }
    case .unfinished, .claimed:
      if status == .claimed {
        SmallNote(
          "If the reel didn’t open, check Open When Run in Shortcuts. You can start here or try opening a selected app again in two minutes."
        )
      }
      Button {
        do {
          let pass = try MorningGate.device.recoverHandoff(resuming: status == .unfinished)
          guard let pass else {
            refreshStatus()
            return
          }
          let visit = MorningVisit(
            destination: destination, autoReturn: automatic && status == .unfinished, pass: pass)
          Task { await library.beginVisit(visit) }
        } catch { issue = "Couldn’t open the morning reel. Try again after unlocking your iPhone." }
      } label: {
        Label(
          status == .claimed ? "Watch today’s reel" : "Continue morning reel",
          systemImage: "play.fill")
      }.buttonStyle(ActionStyle(filled: false))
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
            "1", "Turn on Watch before scrolling",
            "Pick a time window in Castle. For a single app, choose it under Return to.")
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
            "For several apps on iOS 18.2 or later, add Get Current App first. Set App name to Current App and choose Name. On older versions, leave App name blank. Keep Castle AM off the list."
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
            "Shortcuts runs when an app opens or becomes active. Your iPhone still lets you leave. Turn off Watch before scrolling to pause this feature."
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
