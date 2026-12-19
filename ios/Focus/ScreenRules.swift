import DeviceActivity
import FamilyControls
import Foundation
import ManagedSettings

/// A daily schedule owns one store. Never modify other Screen Time rules.
enum ScreenRules {
  static var activity: DeviceActivityName { DeviceActivityName("castle.morning") }
  private static var store: ManagedSettingsStore { ManagedSettingsStore(named: .init("castle.morning")) }
  private static var center: DeviceActivityCenter { DeviceActivityCenter() }

  enum Issue: LocalizedError {
    case unavailable, approval, selection, length, token, empty
    var errorDescription: String? {
      switch self {
      case .unavailable: "Castle can’t access its shared folder. Check the App Group on this build."
      case .approval: "Allow Screen Time access to pause apps. Safari sites can work separately."
      case .selection: "Choose up to 50 apps or categories. Select websites under Safari sites."
      case .length: "Choose a period of at least 15 minutes within the same day."
      case .token: "Choose your apps again. iOS couldn’t refresh the previous selection."
      case .empty: "Select at least one app or Safari site."
      }
    }
  }

  static func decode(_ data: Data?) throws -> FamilyActivitySelection {
    guard let data else { return FamilyActivitySelection() }
    return try JSONDecoder().decode(FamilyActivitySelection.self, from: data)
  }

  static func selectionData(_ selection: FamilyActivitySelection) throws -> Data? {
    guard selection.webDomainTokens.isEmpty, selection.applicationTokens.count <= 50,
      selection.categoryTokens.count <= 50 else { throw Issue.selection }
    if selection.applicationTokens.isEmpty && selection.categoryTokens.isEmpty { return nil }
    return try JSONEncoder().encode(selection)
  }

  static func hasAccess(_ status: AuthorizationStatus) -> Bool {
    status == .approved || status == .approvedWithDataAccess
  }

  static func schedule(_ window: MorningWindow) -> DeviceActivitySchedule {
    let end = window.endMinute
    return DeviceActivitySchedule(
      intervalStart: DateComponents(hour: window.startMinute / 60, minute: window.startMinute % 60),
      intervalEnd: end == 1440 ? DateComponents(hour: 23, minute: 59, second: 59)
        : DateComponents(hour: end / 60, minute: end % 60),
      repeats: true)
  }

  /// Update the iOS schedule before activating the new group state. On failure
  /// restore the previous setup, or clear our own shield if restoration fails.
  @MainActor static func save(_ window: MorningWindow, choices: FocusChoices) throws {
    guard let ledger = FocusLedger.shared else { throw Issue.unavailable }
    guard window.isValid, window.endMinute - window.startMinute >= 15 else { throw Issue.length }
    guard !window.enabled || choices.hasTargets else { throw Issue.empty }
    let previous = try ledger.snapshot()
    let needsApps = window.enabled && choices.selection != nil
    if needsApps {
      guard hasAccess(AuthorizationCenter.shared.authorizationStatus) else { throw Issue.approval }
      guard try selectionData(decode(choices.selection)) != nil else { throw Issue.empty }
      try center.startMonitoring(activity, during: schedule(window))
    }
    do {
      try ledger.configure(window, choices: choices)
      if !needsApps { center.stopMonitoring([activity]) }
      try sync()
    } catch {
      do {
        if previous.window.enabled && previous.choices.selection != nil {
          try center.startMonitoring(activity, during: schedule(previous.window))
        } else {
          center.stopMonitoring([activity])
        }
        try ledger.configure(previous.window, choices: previous.choices)
        try sync()
      } catch {
        try? disable()
      }
      throw error
    }
  }

  static func disable() throws {
    defer {
      center.stopMonitoring([activity])
      store.clearAllSettings()
    }
    guard let ledger = FocusLedger.shared else { throw Issue.unavailable }
    try ledger.disable()
  }

  private static func refreshSelection(_ data: Data) throws -> Data {
    var selection = try decode(data)
    var apps = Array(selection.applicationTokens)
    var groups = Array(selection.categoryTokens)
    if !apps.isEmpty { try ManagedSettingsStore.refresh(&apps) }
    if !groups.isEmpty { try ManagedSettingsStore.refresh(&groups) }
    guard apps.count == selection.applicationTokens.count,
      groups.count == selection.categoryTokens.count else { throw Issue.token }
    selection.applicationTokens = Set(apps)
    selection.categoryTokens = Set(groups)
    guard let encoded = try selectionData(selection) else { throw Issue.token }
    return encoded
  }

  /// Called at interval boundaries, launch, recovery, token expiry and finish.
  /// A delayed interval callback always checks the current clock and watch state.
  static func sync(refresh: Bool = false) throws {
    guard let ledger = FocusLedger.shared else {
      store.clearAllSettings()
      throw Issue.unavailable
    }
    do {
      let store = Self.store
      try ledger.reconcile(refresh: refresh ? refreshSelection : nil) { snapshot in
        guard snapshot.active, !snapshot.refreshFailed, let data = snapshot.choices.selection else {
          store.clearAllSettings()
          return
        }
        let selection = try decode(data)
        let apps = selection.applicationTokens
        let groups = selection.categoryTokens
        store.isActive = true
        store.shield.applications = apps.isEmpty ? nil : apps
        store.shield.applicationCategories = groups.isEmpty ? nil : .specific(groups)
      }
    } catch {
      // A broken shared record must never leave the owner locked out.
      store.clearAllSettings()
      throw error
    }
  }

  /// Permission can be revoked while Castle is suspended. Drop application
  /// choices immediately, but preserve an independently enabled Safari rule.
  @MainActor static func foreground() {
    if AuthorizationCenter.shared.authorizationStatus == .denied { accessRevoked() }
    else { try? sync() }
  }

  @MainActor static func accessRevoked() {
    guard let ledger = FocusLedger.shared else { store.clearAllSettings(); return }
    if let snapshot = try? ledger.snapshot(), snapshot.choices.selection != nil {
      var window = snapshot.window
      var remaining = snapshot.choices
      remaining.selection = nil
      window.enabled = window.enabled && !remaining.sites.isEmpty
      do { try save(window, choices: remaining) } catch { try? disable() }
    } else {
      try? sync()
    }
  }
}
