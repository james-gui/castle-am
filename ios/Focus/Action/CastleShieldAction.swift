import ManagedSettings

final class CastleShieldAction: ShieldActionDelegate {
  private func respond(_ action: ShieldAction) -> ShieldActionResponse {
    guard action == .primaryButtonPressed else { return .close }
    do {
      guard let ledger = FocusLedger.shared,
        try ledger.request(site: nil) != nil
      else {
        try? ScreenRules.sync()
        return .close
      }
      // Public iOS 26.5 response. The app alone starts playback on foreground.
      return .openParentalControlsApp
    } catch {
      try? ScreenRules.sync()
      return .close
    }
  }

  override func handle(action: ShieldAction, for application: ApplicationToken,
                       completionHandler: @escaping (ShieldActionResponse) -> Void) {
    completionHandler(respond(action))
  }

  override func handle(action: ShieldAction, for category: ActivityCategoryToken,
                       completionHandler: @escaping (ShieldActionResponse) -> Void) {
    completionHandler(respond(action))
  }

  override func handle(action: ShieldAction, for webDomain: WebDomainToken,
                       completionHandler: @escaping (ShieldActionResponse) -> Void) {
    completionHandler(respond(action))
  }
}
