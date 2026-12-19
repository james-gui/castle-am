import Foundation
import UserNotifications

#if canImport(UIKit)
  import UIKit
#endif

enum Companion {
  struct State: Decodable {
    let personal: Market?
    let settings: Options
    let episodes: [Episode]
    let job: Job?
    let morningJob: Job?
    let refreshing: Bool
    let issue: String
  }
  struct Reply: Decodable { let ok: Bool }
  struct Status: Decodable { let job: Job? }
  struct Failure: LocalizedError, Decodable {
    var error: String
    var code: String
    var errorDescription: String? { error }
  }
  static let directory = URL.applicationSupportDirectory.appending(
    path: "Castle", directoryHint: .isDirectory)
  static let tokenFile = directory.appending(path: "token")
  #if CASTLE_PHONE
    static let offline =
      "Open Market data to import a brief from your Mac. Saved briefs play offline."
    static let previewNote =
      "Preview the built-in styles here. Make custom reels on Mac, then import your chosen brief."
  #elseif CASTLE_PAIRED && targetEnvironment(simulator)
    static let offline =
      "Open Run Focus.command on your Mac to reconnect. Saved reels still play offline."
    static let previewNote =
      "To make a new reel, open Run Focus.command on your Mac."
  #elseif targetEnvironment(simulator)
    static let offline =
      "Open Run Castle.command on your Mac to reconnect. Saved reels still play offline."
    static let previewNote =
      "Watch the included style sample. To make your own reel, open Run Castle.command on your Mac."
  #else
    static let offline =
      "This device plays saved replays. New reels and market updates require the paired iPhone simulator on a Mac."
    static let previewNote =
      "This device plays the included style sample. Create custom reels in the paired simulator on a Mac."
  #endif
  static let session: URLSession = {
    let cfg = URLSessionConfiguration.ephemeral
    cfg.httpAdditionalHeaders = ["Accept": "application/json"]
    cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
    cfg.httpShouldSetCookies = false
    cfg.httpMaximumConnectionsPerHost = 4
    return URLSession(configuration: cfg)
  }()
  static func request(_ route: String, body: Data? = nil, timeout: Double = 6) throws -> URLRequest
  {
    #if targetEnvironment(simulator) && !CASTLE_PHONE
      guard
        let token = try? String(contentsOf: tokenFile, encoding: .utf8).trimmingCharacters(
          in: .whitespacesAndNewlines),
        token.wholeMatch(of: #/[0-9a-fA-F]{64}/#) != nil,
        let url = URL(string: "http://127.0.0.1:58271/" + route)
      else {
        throw Failure(error: offline, code: "offline")
      }
      var req = URLRequest(url: url, timeoutInterval: timeout)
      req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
      if let body {
        req.httpMethod = "POST"
        req.httpBody = body
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
      }
      return req
    #else
      throw Failure(
        error: offline,
        code: "offline")
    #endif
  }
  static func get<T: Decodable>(_ path: String, body: Data? = nil, timeout: Double = 6) async throws
    -> T
  {
    let (data, response) = try await session.data(for: request(path, body: body, timeout: timeout))
    guard let r = response as? HTTPURLResponse, (200..<300).contains(r.statusCode) else {
      throw (try? JSONDecoder().decode(Failure.self, from: data))
        ?? Failure(error: "Castle couldn't complete this request.", code: "request")
    }
    return try JSONDecoder().decode(T.self, from: data)
  }
  static func post<T: Encodable>(_ path: String, _ obj: T) async throws {
    let reply: Reply = try await get(path, body: JSONEncoder().encode(obj))
    guard reply.ok else {
      throw Failure(
        error: "The Mac couldn’t confirm that change. Please try again.", code: "unconfirmed")
    }
  }
  static func download(_ item: Episode, video: Bool) async throws -> URL {
    let name = video ? "film.mp4" : "cover.jpg"
    let url = video ? item.video : item.image
    if FileManager.default.fileExists(atPath: url.path) { return url }
    guard item.id.wholeMatch(of: #/[a-zA-Z0-9_-]{1,64}/#) != nil, item.bundledFolder == nil else {
      throw URLError(.badURL)
    }
    let (file, response) = try await session.download(
      for: request("file/" + item.id + "/" + name, timeout: 50))
    guard let http = response as? HTTPURLResponse, http.statusCode == 200,
      (try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) > 1024
    else {
      throw Failure(
        error: "The saved reel is missing. Open Reels to make a new one.", code: "missing")
    }
    try FileManager.default.createDirectory(at: item.localFolder, withIntermediateDirectories: true)
    do { try FileManager.default.moveItem(at: file, to: url) } catch {
      if !FileManager.default.fileExists(atPath: url.path) { throw error }
    }
    return url
  }
  static func message(_ error: Error) -> String {
    if let e = error as? Failure { return e.error }
    if error is DecodingError {
      return "Check that the Mac companion and app are the same version."
    }
    if (error as? URLError)?.code == .timedOut {
      return "The Mac took too long to respond. Please try again."
    }
    return offline
  }
}

#if canImport(UIKit)
  final class Notifications: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    static let action = Notification.Name("OpenBriefing")
    static var deferred: DeliveryRequest?
    func application(
      _ application: UIApplication,
      didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
      UNUserNotificationCenter.current().delegate = self
      return true
    }
    func userNotificationCenter(
      _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
      [.banner, .list, .sound]
    }
    func userNotificationCenter(
      _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
      guard response.actionIdentifier == UNNotificationDefaultActionIdentifier else { return }
      let notification = response.notification
      let request: DeliveryRequest
      switch notification.request.identifier {
      case "castle.test": request = .preview
      case "castle.daily": request = .morning(DeliveryRequest.localDay(notification.date))
      default: return
      }
      await MainActor.run {
        Self.deferred = request
        NotificationCenter.default.post(name: Self.action, object: nil)
      }
    }

