# Castle AM for iPhone

Castle turns eight simulated positions into a narrated morning reel. Send in references to change how that story is edited. The news, ranking and arithmetic stay the same.

## Try it in two minutes

1. Open [Reels.html](App/Reels.html) locally in a browser. On an iPhone without a development install, run [Try on iPhone.command](../Try%20on%20iPhone.command) on your Mac, press Return and scan the QR on the same trusted Wi-Fi. Select **Open Reel inbox · 8 stocks**. The server supplies the demo over local HTTP. Video imports remain on the device. A new server session can have a different origin and a fresh library.
2. Start with **Play my reel**. Friday’s $10,000 basket ended at $10,153.75. Amazon made $239.61, so the other seven positions together lost about $86. Tap **Portfolio** for every position and its matched report.
3. Open **Reel inbox → On repeat → Analyze this clip → Save to my mix**. Watch the remix and tap **Compare original** mid-sentence. The original resumes at the same point. Return to your mix and skip to the next company.
4. Uncheck that reference. Analyze **Slow down** instead. Expect longer captions, a warmer background, a quieter soundtrack and more time to read. Check both to hear the combined edit.
5. Tap **Add a reel**. Paste an Instagram URL and choose the pace, captions and music, or import your own short video. You can adjust suggestions before saving. Tap a saved item to change or delete it. Switch the replay date to see different companies in the same style.

## Install the native app

The iPhone target supports iOS 17 and above. The checked-in [Xcode project](CastleAM.xcodeproj) includes the offline player. No package manager, API key or separate web server is required.

- **Simulator** — Open CastleAM.xcodeproj with full Xcode, choose the CastleAM scheme and a recent iPhone simulator, then Run. The private [simulator workflow](../.github/workflows/ios.yml) can also build the app on demand. Its zipped simulator bundle is for a compatible Mac simulator only.
- **Physical phone** — Set a unique CASTLE_ID in [Config.xcconfig](Config.xcconfig). Select the same signing team in both targets. Register the matching App Group named `group.<your bundle ID>.inbox` and enable it for the app and its .share extension. Use a team provisioned for [App Groups](https://developer.apple.com/documentation/xcode/configuring-app-groups). Run the CastleAM scheme on your paired iPhone. No signing credentials belong in this repository.
- **Share test** — Use the iOS system share sheet for a Reel link, or share a short movie from Photos. Select **Castle AM** under More if needed. For links choose a style. Save, reopen Castle AM and check the inbox. Share the same link twice to verify it updates a single bookmark. Test while Castle is open and after force-quitting it. If Instagram offers only its own recipients, use Copy link and paste it in Castle.
- **Distribution** — An unsigned Simulator build cannot go onto a phone. TestFlight requires an Apple Developer team, a distribution archive, provisioning and App Store Connect. This project does not configure a public release or upload anyone’s portfolio.

## Verification

The [iOS build](https://github.com/james-gui/castle-am/actions/runs/49958055306) compiled both targets and launched the installed app in an iPhone Simulator. The simulator screenshot below shows the actual launch. Browser tests covered link validation, persistence, video sampling, style comparisons, simulated delivery into the JavaScript bridge, and all four portfolios by date. The Swift parser, local movie measurements and file queue were exercised separately on macOS. The system share sheet on an installed, provisioned iPhone remains a device test.

<img src="Launch.png" alt="Simulator launch with eight-stock replay" width="295"> <img src="Inbox.png" alt="Reel inbox in the browser preview" width="295">

## What is feasible

| What arrives | Working behavior | Boundary |
| --- | --- | --- |
| Instagram URL or text containing a link | Recognize a Reel or post link, strip query parameters, save the bookmark with a chosen style | A URL has no video frames. No Instagram login, scraping, private-feed access or automatic inference from the URL. |
| Video from the system share sheet | AVFoundation samples frames and delivers aggregate statistics through the shared container | The source app decides which [text and attachments](https://developer.apple.com/library/archive/documentation/General/Conceptual/ExtensibilityPG/Share.html) are offered. Use a file you have permission to analyze. |
| Video imported in the app or browser | WebKit samples the local file. Edit the suggested style before saving | File limit 150 MB. Short H.264 MP4 clips work best. Decoder support varies. |
| Portfolio and news | The local renderer animates a fixed October 2025 replay. Four periods use the same eight starting dollar amounts | No live trading or brokerage connection. Replays restart at $10,000. |

[Meta’s Instagram oEmbed limitations](https://developers.facebook.com/documentation/instagram-platform/oembed) allow display of supported public posts. They prohibit using the content, metadata or derivatives from that endpoint to infer styles. The MVP never calls oEmbed. The practical product is a personal reference library curated by the viewer.

## How the edit changes

Each video contributes up to 15 frames at 24 × 32 pixels from its first ten seconds. The app averages the absolute RGB difference between adjacent samples and estimates warmth and color intensity. It maps the result to a limited set of palettes, transition lengths, suggested caption layouts, music and playback rates. It cannot recognize jokes, caption typography, song choice or a creator’s editing intent. Camera motion can resemble a cut. The presets and editable suggestions make those guesses visible. Phrase timing is estimated within each recorded sentence. Changing the audio playback speed can shift the pitch.

The newest five enabled references vote for the palette, caption treatment and music. Their playback speeds are averaged. Weights decline from 1 to 0.5 for a full set. Disabled references stay in the library. Saving a 31st item drops the oldest. Video imports retain the name and style measurements. Links retain a normalized URL and choices. The share extension writes one small JSON record per save. The app acknowledges it after its local library has persisted the import. Nothing is uploaded by the analyzer.

The player uses SwiftUI and a bundled WKWebView with the same [portfolio engine](../src/engine.js), recorded narration and vector animation as the earlier prototype. Reusing this renderer keeps the numbers consistent across edits. The movie analyzer in the extension runs in Swift. The iPhone mix plays in the app. The earlier desktop studio’s MP4 export remains separate.

## What to test next

- On a signed phone, check Instagram’s share payloads, App Group delivery, memory use with HEVC clips, and recovery when Photos needs to fetch a file from iCloud. If large clips regularly time out in the extension, move analysis to the foreground app with a short-lived file and explicit deletion.
- Hold the story and balance constant. Randomize the order of the original and personalized edits. Ask which company mattered most, how much the portfolio moved, and what the company reported. Record completion, voluntary replay, preference and next-day recall. A higher completion rate with weaker comprehension is a reason to slow the edit.
- Only if viewers prefer the remix and retain the facts, test a licensed news feed and a larger library of original animations. A model could propose pacing and approved story templates from permitted videos. Keep portfolio arithmetic deterministic and constrain claims to reviewed sources. Never insert reference footage or reuse its audio.

## Developer checks

From the repository root, run the following. The build uses the Python standard library. Browser checks require Python Playwright and its WebKit and Chromium browsers. Set CHROMIUM to a local executable if necessary.

```sh
python3 mobile/build.py
node tests/engine.test.js
python3 -m unittest discover -s tests
python3 tests/inbox.py
python3 tests/phone.py
swiftc ios/Shared/Inbox.swift ios/Share/Measure.swift tests/swift/main.swift -o /tmp/castle-inbox-check
/tmp/castle-inbox-check
```

The two five-second sample videos in [mobile/samples](../mobile/samples) are original silent animations. They run through the same importer as a local video. The source and data notices from the [original studio](../BUILD.md) apply to the embedded assets.
