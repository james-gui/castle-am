import AppIntents
import Foundation

/// This is the action to put in Shortcuts' App → Is Opened trigger. Keeping
/// it in the background is what makes the second app launch a true no-op.
struct MorningCheckIntent: AppIntent {
  static let title: LocalizedStringResource = "Check morning brief"
  static let description = IntentDescription(
    "Play or resume this morning’s reel. Once you finish, later opens stay in the selected app."
  )
  static let openAppWhenRun = false
  #if compiler(>=6.2)
    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { .background }
  #endif
  @Parameter(
    title: "App name",
    description:
      "Optional. Use the name from Get Current App, or leave blank to use Castle’s return setting."
  )
  var appName: String?

  func perform() async throws -> some IntentResult & OpensIntent {
    guard let token = try? MorningGate.device.claim() else { return .result() }
    let fallback =
      UserDefaults.standard.string(forKey: MorningVisit.returnKey)
      .flatMap(ReturnApp.init(rawValue:)) ?? .previous
    let app = ReturnApp.resolve(appName, fallback: fallback)
    let next = OpenMorningReelIntent(token: token, app: app)
    if #available(iOS 18.2, *) {
      return .result(opensIntent: next)
    } else {
      try await requestToContinueInForeground()
      _ = try await next.perform()
      return .result()
    }
  }
}

@available(iOS, deprecated: 26.0)
extension MorningCheckIntent: ForegroundContinuableIntent {}

/// The foreground piece cannot be chosen separately in Shortcuts. A token
/// expires after two minutes and is invalidated by a skip or a changed window.
struct OpenMorningReelIntent: AppIntent {
  static let title: LocalizedStringResource = "Open morning reel"
  static let openAppWhenRun = true
  static let isDiscoverable = false
  #if compiler(>=6.2)
    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { .foreground(.immediate) }
  #endif
  @Parameter(title: "Morning pass") var token: String?
  @Parameter(title: "Return app") var app: String?
  init() {}
  init(token: String, app: ReturnApp) {
    self.token = token
    self.app = app.rawValue
  }

  @MainActor func perform() async throws -> some IntentResult {
    guard let token, let pass = try? MorningGate.device.start(token) else { return .result() }
    let visit = MorningVisit(
      destination: app.flatMap(ReturnApp.init(rawValue:)) ?? .previous,
      autoReturn: UserDefaults.standard.object(forKey: MorningVisit.autoKey) as? Bool ?? true,
      pass: pass)
    CastleLaunch.shared.pending = .morning(visit)
    return .result()
  }
}
