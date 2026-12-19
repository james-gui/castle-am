import XCTest

/// Black-box checks on an English iPhone simulator. The site test expects the
/// owner to have enabled Castle AM for news.ycombinator.com in Safari settings.
/// It never writes the app group, redeems a URL directly or grants permission.
@MainActor final class FocusUI: XCTestCase {
  private let castle = XCUIApplication(bundleIdentifier: "com.jamesgui.castleam.focus")
  private let web = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
  private let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")

  private func snap(_ name: String) {
    let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    image.name = name
    image.lifetime = .keepAlways
    add(image)
  }

  private func openFocus() {
    castle.launch()
    let button = castle.buttons["Morning focus"].firstMatch
    XCTAssertTrue(button.waitForExistence(timeout: 12))
    button.tap()
    XCTAssertTrue(castle.buttons["Choose apps"].firstMatch.waitForExistence(timeout: 5))
  }

  func testScreenSetup() throws {
    continueAfterFailure = false
    openFocus()
    let sites = castle.buttons["Safari sites"].firstMatch
    let summary = sites.value as? String
    let appSummary = castle.buttons["Choose apps"].firstMatch.value as? String
    snap("Focus preferences")
    XCTAssertFalse(castle.buttons["Allow skipping"].exists)
    castle.buttons["Custom"].tap()
    XCTAssertTrue(castle.staticTexts["From"].firstMatch.waitForExistence(timeout: 4))
    XCTAssertTrue(castle.staticTexts["Until"].firstMatch.exists)
    castle.buttons["All day"].tap()
    XCTAssertTrue(castle.staticTexts["Resets at midnight"].firstMatch.exists)
    sites.tap()
    for name in ["Instagram", "YouTube", "TikTok", "Reddit", "Hacker News"] {
      XCTAssertTrue(castle.buttons[name].firstMatch.exists)
    }
    let news = castle.buttons["Hacker News"].firstMatch
    let wasSelected = news.isSelected
    if !news.isHittable { castle.swipeUp() }
    news.tap()
    XCTAssertNotEqual(news.isSelected, wasSelected)
    snap("Unsaved site selection")
    castle.buttons["Close"].firstMatch.tap()
    XCTAssertTrue(sites.waitForNonExistence(timeout: 4))
    openFocus()
    XCTAssertEqual(sites.value as? String, summary)
    XCTAssertEqual(castle.buttons["Choose apps"].firstMatch.value as? String, appSummary)
    sites.tap()
    XCTAssertEqual(news.isSelected, wasSelected)
    castle.buttons["Close"].firstMatch.tap()
  }

  /// Explicitly opt in only on a fresh fixture. No account or Screen Time access.
  func testSelectOneSite() throws {
    continueAfterFailure = false
    openFocus()
    let start = castle.buttons["Start focus"].firstMatch
    try XCTSkipUnless(start.exists && !start.isEnabled, "Use a fresh CastleFocus installation.")
    castle.buttons["All day"].tap()
    castle.buttons["Safari sites"].tap()
    let news = castle.buttons["Hacker News"].firstMatch
    if !news.isHittable { castle.swipeUp() }
    news.tap()
    XCTAssertTrue(start.isEnabled)
    XCTAssertTrue(news.isSelected)
    snap("Hacker News selected")
    start.tap()
    XCTAssertTrue(start.waitForNonExistence(timeout: 5))
    openFocus()
    XCTAssertTrue(castle.buttons["Save changes"].exists)
    XCTAssertTrue(castle.buttons["All day"].isSelected)
    XCTAssertTrue(castle.buttons["Safari extension settings"].exists)
    castle.buttons["Safari sites"].tap()
    XCTAssertTrue(news.isSelected)
    XCTAssertFalse(castle.buttons["Instagram"].firstMatch.isSelected)
    snap("One saved site")
  }

  private func openSafariFromHome() {
    XCUIDevice.shared.press(.home)
    let icon = home.icons["Safari"].firstMatch
    XCTAssertTrue(icon.waitForExistence(timeout: 6))
    icon.tap()
    XCTAssertTrue(web.wait(for: .runningForeground, timeout: 8))
  }

  private func enterCastle(_ action: String, returningTo destination: String = "Hacker News") {
    let link = web.links[action].firstMatch
    XCTAssertTrue(link.waitForExistence(timeout: 8), "Check the selected site, Safari permission and unfinished day.")
    XCTAssertTrue(link.isHittable)
    snap(action)
    link.tap()
    // Safari can remember its confirmation decision. Leave other alerts alone.
    let open = web.buttons["Open"].firstMatch
    if open.waitForExistence(timeout: 3), open.isHittable, castle.state != .runningForeground {
      snap("Safari confirmation for " + action)
      open.tap()
    }
    XCTAssertTrue(castle.wait(for: .runningForeground, timeout: 10))
    XCTAssertTrue(castle.buttons["Leave early"].firstMatch.waitForExistence(timeout: 15))
    XCTAssertTrue(castle.staticTexts["Then " + destination].waitForExistence(timeout: 10))
    XCTAssertFalse(castle.sliders.firstMatch.exists)
    XCTAssertFalse(castle.buttons["Skip today"].exists)
    XCTAssertFalse(castle.buttons["Next reel"].exists)
  }

