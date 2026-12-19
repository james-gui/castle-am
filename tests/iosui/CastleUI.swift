import XCTest

/// Black-box checks on a disposable, unpaired iPhone simulator. Use exactly two
/// permitted movies with distinct visual styles in Photos. No test hooks in Castle.
@MainActor class StudioCase: XCTestCase {
  #if CASTLE_FOCUS_UI
    let app = XCUIApplication(bundleIdentifier: "com.jamesgui.castleam.focus")
    private let studio = "Morning style"
  #else
    let app = XCUIApplication(bundleIdentifier: "com.jamesgui.castleam")
    private let studio = "New reel"
  #endif

  func snap(_ name: String) {
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  func launchStudio() {
    app.launch()
    XCTAssertTrue(app.buttons["Reels"].waitForExistence(timeout: 12))
    app.buttons["Reels"].tap()
    app.buttons[studio].tap()
    XCTAssertTrue(app.buttons["Add a reference"].waitForExistence(timeout: 5))
  }

  func locateFixture(_ item: XCUIElement) {
    let browse = app.buttons["Browse"]
    XCTAssertTrue(browse.waitForExistence(timeout: 10))
    if !browse.isSelected { browse.tap() }
    // A prior run can leave Files in a stale export folder. The actions menu
    // names the actual folder. Back can lead to either the root or Locations.
    if !item.waitForExistence(timeout: 2) {
      if app.buttons["CastleUITestDaily, Actions Menu"].exists {
        app.buttons["DOC.navBarButton.backInHistory"].tap()
      }
      let local = app.cells["DOC.sidebar.item.On My iPhone"]
      if local.waitForExistence(timeout: 3) { local.tap() }
      XCTAssertTrue(
        item.waitForExistence(timeout: 8),
        "Run tests/iosui/seed-files.sh on this simulator first.")
    }
    let provider = app.otherElements.matching(
      NSPredicate(
        format:
          "identifier BEGINSWITH 'DOC.browsingRoot Source: com.apple.FileProvider.LocalStorage,'")
    ).firstMatch
    XCTAssertTrue(provider.exists)
  }
}

@MainActor final class CastleUI: StudioCase {
  private let photos = XCUIApplication(bundleIdentifier: "com.apple.mobileslideshow")

  private func videos(in host: XCUIApplication) -> XCUIElementQuery {
    host.images.matching(NSPredicate(format: "label BEGINSWITH 'Video,'"))
  }

  private func pickVideo(_ index: Int, capturePicker: Bool = false) {
    app.buttons["Photos"].tap()
    let clips = videos(in: app)
    XCTAssertTrue(clips.element(boundBy: 1).waitForExistence(timeout: 10))
    XCTAssertEqual(clips.count, 2, "Use a clean simulator with only the two test movies.")
    if capturePicker { snap("03 Video picker") }
    clips.element(boundBy: index).tap()
    XCTAssertTrue(app.buttons["Use in my mix"].waitForExistence(timeout: 30))
    XCTAssertTrue(app.images["Original reference"].exists)
    XCTAssertTrue(app.buttons["Adjust the look"].exists)
    XCTAssertTrue(app.staticTexts["LOCAL VIDEO"].exists)
  }

  private func assertMix(_ count: Int) {
    let caption = "Based on \(count) " + (count == 1 ? "reference" : "references")
    XCTAssertTrue(app.staticTexts[caption].waitForExistence(timeout: 6))
    XCTAssertTrue(app.buttons["Visual style, My mix"].exists)
  }

  func testImportVideos() throws {
    continueAfterFailure = false
    launchStudio()
    XCTAssertFalse(app.staticTexts["References"].exists, "Begin with a fresh Castle install.")
    snap("01 Empty studio")
    var measurements: [(name: String, description: String)] = []
    for index in 0...1 {
      app.buttons["Add a reference"].tap()
      if index == 0 { snap("02 Add a reference") }
      pickVideo(index, capturePicker: index == 0)
      let name = try XCTUnwrap(app.textFields["Reference name"].value as? String)
      XCTAssertTrue(name.hasPrefix("Video · "))
      let details = app.staticTexts.allElementsBoundByIndex.map(\.label)
      // A large sheet can keep a previous mix card in the accessibility tree.
      // Read the active measurement directly after the pace in its profile.
      let paceIndex = try XCTUnwrap(details.firstIndex { $0.hasSuffix("×") })
      let pace = details[paceIndex]
      let description = try XCTUnwrap(
        details.dropFirst(paceIndex + 1).first { $0.contains(" motion · ") })
      print("Clip \(index + 1) · \(name) · \(pace) · \(description)")
      measurements.append((name, description))
      snap(index == 0 ? "04 First measurement" : "06 Second measurement")
      app.buttons["Use in my mix"].tap()
      assertMix(index + 1)
      snap(index == 0 ? "05 One reference" : "07 Two references")
    }

    XCTAssertNotEqual(measurements[0].name, measurements[1].name)
    app.terminate()
    launchStudio()
    assertMix(2)
    for (name, description) in measurements {
      XCTAssertTrue(app.buttons["Exclude " + name].isSelected)
      XCTAssertTrue(app.buttons[name + ", " + description].exists)
    }
    snap("08 Saved after relaunch")
    let first = measurements[0].name
    app.buttons["Exclude " + first].tap()
    assertMix(1)
    snap("09 One temporarily excluded")
    app.buttons["Include " + first].tap()
    assertMix(2)
    snap("10 Both restored")
  }

