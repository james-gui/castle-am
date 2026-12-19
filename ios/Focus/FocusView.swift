#if CASTLE_PAIRED && !targetEnvironment(simulator)
#error("Mac pairing is available only in Simulator. Leave CASTLE_FOCUS_MODE at its default on iPhone.")
#endif

import FamilyControls
import SafariServices
import SwiftUI

/// The saved rule stays active while the owner edits a draft. Only an explicit
/// save changes the shared schedule or what gets paused.
struct MorningRedirectSettings: View {
  private enum Period: String, CaseIterable {
    case morning = "Morning", day = "All day", custom = "Custom"
  }

  @EnvironmentObject private var library: Library
  @Environment(\.dismiss) private var dismiss
  @Environment(\.scenePhase) private var phase
  @ObservedObject private var authorization = AuthorizationCenter.shared
  @State private var selection = FamilyActivitySelection()
  @State private var sites = Set<FocusSite>()
  @State private var picking = false
  @State private var showSites = false
  @State private var period = Period.morning
  @State private var custom = MorningWindow()
  @State private var saved: FocusLedger.Snapshot?
  @State private var busy = false
  @State private var message: String?
  @State private var destination: ReturnApp = .previous
  @State private var automatic = true
  @State private var extensionEnabled: Bool?

  private var hasApps: Bool {
    !selection.applicationTokens.isEmpty || !selection.categoryTokens.isEmpty
  }

  private var summary: String {
    let count = selection.applicationTokens.count
    let groups = selection.categoryTokens.count
    var names = [String]()
    if count > 0 { names.append(String(count) + (count == 1 ? " app" : " apps")) }
    if groups > 0 { names.append(String(groups) + (groups == 1 ? " category" : " categories")) }
    return names.joined(separator: " + ")
  }

  private var window: MorningWindow {
    switch period {
    case .day: MorningWindow(enabled: true, startMinute: 0, endMinute: 1440)
    case .morning: MorningWindow(enabled: true)
    case .custom: MorningWindow(enabled: true, startMinute: custom.startMinute, endMinute: custom.endMinute)
    }
  }

  private var enabled: Bool { saved?.window.enabled == true }

  private var status: String {
    guard let saved, enabled else { return "Off" }
    switch saved.status {
    case .consumed: return "Done today"
    case .skipped: return "Skipped today"
    case .unfinished: return "In progress"
    default: return saved.active ? "On now" : "Scheduled"
    }
  }

  var body: some View {
    VStack(spacing: 0) {
      SheetTop(MorningVisit.preferenceTitle)
      ScrollView {
        VStack(alignment: .leading, spacing: 20) {
          HStack {
            Heading("Watch before scrolling")
            Spacer(minLength: 3)
            Text(status).font(.footnote.weight(.semibold))
              .foregroundStyle(enabled ? Color.mintGreen : Color.labelSoft)
          }
          Text("Pause your picks until you finish one portfolio reel. Leave early and you’ll resume at the same spot.")
            .font(.subheadline).foregroundStyle(Color.labelSoft).lineSpacing(3).padding(.top, -12)
          targets
          schedule
          if hasApps || !sites.isEmpty { returnOptions }
          if enabled {
            Button {
              watch()
            } label: {
              Label(saved?.active == true ? saved?.resume == true ? "Resume brief" : "Watch brief" : "Preview brief",
                    systemImage: "play.fill")
            }.buttonStyle(ActionStyle(filled: false))
          }
          if enabled || (saved == nil && message != nil) {
            Button("Turn off focus", role: .destructive, action: disable)
              .frame(maxWidth: .infinity, minHeight: 44).tint(.loss)
          }
        }.padding(.horizontal, 20).padding(.vertical, 16)
      }
      Hairline()
      Button(enabled ? "Save changes" : "Start focus") { save() }
        .buttonStyle(ActionStyle())
        .disabled(busy || (!hasApps && sites.isEmpty))
        .opacity(busy || (!hasApps && sites.isEmpty) ? 0.45 : 1)
        .padding(.horizontal, 20).padding(.vertical, 12)
    }
    .onAppear(perform: load)
    .onChange(of: phase) { _, value in
      if value == .active { refreshStatus() }
    }
    .familyActivityPicker(
      title: "Choose apps",
      headerText: "Choose individual apps or categories. Pick websites under Safari sites in Castle.",
      isPresented: $picking, selection: $selection)
    .alert("Morning focus", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
      Button("OK") { message = nil }
    } message: { Text(message ?? "") }
  }