    // Reading permission and pending requests never presents a system prompt.
    static func reminderIssue(for options: Options) async -> String? {
      guard options.enabled else { return nil }
      let center = UNUserNotificationCenter.current()
      let permission = await center.notificationSettings().authorizationStatus
      if permission == .denied {
        return "Reminders are blocked in iOS Settings. The Mac can still make morning reels."
      }
      let pending = await center.pendingNotificationRequests()
      let daily = pending.first { $0.identifier == "castle.daily" }
      guard permission != .notDetermined,
        let trigger = daily?.trigger as? UNCalendarNotificationTrigger, trigger.repeats,
        trigger.dateComponents.hour == options.minute / 60,
        trigger.dateComponents.minute == options.minute % 60
      else {
        return "Save your morning schedule again to set the reminder on this iPhone."
      }
      return nil
    }
    static func schedule(_ options: Options, test: Bool = false) async throws {
      let center = UNUserNotificationCenter.current()
      let identifier = test ? "castle.test" : "castle.daily"
      if !options.enabled && !test {
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        return
      }
      let allowed = try await center.requestAuthorization(options: [.alert, .sound])
      guard allowed else {
        throw Companion.Failure(
          error:
            "Notifications are off for Castle AM. Allow them in iOS Settings to receive the morning reminder.",
          code: "denied")
      }
      let content = UNMutableNotificationContent()
      content.title = test ? "Castle AM · Preview" : "Good morning"
      content.body = "Open your portfolio briefing and see what moved."
      content.sound = .default
      let trigger: UNNotificationTrigger
      if test {
        trigger = UNTimeIntervalNotificationTrigger(timeInterval: 6, repeats: false)
      } else {
        trigger = UNCalendarNotificationTrigger(
          dateMatching: .init(hour: options.minute / 60, minute: options.minute % 60), repeats: true
        )
      }
      try await center.add(.init(identifier: identifier, content: content, trigger: trigger))
    }
  }
#endif
