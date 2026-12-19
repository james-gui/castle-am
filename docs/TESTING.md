# Verification

The [walkthrough](DEMO.md) uses Castle AM in an iPhone 14 simulator. The Instagram website test runs continuously. The Hacker News example joins two captures when resuming. Both restore the original historical movie audio. The portfolio walkthrough has separate commentary. All shareable recordings use the October 31, 2025 replay. Current prices, personal films, service tokens, private reference clips and provider credentials stay outside this repository.

## Castle Focus

The [reproducible UI suite](../tests/iosui/README.md) runs in a separate XCUITest project against installed apps. The cases use iOS controls, the Home Screen, Safari confirmations and Photos or Files. No test hooks in the production player advance a reel, reset its clock or inject a handoff.

| Check | Observation on iPhone 14 Simulator |
| --- | --- |
| [Instagram Reels in Safari](Instagram-in-Safari.mp4?raw=true) | Tapped the Safari icon with a selected Reels tab, opened Castle, pressed Home during the movie and tapped Safari again. Both transitions kept the cover visible. The same film resumed at 5.46 seconds and returned automatically to the signed-out Instagram page. |
| [Hacker News](Safari-to-Castle.mp4?raw=true) | Apple’s website remained unrestricted. On the selected site we exercised a cold launch, **Finish later**, a warm resume, the three-second return countdown, reload and same-day reopening. A second continuous run played a newly generated personal reel. |
| Timing | Set a custom window in the installed Release build. Safari remained on the open site with no tap. The test detected **Watch brief** 0.34 seconds after the 12:31 PM start. In a separate run, it detected the page reappearing 0.32 seconds after the 12:34 PM cutoff without playing a film. These are individual observations on one simulator. |
| Portfolio watch | Left Portfolio open as the window began. The featured card changed to **Watch**. Interrupted a watch from that card, relaunched, resumed to completion and opened Safari. The site required no second watch. |
| Preferences | Changing a draft and dismissing it preserved previous choices on relaunch. Disabling Castle AM in the Safari settings changed its status to **Set up Safari**. |
| Native app limits | Screen Time granted individual access. The picker showed categories and no individual apps. The monitor ran. Maps opened with Travel selected. With all 13 categories selected, Files, Photos, Safari and Calendar opened normally. No native shield or action handoff was observed. |
| Imports | Exercised Photos and Files, the Photos share sheet, a still, two distinct clips, invalid media and manual web links. A public Short was shared from Safari. When the provider returned HTTP 402 the link remained usable with a manual style. |
| New film | The paired build refreshed eight synthetic holdings from Massive. Combining two real local references yielded a narrated movie with a reconciled total. Tested both local direction and an Astra-directed cut. A standalone export contained the style recipe without links or source footage. |
| Packaging | Built the standalone and paired Simulator variants, compiled a generic unsigned iOS Release, and installed a freshly unzipped standalone Simulator Release. Checked five extension bundles, group identities, Simulator entitlements, the browser files and actual operation after installation. |

