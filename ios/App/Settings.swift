import SwiftUI
import UserNotifications

func morningDate(_ minute: Int) -> Date {
  Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: Date())
    ?? Date()
}
struct SettingsView: View {
  @EnvironmentObject private var library: Library
  @State private var morning = false
  @State private var redirect = false
  #if CASTLE_PHONE
    @State private var showDailyFolder = false
  #endif
  #if CASTLE_SCREEN
  @ObservedObject private var health = FocusStatus.shared
  private var redirectStatus: String { health.label }
  #else
  @State private var redirectStatus = "Off"
  #endif
  @Environment(\.scenePhase) private var phase
  private func updateRedirect() {
    #if CASTLE_SCREEN
    health.refresh()
    #else
    guard let window = try? MorningGate.device.load() else {
      redirectStatus = "Check setup"
      return
    }
    if !window.enabled {
      redirectStatus = "Off"
      return
    }
    switch try? MorningGate.device.status() {
    case .skipped: redirectStatus = "Skipped"
    case .consumed: redirectStatus = "Done today"
    case .unfinished: redirectStatus = "In progress"
    case .claimed, nil: redirectStatus = "Check setup"
    case .unclaimed: redirectStatus = "On"
    }
    #endif
  }
  @State private var edition = false
  @State private var about = false
  @State private var compare = false
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 23) {
        PageTitle("Settings")
        #if CASTLE_PHONE
          VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
              Image(systemName: "iphone").foregroundStyle(Color.mintGreen).font(.title2)
              VStack(alignment: .leading, spacing: 4) {
                Text("On this iPhone").font(.headline)
                Text(
                  library.personal.map { "Saved close · " + dateLabel($0.asOf) }
                    ?? "Amazon earnings replay"
                )
                .font(.subheadline).foregroundStyle(Color.labelSoft)
              }
            }
            ImportPhoneBrief()
            Hairline()
            row(
              "Daily folder", "folder",
              library.dailyFolder == nil
                ? "Connect" : library.folderIssue == nil ? "Connected" : "Check folder"
            ) { showDailyFolder = true }
          }.padding(16).tile(17)
            .sheet(isPresented: $showDailyFolder) { DailyFolderSheet().castleSheet() }
        #else
          HStack(spacing: 14) {
            CastleMark().fill(Color.mintGreen).frame(width: 29, height: 27)
              .frame(width: 52, height: 52).background(Color.mintGreen.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 5) {
              Text("Mac companion").font(.system(size: 17, weight: .semibold))
              HStack(spacing: 6) {
                Circle().fill(library.connected ? Color.mintGreen : Color.orange).frame(
                  width: 6, height: 6)
                Text(library.connected ? "Connected locally" : "Offline").font(.subheadline)
                  .foregroundStyle(Color.labelSoft)
              }
            }
            Spacer()
            RoundAction("Check connection", "arrow.clockwise", size: 35) {
              Task {
                await library.sync()
                library.announce(library.connected ? "Mac connected" : Companion.offline)
              }
            }
          }.padding(15).tile()
          if !library.connected {
            SmallNote(Companion.offline)
          }
        #endif
        VStack(alignment: .leading, spacing: 13) {
          Heading("Preferences")
          VStack(spacing: 0) {
            row(MorningVisit.preferenceTitle, "sunrise", redirectStatus) { redirect = true }
            Hairline()
            row(
              "Morning brief", "bell",
              library.options.enabled
                ? morningDate(library.options.minute).formatted(date: .omitted, time: .shortened)
                : "Off"
            ) { morning = true }
            Hairline()
            row(
              "Market data", "chart.line.uptrend.xyaxis",
              library.current.replay ? "Replay" : "Massive"
            ) { edition = true }
            #if !CASTLE_PHONE
              Hairline()
              Toggle(isOn: $library.options.direct) {
                Label("Astra direction", systemImage: "wand.and.stars").font(
                  .system(size: 16, weight: .medium))
              }.tint(.mintGreen).padding(.vertical, 14).onChange(of: library.options.direct) {
                _, _ in
                library.saveOptions()
              }
            #endif
          }.padding(.horizontal, 16).tile(17)
          if let issue = library.reminderIssue { SmallNote(issue) }
          if let error = library.deliveryError { SmallNote(error) }
          #if !CASTLE_PHONE
            SmallNote(
              "Use your Mac’s Codex session for camera and motion choices. It receives scene types and timing. Prices, clips and API keys stay out of the prompt. Local direction takes over if Codex is unavailable."
            )
          #endif
        }
        VStack(alignment: .leading, spacing: 12) {
          Heading("About")
          VStack(spacing: 0) {
            row("How Castle works", "info.circle", "") { about = true }
            Hairline()
            row("Test the format", "rectangle.on.rectangle", "") { compare = true }
          }.padding(.horizontal, 16).tile(17)
          SmallNote("Castle AM  ·  1.0\nSimulated positions. For information only.")
        }
      }.padding(20).padding(.bottom, 30)
    }.scrollIndicators(.hidden)
      .onAppear(perform: updateRedirect)
      .onChange(of: phase) { _, state in if state == .active { updateRedirect() } }
      .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
        updateRedirect()
      }
      .sheet(isPresented: $morning, onDismiss: updateRedirect) { MorningSheet().castleSheet() }
      .sheet(isPresented: $redirect, onDismiss: updateRedirect) {
        MorningRedirectSettings().castleSheet()
      }
      .sheet(isPresented: $edition) { EditionSheet().castleSheet() }
      .sheet(isPresented: $about) { AboutSheet().castleSheet() }
      .sheet(isPresented: $compare) { ComparisonSheet().castleSheet() }
  }
  func row(_ name: String, _ symbol: String, _ status: String, action: @escaping () -> Void)
    -> some View
  {
    Button(action: action) {
      HStack(spacing: 9) {
        Label(name, systemImage: symbol).font(.system(size: 16, weight: .medium))
        Spacer()
        if !status.isEmpty { Text(status).font(.subheadline).foregroundStyle(Color.hint) }
        Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold))
          .foregroundStyle(Color.hint)
      }.frame(minHeight: 57).contentShape(Rectangle())
    }.buttonStyle(SoftPress())
  }
}
struct EditionSheet: View {
  @EnvironmentObject private var library: Library
  @Environment(\.dismiss) private var dismiss
  @State private var message = ""
  @State private var requested = false
  @State private var starting = false
  private var busy: Bool { starting || library.refreshing }
  var body: some View {
    VStack(spacing: 0) {
      SheetTop("Market data")
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          SmallNote(
            "The eight holdings are simulated. Choose which prices and reporting to use for the chart and new reels."
          )
          #if CASTLE_PHONE
            if let market = library.personal {
              option(
                "personal", "Saved close", "Massive  ·  " + dateLabel(market.asOf),
                icon: "chart.xyaxis.line")
            }
          #else
            option(
              "personal", library.closeLabel,
              library.personal.map { "Massive  ·  " + dateLabel($0.asOf) }
                ?? "Connect your Mac and refresh", icon: "chart.xyaxis.line")
          #endif
          option(
            "replay", "Amazon earnings", "Replay  ·  " + dateLabel(Market.sample.asOf),
            icon: "clock.arrow.circlepath")
          #if CASTLE_PHONE
            ImportPhoneBrief { dismiss() }
          #else
            if !message.isEmpty {
              SmallNote(message)
            } else if !busy
              && (requested || library.personalIsSaved || !library.issue.isEmpty)
            {
              SmallNote(library.marketCheckSummary)
            }
            Button {
              starting = true
              requested = true
              message = ""
              Task {
                defer { starting = false }
                await library.sync()
                guard library.connected else {
                  message = Companion.offline
                  return
                }
                message = await library.refreshPrices() ?? ""
              }
            } label: {
              if busy {
                HStack {
                  ProgressView()
                  Text("Checking Massive…")
                }
              } else {
                Label("Refresh prices & news", systemImage: "arrow.clockwise")
              }
            }.buttonStyle(ActionStyle(filled: false)).disabled(busy)
              .task(id: library.refreshing) {
                while library.refreshing && !Task.isCancelled {
                  do { try await Task.sleep(for: .seconds(1)) } catch { return }
                  await library.sync()
                }
              }
            SmallNote(
              "The latest close may be delayed. Prices are in USD. Refresh checks for a completed session and new reporting. Personal editions stay on this Mac and its simulator unless you export them or connect a daily folder."
            )
          #endif
        }.padding(.horizontal, 20).padding(.vertical, 12)
      }
    }.presentationDetents([.fraction(0.75), .large])
  }
  func option(_ id: String, _ name: String, _ description: String, icon: String) -> some View {
    let active = (library.current.replay ? "replay" : "personal") == id
    return Button {
      if id == "personal" && library.personal == nil {
        message = "Refresh the market data first."
        return
      }
      library.options.edition = id
      library.saveOptions()
      dismiss()
    } label: {
      HStack(spacing: 13) {
        Image(systemName: icon).font(.system(size: 21)).frame(width: 28).foregroundStyle(
          active ? Color.mintGreen : Color.labelSoft)
        VStack(alignment: .leading, spacing: 5) {
          Text(name).font(.system(size: 17, weight: .semibold))
          Text(description).font(.footnote).foregroundStyle(Color.hint)
        }
        Spacer()
        Image(systemName: active ? "checkmark.circle.fill" : "circle").font(.title3)
          .foregroundStyle(active ? Color.mintGreen : Color.hint)
      }.padding(16).tile(18).overlay {
        if active {
          RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(
            Color.mintGreen, lineWidth: 1.4)
        }
      }
    }.buttonStyle(SoftPress()).accessibilityAddTraits(active ? .isSelected : [])
  }
}

