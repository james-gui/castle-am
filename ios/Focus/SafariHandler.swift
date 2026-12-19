import SafariServices

/// An inactive or unavailable gate is transparent. No page text, URL path,
/// portfolio information or app tokens are exchanged with the browser.
final class SafariHandler: NSObject, NSExtensionRequestHandling {
  func beginRequest(with context: NSExtensionContext) {
    var reply: [String: Any] = ["active": false]
    defer {
      let result = NSExtensionItem()
      result.userInfo = [SFExtensionMessageKey: reply]
      context.completeRequest(returningItems: [result])
    }
    guard let item = context.inputItems.first as? NSExtensionItem,
      let message = item.userInfo?[SFExtensionMessageKey] as? [String: String],
      message.count == 2, message["kind"] == "check", let host = message["host"],
      let site = FocusSite(host: host), let ledger = FocusLedger.shared,
      let check = try? ledger.request(site: site)
    else { return }
    reply = ["active": true, "resume": check.resume, "url": check.ticket.link]
  }
}