  func testPhotosShare() throws {
    continueAfterFailure = false
    let monitor = addUIInterruptionMonitor(withDescription: "First launch of Photos") { alert in
      let deny = alert.buttons.matching(
        NSPredicate(format: "label BEGINSWITH 'Don' AND label ENDSWITH 'Allow'")
      ).firstMatch
      guard alert.label.contains("Notifications"), deny.exists else { return false }
      deny.tap()
      return true
    }
    defer { removeUIInterruptionMonitor(monitor) }
    photos.launch()
    if photos.staticTexts["What’s New in Photos"].waitForExistence(timeout: 2) {
      photos.buttons["Continue"].tap()
    }
    let clips = videos(in: photos)
    if !photos.buttons["LibraryTab"].exists && !clips.element(boundBy: 1).exists {
      // A previous share can leave Photos playing a movie with hidden controls.
      let back = photos.buttons["BackButton"]
      if !back.exists {
        photos.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).tap()
      }
      if back.waitForExistence(timeout: 2) {
        back.tap()
      } else {
        photos.swipeDown()
      }
    }
    XCTAssertTrue(clips.element(boundBy: 1).waitForExistence(timeout: 12))
    XCTAssertEqual(clips.count, 2)
    clips.firstMatch.tap()
    let share = photos.buttons["Share"]
    XCTAssertTrue(share.waitForExistence(timeout: 6))
    snap("11 Before sharing")
    share.tap()
    let castle = photos.cells["Castle AM"]
    XCTAssertTrue(castle.waitForExistence(timeout: 8))
    snap("12 Share sheet")
    castle.tap()
    let save = photos.buttons["Save to inbox"]
    XCTAssertTrue(save.waitForExistence(timeout: 30))
    XCTAssertTrue(photos.staticTexts["Measured on this iPhone"].exists)
    let stats = photos.staticTexts.matching(NSPredicate(format: "label CONTAINS 'frame change'"))
      .firstMatch
    XCTAssertTrue(stats.exists)
    let label = stats.label
    print("Share extension · \(label)")
    snap("13 Share analysis")
    save.tap()
    XCTAssertTrue(save.waitForNonExistence(timeout: 6))

    app.launch()
    let shared = app.buttons["Exclude Shared video"]
    XCTAssertTrue(shared.waitForExistence(timeout: 10))
    XCTAssertTrue(shared.isSelected)
    let card = app.buttons.matching(
      NSPredicate(format: "label BEGINSWITH 'Shared video, Video · '")
    ).firstMatch
    XCTAssertTrue(card.exists)
    let look = String(card.label.dropFirst("Shared video, Video · ".count))
    XCTAssertFalse(look.isEmpty)
    XCTAssertTrue(label.contains(look), "Castle should preserve the measured look.")
    snap("14 Shared in studio")
    app.terminate()
    launchStudio()
    XCTAssertEqual(
      app.buttons.matching(NSPredicate(format: "label == 'Exclude Shared video'")).count, 1)
    snap("15 Consumed exactly once")
  }