  private var progress: XCUIElement {
    castle.progressIndicators["Morning reel progress"].firstMatch
  }

  private func elapsed() throws -> Int {
    let value = try XCTUnwrap(progress.value as? String)
    let clock = try XCTUnwrap(value.split(separator: " ").first)
    let parts = clock.split(separator: ":").compactMap { Int($0) }
    XCTAssertEqual(parts.count, 2)
    return try XCTUnwrap(parts.first) * 60 + (try XCTUnwrap(parts.last))
  }

  /// A deliberate watch from Portfolio should release the selected site too.
  func testPortfolioWatch() throws {
    continueAfterFailure = false
    castle.launch()
    let featured = castle.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Watch morning reel.'")).firstMatch
    XCTAssertTrue(featured.waitForExistence(timeout: 10), "Start an active window on an unwatched day first.")
    snap("Unwatched morning on Portfolio")
    featured.tap()
    XCTAssertTrue(castle.staticTexts["Morning reel"].firstMatch.waitForExistence(timeout: 10))
    XCTAssertFalse(castle.sliders.firstMatch.exists)
    let deadline = Date().addingTimeInterval(10)
    while try elapsed() < 3, Date() < deadline {
      RunLoop.current.run(until: Date().addingTimeInterval(0.25))
    }
    let before = try elapsed()
    XCTAssertGreaterThanOrEqual(before, 3)
    castle.buttons["Leave early"].firstMatch.tap()
    castle.buttons["Finish later"].firstMatch.tap()
    let pending = castle.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Resume morning reel.'")).firstMatch
    XCTAssertTrue(pending.waitForExistence(timeout: 6))
    snap("Resume on Portfolio")
    castle.terminate()
    castle.launch()
    XCTAssertTrue(pending.waitForExistence(timeout: 10))
    pending.tap()
    XCTAssertTrue(progress.waitForExistence(timeout: 8))
    let after = try elapsed()
    XCTAssertGreaterThanOrEqual(after, before - 1)
    XCTAssertLessThanOrEqual(after, before + 4)
    XCTAssertTrue(castle.staticTexts["You’re caught up"].waitForExistence(timeout: 90))
    XCTAssertFalse(castle.buttons["Stay in Castle"].exists)
    XCTAssertEqual(castle.state, .runningForeground)
    snap("Finished inside Castle")
    castle.buttons["Close"].firstMatch.tap()
    let ordinary = castle.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Play brief.'")).firstMatch
    XCTAssertTrue(ordinary.waitForExistence(timeout: 6))
    XCTAssertFalse(featured.exists)
    XCTAssertFalse(pending.exists)
    snap("Portfolio after watching")
    web.open(try XCTUnwrap(URL(string: "https://news.ycombinator.com/")))
    XCTAssertTrue(web.links["Hacker News"].firstMatch.waitForExistence(timeout: 15))
    XCTAssertFalse(web.links["Watch brief"].waitForExistence(timeout: 2))
    XCTAssertFalse(web.links["Resume brief"].exists)
    snap("No second watch in Safari")
  }

  /// Start with a visible, already loaded instagram.com/reels/ tab in Safari.
  /// This optional test uses Home without visiting the player's exit sheet.
  func testInstagramWebRoundTrip() throws {
    continueAfterFailure = false
    let address = web.textFields["TabBarItemTitle"].firstMatch
    let domain = web.staticTexts["Paused in Safari · www.instagram.com"].firstMatch
    XCTAssertEqual(web.state, .runningForeground)
    XCTAssertTrue(domain.waitForExistence(timeout: 10), "Allow Instagram for Castle AM and open the Reels tab in Safari.")
    XCTAssertTrue(web.links["Watch brief"].firstMatch.waitForExistence(timeout: 8))
    castle.terminate()
    openSafariFromHome()
    enterCastle("Watch brief", returningTo: "Instagram")
    XCTAssertTrue(progress.waitForExistence(timeout: 6))
    XCTAssertLessThanOrEqual(try elapsed(), 3)
    let deadline = Date().addingTimeInterval(10)
    while try elapsed() < 5, Date() < deadline {
      XCTAssertEqual(castle.state, .runningForeground)
      RunLoop.current.run(until: Date().addingTimeInterval(0.25))
    }
    let before = try elapsed()
    XCTAssertGreaterThanOrEqual(before, 5)
    snap("Reel before Home")
    openSafariFromHome()
    XCTAssertTrue(domain.waitForExistence(timeout: 5))
    enterCastle("Resume brief", returningTo: "Instagram")
    let after = try elapsed()
    XCTAssertGreaterThanOrEqual(after, before - 1)
    XCTAssertLessThanOrEqual(after, before + 4)
    snap("Resumed from Instagram in Safari")
    XCTAssertTrue(castle.buttons["Stay in Castle"].firstMatch.waitForExistence(timeout: 90))
    XCTAssertTrue(castle.staticTexts["You’re caught up"].exists)
    let back = castle.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Back to Instagram'")).firstMatch
    XCTAssertTrue(back.exists)
    snap("Returning to Instagram")
    XCTAssertTrue(web.wait(for: .runningForeground, timeout: 10))
    XCTAssertTrue(address.waitForExistence(timeout: 10))
    XCTAssertTrue((address.value as? String)?.contains("instagram.com") == true)
    // Wait for a loaded page, not just an address bar during a navigation.
    XCTAssertTrue(web.buttons["ReloadButton"].firstMatch.waitForExistence(timeout: 75))
    XCTAssertTrue(web.webViews.firstMatch.waitForExistence(timeout: 8))
    XCTAssertFalse(web.links["Watch brief"].waitForExistence(timeout: 2))
    XCTAssertFalse(web.links["Resume brief"].exists)
    XCTAssertFalse(domain.exists)
    snap("Instagram web after the reel")
  }

