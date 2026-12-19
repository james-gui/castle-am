# Castle UI checks

These tests drive installed iOS apps through XCUITest. The runner is a separate simulator-only Xcode project. It taps the real Photos picker, opens Photos and uses the installed Castle AM share extension. It never needs a Mac companion, API key, account or test hooks.

These selectors were exercised on an English-language iPhone 14 simulator in Xcode 27.3. System menus and accessibility labels can vary by OS and language. Use a fresh disposable simulator with exactly two visibly distinct movies in Photos. Leave Castle unpaired. The commands below use the repository's existing demo movies. Run them from the repository root with Xcode selected.

```sh
set -e
scratch=$(mktemp -d)
device=$(xcrun simctl create 'Castle Upload QA' com.apple.CoreSimulator.SimDeviceType.iPhone-14)
xcrun simctl bootstatus "$device" -b
xcodebuild -project ios/CastleAM.xcodeproj -scheme CastleAM \
  -configuration Debug -sdk iphonesimulator -destination "id=$device" \
  -derivedDataPath "$scratch/Build" ONLY_ACTIVE_ARCH=YES build
xcrun simctl install "$device" "$scratch/Build/Build/Products/Debug-iphonesimulator/CastleAM.app"
xcrun simctl get_app_container "$device" com.jamesgui.castleam groups
xcrun simctl addmedia "$device" docs/assets/Pulse.mp4 ios/Reels/morning/film.mp4
tests/iosui/seed-files.sh "$device"
tests/iosui/run.sh "$device" "$scratch/Results"
```

For CastleFocus use a separate disposable simulator. Use `-scheme CastleFocus`, install `CastleFocus.app`, and check the App Group for `com.jamesgui.castleam.focus`. Run the same media and fixture steps, then select the standalone edition.

```sh
tests/iosui/run.sh "$device" "$scratch/Results" --focus
```

With `--focus` the tests enter **Morning style**. The standard edition uses **New reel**. Both share extensions are named Castle AM, so keep only the edition under test installed on that simulator.

The seed script puts a movie, a screenshot, a deliberately corrupt MP4 and an empty `CastleUITestDaily` directory in the disposable simulator’s On My iPhone folder. Run it once per simulator. If the local folder is still missing after first boot, the script opens Files on that simulator and waits for iOS to create the folder. It refuses to overwrite existing files.

Keep default simulator signing so the app and extension share their App Group. The runner checks the simulator UDID and refuses to overwrite an existing results folder. It leaves the simulator and references in place for inspection. Use a fresh app install before repeating the entire suite.

- `CastleUI/testFileRecovery` checks the native Files picker. It rejects a corrupt movie, then measures a screenshot and a playable video in the same form. It discards these previews without adding them to the mix.
- `CastleUI/testImportVideos` measures both movies, checks distinct looks, relaunches Castle, then removes and restores a reference in the mix.
- `CastleUI/testPhotosShare` sends a movie from Photos to Castle, compares the measured look in both apps and checks for exactly one saved copy after relaunch.
- `CastleUI/testSocialLinks` rejects a malformed YouTube Short, recognizes synthetic Instagram Reel, TikTok and YouTube Shorts links, pairs a local clip with a Short and checks the saved link after relaunch. It never opens a provider page or contacts Gemini.

## Standalone style export

To include local export in a fresh Focus run, use this command in place of the four-test run above.

```sh
tests/iosui/run.sh "$device" "$scratch/Results" --focus CastleUI LocalStyleUI
```

`LocalStyleUI/testStyleExport` uses the mix created by the upload tests. It connects the empty, local `CastleUITestDaily` directory through Files, waits for the missing-brief message, saves `MorningStyle.json` and verifies the saved state after relaunch. It requires the empty test directory and stops if a daily folder is already connected. It does not configure cloud sync or render a morning reel.

## Safari and morning focus

Run these checks individually on a disposable iPhone simulator with CastleFocus installed. The Safari trip uses real websites and an existing site permission. The default upload tests never open a website.

1. Begin with a fresh Focus installation, a working internet connection and automatic return enabled. Keep VoiceOver off for the timed return check. In Settings → Apps → Safari → Extensions → Castle AM, turn the extension on and allow **news.ycombinator.com**. Other sites can remain on Ask. Open Safari once to finish any first-run prompts.
2. Run the following in order. The first test edits the schedule, then discards the draft and checks that the original picks survived a relaunch. The second saves one all-day site on an empty installation. The last test uses up the day's watch for that simulator.

```sh
tests/iosui/run.sh "$device" "$scratch/Settings" --focus FocusUI/testScreenSetup
tests/iosui/run.sh "$device" "$scratch/Choice" --focus FocusUI/testSelectOneSite
tests/iosui/run.sh "$device" "$scratch/Trip" --focus FocusUI/testSafariRoundTrip
```

The test confirms Apple’s site loads normally, then opens Hacker News in Safari. It terminates Castle, taps the Safari icon on the Home Screen, accepts Safari’s confirmation, leaves the reel early and checks the resumed timestamp. The test waits for Castle to return to the site without tapping Back. It reloads, leaves and reopens Safari to check that the gate stays open. It observes the actual system UI without injecting a ticket, changing the date or clearing progress.

Run on a fresh fixture or a copy made before watching to repeat the complete trip on the same day. This test exercises Safari web access. Verifying an installed app shield requires a separate device test with Screen Time permission. See [the setup and verification guide](../../docs/FOCUS.md).

### Watch from Portfolio

On a separate fresh fixture with **Hacker News** selected, Safari permission granted and an active window, open the featured card, leave early, restart and complete the watch. This test checks the in-app completion stays in Castle and that Safari opens without a second watch.

```sh
tests/iosui/run.sh "$device" "$scratch/Portfolio" --focus FocusUI/testPortfolioWatch
```

### Instagram in Safari

For the optional social site check, use a second disposable simulator with no watch recorded today. Select **Instagram** under **Safari sites** in Castle, save **All day**, allow instagram.com for the Castle extension in Settings, and open [Instagram Reels](https://www.instagram.com/reels/) in Safari. Wait for **Watch brief** to be visible before running this test. Instagram may take a while to load. No login is necessary.

```sh
tests/iosui/run.sh "$device" "$scratch/Instagram" --focus FocusUI/testInstagramWebRoundTrip
```

This check interrupts playback with the Home button, taps Safari and resumes. It expects no new watch request after the site reopens. The destination is the Instagram website. Use an empty test profile because the screenshots may include the current page or a cookie prompt.

## Inspect a run

Supply one or more test identifiers after the output directory and optional `--focus` flag to select individual tests.

View screenshots in `$scratch/Results/screens` or open `$scratch/Results/UI.xcresult` in Xcode. The result bundle, test log and screenshots can show private media. Keep them outside the repository.