  /// The app is unpaired. These synthetic URLs only exercise parsing and the
  /// local pairing flow. Never open a provider link or request remote analysis.
  func testSocialLinks() throws {
    continueAfterFailure = false
    launchStudio()
    app.buttons["Add a reference"].tap()
    let field = app.textFields["YouTube, Instagram or TikTok"]
    XCTAssertTrue(field.waitForExistence(timeout: 5))
    func typeURL(_ url: String) {
      if app.buttons["Clear link"].exists { app.buttons["Clear link"].tap() }
      field.tap()
      field.typeText(url + "\n")
    }

    typeURL("https://www.youtube.com/shorts/ABC")
    XCTAssertFalse(app.buttons["Watch on YouTube"].exists)
    XCTAssertTrue(
      app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Use one YouTube'")).firstMatch
        .exists)
    snap("21 Bad link")
    for (url, service) in [
      ("https://www.instagram.com/test.studio/reel/Studio123/?igsh=abc", "Instagram"),
      ("https://www.tiktok.com/@studio/video/7345000000000000", "TikTok"),
      ("https://www.youtube.com/shorts/Studio12345?si=abc", "YouTube"),
    ] {
      typeURL(url)
      XCTAssertTrue(app.buttons["Watch on " + service].waitForExistence(timeout: 3))
      XCTAssertTrue(app.buttons["Choose a look manually"].exists)
      XCTAssertFalse(app.buttons["Analyze with Gemini"].exists)
      snap("22 " + service)
    }

    pickVideo(0)
    XCTAssertEqual(app.textFields["Reference name"].value as? String, "YouTube reference")
    snap("23 Paired a local movie")
    app.buttons["Use in my mix"].tap()
    XCTAssertTrue(app.buttons["Exclude YouTube reference"].waitForExistence(timeout: 6))
    app.terminate()
    launchStudio()
    let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'YouTube reference,'"))
      .firstMatch
    XCTAssertTrue(card.waitForExistence(timeout: 6))
    card.tap()
    XCTAssertTrue(app.buttons["Watch on YouTube"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Save & use in mix"].exists)
    snap("24 Restored link")
  }

  /// The disposable simulator's On My iPhone storage contains three repository fixtures.
  func testFileRecovery() throws {
    continueAfterFailure = false
    launchStudio()
    app.buttons["Add a reference"].tap()
    func choose(_ name: String) {
      app.buttons["Files"].tap()
      let file = app.cells.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
      locateFixture(file)
      if name == "CastleBroken" { snap("31 Local files") }
      file.tap()
    }
    choose("CastleBroken")
    let error = app.staticTexts["Choose a playable video at least a second long."]
    XCTAssertTrue(error.waitForExistence(timeout: 10))
    XCTAssertFalse(app.buttons["Use in my mix"].exists)
    snap("32 Corrupt movie rejected")
    for (name, kind) in [("CastleStill", "STILL"), ("CastleMovie", "VIDEO")] {
      choose(name)
      XCTAssertTrue(app.buttons["Use in my mix"].waitForExistence(timeout: 30))
      XCTAssertFalse(error.exists)
      XCTAssertTrue(app.images["Original reference"].exists)
      XCTAssertTrue(app.staticTexts["LOCAL " + kind].exists)
      let details = app.staticTexts.allElementsBoundByIndex.map(\.label)
      let pace = details.first { $0.hasSuffix("×") }
      XCTAssertEqual(pace != nil, kind == "VIDEO")
      let title = try XCTUnwrap(app.textFields["Reference name"].value as? String)
      print("Files · \(title) · \(pace ?? "still image")")
      snap(kind == "VIDEO" ? "34 Recovered video" : "33 Still measured")
      app.buttons["Choose another file"].tap()
      XCTAssertTrue(app.buttons["Files"].waitForExistence(timeout: 4))
      XCTAssertFalse(app.buttons["Use in my mix"].exists)
    }
  }
}

#if CASTLE_FOCUS_UI
  /// Run separately after CastleUI has populated a mix on the disposable simulator.
  @MainActor final class LocalStyleUI: StudioCase {
    func testStyleExport() throws {
      continueAfterFailure = false
      launchStudio()
      XCTAssertTrue(app.buttons["Visual style, My mix"].exists)
      let choice = app.buttons["Daily folder"]
      XCTAssertTrue(choice.exists, "Start with an unconnected daily folder.")
      choice.tap()
      app.buttons["Choose folder"].tap()
      // Never choose a different location or overwrite an existing export.
      let folder = app.cells["CastleUITestDaily, 0 items"]
      locateFixture(folder)
      folder.tap()
      let current = app.buttons["CastleUITestDaily, Actions Menu"]
      XCTAssertTrue(current.waitForExistence(timeout: 5))
      XCTAssertTrue(app.staticTexts["Folder is Empty"].waitForExistence(timeout: 5))
      snap("41 Local test folder")
      app.buttons["Open"].tap()
      let waiting = app.staticTexts.matching(
        NSPredicate(format: "label BEGINSWITH 'Waiting for Latest.castlebrief'")
      ).firstMatch
      XCTAssertTrue(waiting.waitForExistence(timeout: 15))
      XCTAssertTrue(app.staticTexts["CastleUITestDaily"].exists)
      snap("42 Connected local folder")
      try XCTUnwrap(
        app.buttons.matching(identifier: "Close").allElementsBoundByIndex.first { $0.isHittable }
      ).tap()
      let save = app.buttons["Save for mornings"]
      XCTAssertTrue(save.waitForExistence(timeout: 5))
      save.tap()
      let saved = app.staticTexts["Style saved to folder"]
      XCTAssertTrue(saved.waitForExistence(timeout: 12))
      snap("43 Style saved")
      app.terminate()
      launchStudio()
      XCTAssertTrue(app.buttons["Visual style, My mix"].exists)
      XCTAssertTrue(saved.waitForExistence(timeout: 5))
      snap("44 Saved after relaunch")
    }
  }
#endif