  /// A real Safari icon, a cold app launch, an early exit, and a warm resume.
  /// The app alone returns to Safari after the movie. Do not tap Back in this test.
  func testSafariRoundTrip() throws {
    continueAfterFailure = false
    let news = try XCTUnwrap(URL(string: "https://news.ycombinator.com/"))
    web.open(try XCTUnwrap(URL(string: "https://www.apple.com/")))
    let address = web.textFields["TabBarItemTitle"].firstMatch
    XCTAssertTrue(address.waitForExistence(timeout: 10))
    XCTAssertTrue(web.webViews.firstMatch.waitForExistence(timeout: 12))
    XCTAssertTrue(web.links.firstMatch.waitForExistence(timeout: 12))
    XCTAssertTrue((address.value as? String)?.contains("apple.com") == true)
    XCTAssertFalse(web.links["Watch brief"].exists)
    snap("Unselected site")
    web.open(news)
    XCTAssertTrue(web.links["Watch brief"].firstMatch.waitForExistence(timeout: 12))
    castle.terminate()
    openSafariFromHome()
    enterCastle("Watch brief")
    XCTAssertTrue(progress.waitForExistence(timeout: 6))
    let began = try elapsed()
    XCTAssertLessThanOrEqual(began, 3)
    let advanced = Date().addingTimeInterval(10)
    while try elapsed() < 5, Date() < advanced {
      XCTAssertEqual(castle.state, .runningForeground)
      RunLoop.current.run(until: Date().addingTimeInterval(0.25))
    }
    let before = try elapsed()
    XCTAssertGreaterThanOrEqual(before, 5)
    snap("Player before interruption")
    castle.buttons["Leave early"].tap()
    let later = castle.buttons["Finish later"].firstMatch
    XCTAssertTrue(later.waitForExistence(timeout: 5))
    XCTAssertFalse(castle.buttons["Skip today"].exists)
    snap("Finish later")
    later.tap()
    XCTAssertTrue(castle.buttons["Morning focus"].firstMatch.waitForExistence(timeout: 5))
    openSafariFromHome()
    enterCastle("Resume brief")
    let after = try elapsed()
    XCTAssertGreaterThanOrEqual(after, before - 1)
    XCTAssertLessThanOrEqual(after, before + 5)
    snap("Resumed progress")
    let stay = castle.buttons["Stay in Castle"].firstMatch
    XCTAssertTrue(stay.waitForExistence(timeout: 90))
    XCTAssertTrue(castle.staticTexts["You’re caught up"].exists)
    XCTAssertTrue(castle.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Back to Hacker News'")).firstMatch.exists)
    snap("Finished and returning")
    XCTAssertTrue(web.wait(for: .runningForeground, timeout: 10))
    let feed = web.links["Hacker News"].firstMatch
    XCTAssertTrue(feed.waitForExistence(timeout: 12))
    XCTAssertFalse(web.links["Resume brief"].exists)
    snap("Safari returned automatically")
    web.buttons["ReloadButton"].firstMatch.tap()
    XCTAssertTrue(feed.waitForExistence(timeout: 12))
    // A native check runs asynchronously as Safari reopens the existing tab.
    openSafariFromHome()
    XCTAssertTrue(feed.waitForExistence(timeout: 10))
    XCTAssertFalse(web.links["Watch brief"].waitForExistence(timeout: 2))
    XCTAssertFalse(web.links["Resume brief"].exists)
    snap("Same-day reload and reopen")
  }
}