All tests on websites used Safari. Native app shielding remains a separate [hardware test](FOCUS.md#check-a-native-app-on-hardware). The device owner can disable the feature. Nothing in these tests verifies the viewer’s attention.

## Product and earlier edition checks

These checks involved operating controls in the running iOS app or system UI on iPhone 14 and iPhone 17e simulators. They describe observed behavior on those configurations.

| Area | What was exercised |
| --- | --- |
| First launch | Built a clean source archive using the Xcode-only preview on iPhone 14. Opened the eight-stock account and played an included sample with the companion disconnected. Reopened the paired app without resetting its data. |
| Portfolio | Switched time periods, inspected individual positions, changed sort order and hid balances. Checked the accessibility chart value in privacy mode. Tapped daily impact, switched contributors and jumped into a chapter. |
| Player | Paused, sought, resumed, muted, swiped between cuts, replayed, opened Details, followed the SEC link and jumped back to the cloud-profit chapter. Confirmed the displayed end time and numeric slider position. |
| Saving | Used the simulator share sheet to save a historical MP4 to Files and Photos. Reimported local files. Checked both Cancel and Continue on the personal-data prompt. No message was sent. |
| Import | Used Photos, Files, local stills and the system share extension. Submitted a public YouTube Short from Safari. Tried typed links, a malformed link and manual Instagram and TikTok styles. Reopened saved references and edited the mix. |
| Personalization | Imported [Pulse](assets/Pulse.mp4). The suggestion was Ticker tape, 0.95×, smooth motion and fades. Created a Quick cut, opened the ready banner and verified that its settings matched the import. The new cut still played after disconnecting and relaunching the app. |
| Rendering | Tried both voice samples, lengths and music controls. Rendered films from the replay and a Massive close. Cancelled a running job and checked for a partial film. Confirmed a completed edition with Astra camera direction. |
| Daily delivery | Used the six-second preview. Also set a temporary daily time and verified an actual scheduled render. Made a different manual reel afterward, restarted the companion and closed the app. Tapping the scheduled alert played its own film from the start. Restored the schedule to Off. |
| Shortcuts in the earlier builds | Ran Play daily brief, New reel and Check morning brief from the Shortcuts app. Used Get Current App → Name and a fixed destination. Tested a closed app and an existing presentation. No personal automation was installed. |
| Morning redirect | Tested disabled, outside-window, eligible and already-watched checks. Interrupted a watch, terminated Castle, ran another check and resumed the same film. Confirmed automatic return to Shortcuts, the cancel button, manual Maps return and the unavailable Instagram path without a browser fallback. |
| Finish later | Left a 26-second personal cut at five seconds and installed an updated build. Portfolio showed 21 seconds left. Mute persisted. Two voluntary resumes showed the same remaining time on both tabs. The next check returned to the same reel. The default exit offered Finish later without a skip. Also exercised the five-second alternative, Keep watching, Skip today and Stay in Castle. |
| Standalone phone | Imported a transferred file, rejected a malformed packet, relaunched, chose a folder in Files and picked up an updated close on the next Shortcuts run. A fresh install with an empty folder showed Retry and Choose daily folder. Choosing a valid folder played the personal reel and kept the original return app. |
| Morning style | Measured the original [Pulse](assets/Pulse.mp4) clip on the phone build, selected Michael, Quick and music off, then saved the mix. The Mac read the preset, made a 26-second Ticker tape reel and published a matching file to a local test folder. Checked it in the phone player and transcript. Reset the folder to Mac choices. Paired a Shorts test URL with a local clip. |
| Quiet schedule | On an unpaired simulator, changed the render and reminder switches independently. Saving a quiet schedule showed the expected offline state without requesting notification permission. Reopening retained the choices. Turned the test preference off again. |
| Recall pilot | Completed the headline and video practice paths, checked correct and deliberately wrong answers and verified that practice kept group totals empty. These are functional checks. They provide no evidence of a recall advantage. |

## Morning rehearsal

A separate clock-controlled run used a saved Massive snapshot, simulated share counts, a private temporary folder and no live schedule. At 04:49:59 the folder had no brief. At 04:50:00 the real scheduler started one render for 05:00. The Mac delivered the five-chapter, 25.68-second movie in 18.3 seconds in that run. The phone library opened the package and reconciled its eight holdings. A simulated restart at 05:03 followed by two more clock checks produced no duplicate. These timings are observations on one Mac.

The [earlier Shortcuts recording](Before-the-scroll.mp4?raw=true) shows the historical example so personal data stays local. Its [captions](Before-the-scroll.srt) match all 17 embedded cues. Full H.264 and AAC decoding passed for all 1,774 video frames.

## Boundaries observed

- Gemini declined the live public Short request with HTTP 402. Castle preserved the link and allowed a manual selection and retry. Successful YouTube inference requires an eligible project with available credit. The demo uses local measurements.
- Instagram and TikTok URLs follow the manual path. Actual share payloads from those installed social apps were not exercised.
- Both simulator builds and an unsigned generic iOS Release build passed. A signed physical iPhone, a real Instagram-open automation, installed social-app return behavior, a delivery to a Messages recipient, live cloud sync, Siri voice recognition and TestFlight were outside this test.
- The Files checks used local simulator storage and real file coordination. iCloud status values and provider failures were simulated. The AVPlayer tests used real movie playback with simulated audio route and interruption notifications. The phone’s owner still needs to [authorize Screen Time and choose the apps](FOCUS.md#check-a-native-app-on-hardware) for a hardware test.
- System recording did not provide speaker audio. The test checked playback visually, validated the original encoded audio and used the original reel tracks in the walkthrough.

## Reproduce the checks

From the repository root, follow [setup](../ios/RUN.md) first. The full local suite includes actual speech synthesis and a renderer check when the model files, Chrome and renderer packages are available.

```sh
.venv/bin/python -B -m unittest discover -s server -t .
.venv/bin/python -B -m unittest discover -s tests -p 'test_*.py'
node tests/engine.test.js
.venv/bin/python -I -B tests/native/check.py
tests/delivery/run.sh
tests/morning/run.sh
tests/phone/run.sh
tests/focus/run.sh
node --test tests/focus-safari/focus.test.mjs
.venv/bin/python -I -B tests/focus-safari/browser.py
xcrun simctl list devices booted
tests/playback/run.sh "YOUR-BOOTED-IPHONE-UDID"
xcrun swiftc ios/Shared/Inbox.swift ios/Share/Measure.swift tests/swift/main.swift -o /tmp/castle-reference-tests
/tmp/castle-reference-tests
cat ios/App/Comparison.swift tests/comparison/main.swift | xcrun swift -swift-version 5 -
```

The [Focus checks](../tests/focus/FocusTests.swift) cover native and website handoffs, one-time tickets, expiry, midnight, DST, release after a delayed monitor callback, selection changes, corrupt state and concurrent app and extension access. The offline browser test uses Playwright with Chromium. Set the CHROMIUM environment variable if its executable is outside the default installation.

The [morning checks](../tests/morning/MorningGateTests.swift) include concurrent claims and resumes across 100 tasks and eight processes, expired switches, manual recovery, skips, day changes, time zones and daylight saving. The [phone harness](../tests/phone/PhoneTests.swift) uses an isolated home, tests wrong and corrupt imports, blocks a real file coordinator, and verifies cold launch and pinned playback. The [playback harness](../tests/playback/run.sh) decodes the actual movie on a booted simulator, checks route loss, call interruption, external pause, manual resumption and natural completion, without installing another app.

The [macOS workflow](../.github/workflows/ios.yml) runs a smaller provider-independent suite. It builds both Focus variants with their five extensions, the earlier simulator app and an unsigned standalone phone Release, checks the included assets, packages and unpacks the simulator app, boots a simulator, checks for a live process and captures the launch screen. It can be started manually. An unsigned simulator artifact requires a Mac with a compatible runtime.

The [native harness](../tests/native/README.md) checks that the eight-position ledger reconciles, narration timings match the films, disclosure links match the replay and Swift settings can be decoded by the companion. The [delivery tests](../tests/delivery/DeliveryTests.swift) use memory storage and a simulated transport for races, broken connections, missed trading days and restarts. The transport can hold a request until the app changes state. Checks cover returning before and after download completion, including a cancelled launch that finishes after the next foreground session starts.