struct MorningSheet: View {
  @EnvironmentObject private var library: Library
  @Environment(\.dismiss) private var dismiss
  @Environment(\.openURL) private var openURL
  @State private var date = Date()
  @State private var enabled = false
  @State private var notify = false
  @State private var busy = false
  @State private var denied = false
  @State private var redirect = false
  @State private var result = ""
  var body: some View {
    VStack(spacing: 0) {
      SheetTop("Morning brief")
      ScrollView {
        VStack(alignment: .leading, spacing: 18) {
          VStack(spacing: 0) {
            #if CASTLE_PHONE
              Toggle("Daily reminder", isOn: $enabled).font(.headline).tint(Color.mintGreen)
                .padding(.vertical, 16)
            #else
              Toggle("Prepare on Mac", isOn: $enabled).font(.headline).tint(Color.mintGreen)
                .padding(.vertical, 16)
              if enabled {
                Hairline()
                Toggle("Daily reminder", isOn: $notify).tint(Color.mintGreen)
                  .padding(.vertical, 13)
              }
            #endif
            Hairline()
            DatePicker("Local time", selection: $date, displayedComponents: .hourAndMinute)
              .datePickerStyle(.compact).padding(.vertical, 14)
          }.padding(.horizontal, 16).tile().disabled(busy)
          #if CASTLE_PHONE
            SmallNote(
              library.dailyFolder == nil
                ? "The reminder opens the saved brief. Import a new close or connect a daily folder to update it. The redirect works separately."
                : "Opening this reminder checks your daily folder for a new close. The redirect works separately."
            )
          #else
            SmallNote(
              "Keep your Mac awake with Castle running. Rendering starts ten minutes before this time. For the app switch alone, leave Daily reminder off."
            )
          #endif
          VStack(alignment: .leading, spacing: 10) {
            #if CASTLE_PHONE
              Overline("Saved edition").foregroundStyle(Color.hint)
              if let film = library.preferred {
                Text(film.displayTitle).font(.headline)
                Text(film.label + " · " + dateLabel(film.asOf) + " · " + film.watchTime)
                  .font(.subheadline).foregroundStyle(Color.labelSoft)
              }
            #else
              Overline("Next edition").foregroundStyle(Color.hint)
              Text(
                library.renderOptions.edition == "personal"
                  ? "Latest available close" : "Amazon earnings replay"
              ).font(.system(size: 17, weight: .semibold))
              Text(
                library.options.style.name + "  ·  "
                  + (library.options.length == "full" ? "Full" : "Quick") + "  ·  "
                  + library.options.voice.capitalized
              ).font(.subheadline).foregroundStyle(Color.labelSoft)
            #endif
          }.frame(maxWidth: .infinity, alignment: .leading).padding(16).tile()
          if !result.isEmpty { SmallNote(result) }
          if let issue = library.reminderIssue { SmallNote(issue) }
          if let error = library.deliveryError { SmallNote(error) }
          if denied, let url = URL(string: UIApplication.openSettingsURLString) {
            Button("Open notification settings") { openURL(url) }.foregroundStyle(Color.mintGreen)
          }
          Button {
            save(false)
          } label: {
            if busy { ProgressView().tint(.black) } else { Text("Save schedule") }
          }.buttonStyle(ActionStyle()).disabled(busy)
          Button {
            save(true)
          } label: {
            Label("Test reminder in 6 seconds", systemImage: "bell.badge")
          }.buttonStyle(ActionStyle(filled: false)).disabled(busy)
          SmallNote(
            "Test sends one notification. It leaves the daily schedule and morning redirect unchanged."
          )
          Button {
            redirect = true
          } label: {
            HStack {
              Label(MorningVisit.preferenceTitle, systemImage: "sunrise")
              Spacer()
              Image(systemName: "chevron.right").font(.footnote)
            }.font(.subheadline.weight(.semibold)).frame(minHeight: 44).contentShape(Rectangle())
          }.buttonStyle(SoftPress()).sheet(isPresented: $redirect) {
            MorningRedirectSettings().castleSheet()
          }
          #if CASTLE_SCREEN
          SmallNote("Pause selected apps or Safari sites until you finish your morning reel.")
          #else
          SmallNote(
            "Start your first scroll with a reel. Switch away early and it resumes on your next selected app open. Requires Shortcuts."
          )
          #endif
        }.padding(.horizontal, 20).padding(.vertical, 12)
      }
    }.onAppear {
      enabled = library.options.enabled
      notify = library.wantsReminder
      date = morningDate(library.options.minute)
    }
  }
  func save(_ test: Bool) {
    busy = true
    denied = false
    result = ""
    var candidate = enabled ? library.renderOptions : library.options
    let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
    candidate.minute = (parts.hour ?? 7) * 60 + (parts.minute ?? 0)
    candidate.enabled = enabled
    Task {
      defer { busy = false }
      do {
        let plan = candidate.notificationPlan(sendReminder: notify)
        try await Notifications.schedule(plan, test: test)
        if test {
          library.announce("Preview scheduled. Tap the alert to open your brief.")
          dismiss()
          return
        }
        await library.saveSchedule(candidate, sendReminder: notify)
        guard library.deliveryError == nil else { return }
        #if CASTLE_PHONE
          library.announce(candidate.enabled ? "Daily reminder set" : "Daily reminder turned off")
        #else
          let confirmation = notify
            ? "Morning reel and reminder scheduled" : "Morning reel scheduled without an alert"
          library.announce(candidate.enabled ? confirmation : "Scheduled render turned off")
        #endif
        dismiss()
      } catch {
        denied = (error as? Companion.Failure)?.code == "denied"
        result = error.localizedDescription
      }
    }
  }
}

