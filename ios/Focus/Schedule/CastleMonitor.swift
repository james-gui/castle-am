import DeviceActivity

final class CastleMonitor: DeviceActivityMonitor {
  override func intervalDidStart(for activity: DeviceActivityName) {
    super.intervalDidStart(for: activity)
    if activity == ScreenRules.activity { try? ScreenRules.sync() }
  }

  override func intervalDidEnd(for activity: DeviceActivityName) {
    super.intervalDidEnd(for: activity)
    if activity == ScreenRules.activity { try? ScreenRules.sync() }
  }
}