  private func pickerRow(_ label: String, _ symbol: String, value: String, expanded: Bool = false,
                         select: @escaping () -> Void) -> some View {
    Button(action: select) {
      HStack(spacing: 12) {
        Image(systemName: symbol).frame(width: 22).foregroundStyle(Color.mintGreen)
        Text(label).font(.system(size: 16, weight: .medium))
        Spacer(minLength: 3)
        if !value.isEmpty {
          Text(value).font(.subheadline).foregroundStyle(Color.labelSoft)
            .multilineTextAlignment(.trailing)
        }
        Image(systemName: expanded ? "chevron.up" : "chevron.right")
          .font(.footnote.weight(.medium)).foregroundStyle(Color.hint)
      }.frame(minHeight: 55).contentShape(Rectangle())
    }.buttonStyle(SoftPress()).accessibilityLabel(label).accessibilityValue(value)
  }

  private var targets: some View {
    VStack(alignment: .leading, spacing: 10) {
      VStack(alignment: .leading, spacing: 0) {
        pickerRow("Choose apps", "square.grid.2x2", value: hasApps ? summary : "Screen Time") {
          chooseApps()
        }.disabled(busy)
        if hasApps || !selection.webDomainTokens.isEmpty {
          HStack(spacing: 6) {
            ForEach(Array(selection.applicationTokens.prefix(5)), id: \.self) { token in
              Label(token).labelStyle(.iconOnly)
            }
            Spacer()
            Button("Clear apps") { selection = FamilyActivitySelection() }
              .font(.subheadline).foregroundStyle(Color.labelSoft).frame(minHeight: 42)
          }.padding(.bottom, 6)
        }
        Hairline()
        pickerRow("Safari sites", "safari", value: sites.isEmpty ? "Choose" : "\(sites.count) selected",
                  expanded: showSites) {
          showSites.toggle()
        }
        if showSites {
          ForEach(FocusSite.allCases) { site in
            Hairline()
            Button {
              if sites.contains(site) { sites.remove(site) } else { sites.insert(site) }
            } label: {
              HStack {
                Text(site.name).font(.body)
                Spacer()
                Image(systemName: sites.contains(site) ? "checkmark.circle.fill" : "circle")
                  .foregroundStyle(sites.contains(site) ? Color.mintGreen : Color.hint)
                  .font(.title3)
              }.frame(minHeight: 48).contentShape(Rectangle())
            }.buttonStyle(SoftPress()).accessibilityLabel(site.name)
              .accessibilityAddTraits(sites.contains(site) ? .isSelected : [])
          }
        }
      }.padding(.horizontal, 16).tile(17)
      if saved?.refreshFailed == true {
        SmallNote("Your app selection expired. Choose your apps again to restore Screen Time.")
      }
      if !sites.isEmpty {
        SmallNote(extensionEnabled == true
          ? "Extension on. In Safari, allow Castle AM to run on the sites you picked."
          : "Enable Castle AM in Safari and allow access to the sites you picked.")
        Button {
          openSafariSettings()
        } label: {
          Label("Safari extension settings", systemImage: "arrow.up.forward.square")
            .font(.subheadline.weight(.semibold)).frame(minHeight: 40)
        }.foregroundStyle(Color.mintGreen)
      } else {
        SmallNote("App limits use Apple Screen Time. Safari sites use the Castle AM extension.")
      }
    }
  }
private var schedule: some View {
    VStack(alignment: .leading, spacing: 10) {
      Heading("When")
      VStack(spacing: 0) {
        Picker("Time window", selection: $period) {
          ForEach(Period.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }.pickerStyle(.segmented).padding(.vertical, 14)
        if period == .custom {
          DatePicker("From", selection: time(\.startMinute), displayedComponents: .hourAndMinute)
            .padding(.bottom, 12)
          DatePicker("Until", selection: time(\.endMinute), displayedComponents: .hourAndMinute)
            .padding(.bottom, 14)
        } else {
          HStack {
            Text(period == .day ? "Resets at midnight" : timeText(300) + " – " + timeText(720))
              .foregroundStyle(Color.labelSoft)
            Spacer()
            Text("Local time").foregroundStyle(Color.hint)
          }.font(.subheadline).padding(.bottom, 14)
        }
      }.padding(.horizontal, 16).tile(17)
    }
  }

  private var returnOptions: some View {
    VStack(alignment: .leading, spacing: 10) {
      Heading("After the reel")
      VStack(spacing: 0) {
        if hasApps {
          HStack {
            Text("Return to")
            Spacer()
            Picker("Return to", selection: $destination) {
              ForEach(ReturnApp.selectable) { app in Text(app.label).tag(app) }
            }.labelsHidden().tint(.mintGreen)
          }.frame(minHeight: 55)
          if destination != .previous || !sites.isEmpty { Hairline() }
        }
        if destination != .previous || !sites.isEmpty {
          Toggle("Return automatically", isOn: $automatic)
            .tint(.mintGreen).padding(.vertical, 14)
        }
      }.padding(.horizontal, 16).tile(17)
      if hasApps {
        SmallNote("Screen Time keeps app names private. Choose a fixed app to open after the reel, or switch back yourself.")
      }
      if !sites.isEmpty {
        SmallNote("Safari visits return to the site’s home page. Castle never saves the page you were reading.")
      }
    }
  }

  private func date(_ minutes: Int) -> Date {
    let calendar = Calendar(identifier: .gregorian)
    let base = calendar.date(from: DateComponents(year: 2025, month: 1, day: 15)) ?? Date()
    return calendar.date(byAdding: .minute, value: minutes, to: base) ?? base
  }

  private func timeText(_ minutes: Int) -> String {
    date(minutes).formatted(date: .omitted, time: .shortened)
  }

  private func time(_ key: WritableKeyPath<MorningWindow, Int>) -> Binding<Date> {
    Binding(get: { date(custom[keyPath: key]) }, set: { value in
      let parts = Calendar.current.dateComponents([.hour, .minute], from: value)
      custom[keyPath: key] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    })
  }

  private func chooseApps() {
    guard !busy else { return }
    busy = true
    Task { @MainActor in
      defer { busy = false }
      do {
        if !ScreenRules.hasAccess(authorization.authorizationStatus) {
          try await authorization.requestAuthorization(for: .individual)
        }
        guard ScreenRules.hasAccess(authorization.authorizationStatus) else { throw ScreenRules.Issue.approval }
        picking = true
      } catch {
        message = "App limits need Screen Time access. Check Settings → Screen Time, or choose Safari sites separately.\n\n" + error.localizedDescription
      }
    }
  }

  private var extensionID: String? { Bundle.main.bundleIdentifier.map { $0 + ".safari" } }

  private func openSafariSettings() {
    guard let extensionID else { return }
    Task {
      do { try await SFSafariSettings.openExtensionsSettings(forIdentifiers: [extensionID]) }
      catch { message = "Open Settings → Apps → Safari → Extensions → Castle AM." }
    }
  }

  private func refreshStatus() {
    saved = try? FocusLedger.shared?.snapshot()
    if let extensionID {
      Task { @MainActor in
        extensionEnabled = try? await SFSafariExtensionManager.stateOfExtension(withIdentifier: extensionID).isEnabled
      }
    }
  }

  private func load() {
    refreshStatus()
    guard let saved else {
      message = ScreenRules.Issue.unavailable.localizedDescription
      return
    }
    sites = saved.choices.sites
    do { selection = try ScreenRules.decode(saved.choices.selection) }
    catch { message = ScreenRules.Issue.token.localizedDescription }
    if saved.window.startMinute == 0 && saved.window.endMinute == 1440 { period = .day }
    else if saved.window.startMinute != 300 || saved.window.endMinute != 720 {
      period = .custom
      custom = saved.window
    }
    let defaults = UserDefaults.standard
    if let raw = defaults.string(forKey: MorningVisit.returnKey),
      let value = ReturnApp(rawValue: raw), ReturnApp.selectable.contains(value) {
      destination = value
    }
    automatic = defaults.object(forKey: MorningVisit.autoKey) as? Bool ?? true
  }

  private func save() {
    guard !busy else { return }
    busy = true
    Task { @MainActor in
      defer { busy = false }
      do {
        let data = try ScreenRules.selectionData(selection)
        if data != nil, !ScreenRules.hasAccess(authorization.authorizationStatus) {
          try await authorization.requestAuthorization(for: .individual)
        }
        try ScreenRules.save(window, choices: FocusChoices(selection: data, sites: sites))
        UserDefaults.standard.set(destination.rawValue, forKey: MorningVisit.returnKey)
        UserDefaults.standard.set(automatic, forKey: MorningVisit.autoKey)
        dismiss()
        library.announce(!sites.isEmpty && extensionEnabled == false
          ? "Saved. Enable Castle AM in Safari to pause your sites."
          : "Morning focus saved")
      } catch { message = error.localizedDescription }
    }
  }

  private func disable() {
    do {
      try ScreenRules.disable()
      dismiss()
      library.announce("Morning focus is off")
    } catch { message = error.localizedDescription }
  }

  private func watch() {
    do {
      let entry = try FocusLedger.shared?.startHere()
      let visit = MorningVisit(destination: .previous, preview: entry == nil, pass: entry?.pass, inApp: true)
      dismiss()
      Task { await library.beginVisit(visit) }
    } catch { message = error.localizedDescription }
  }
}