struct AboutSheet: View {
  var body: some View {
    VStack(spacing: 0) {
      SheetTop("How Castle works")
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          Heading("One close, eight holdings")
          SmallNote(
            "We multiply the change in each closing price by your simulated shares. The largest dollar moves lead. The full reel groups smaller moves so you can see how the total adds up. Prices exclude dividends, fees and taxes."
          )
          Heading("Where the story comes from")
          SmallNote(
            "Market news and filings add context. A headline alone can’t establish why a stock moved. Open the transcript for dates and sources. The built-in replay uses closes and public disclosures from October 2025."
          )
          Heading("Your references")
          #if CASTLE_PHONE
            SmallNote(
              "Videos and screenshots are measured on this phone. You can pair links with a preset. Save for mornings writes only the style, narrator, length and music choice to the daily folder."
            )
          #else
            SmallNote(
              "Videos and screenshots are measured locally. Castle saves the style. You can send a public YouTube link to Gemini through your Mac or assign a style to any supported link."
            )
          #endif
          Heading("Generation")
          SmallNote(
            "The companion renders original scenes, timed captions and Kokoro narration on the Mac. The optional Codex step chooses shots. A reel shows its director in the transcript."
          )
          if let url = Bundle.main.url(forResource: "replay", withExtension: "LICENSE"),
            let info = try? String(contentsOf: url, encoding: .utf8)
          {
            Heading("Data license")
            Text(info).font(.caption).foregroundStyle(Color.hint).textSelection(.enabled)
          }
        }.padding(20)
      }
    }
  }
}
