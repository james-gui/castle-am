# Mobile browser experiment

This was the first version of the Reel inbox. The browser uses a fixed $10,000 account. The [native app](README.md) uses its own eight-position portfolio, SwiftUI screens and generated MP4s. The Xcode project runs the native app.

## Try it in two minutes

1. Open [Reels.html](App/Reels.html) locally in a browser. On an iPhone without a development install, run [Try on iPhone.command](../Try%20on%20iPhone.command) on your Mac, press Return and scan the QR on the same trusted Wi-Fi. Select **Open Reel inbox · 8 stocks**. The server supplies the demo over local HTTP. Video imports remain on the device. A new server session can have a different origin and a fresh library.
2. Start with **Play my reel**. Friday’s $10,000 basket ended at $10,153.75. Amazon made $239.61, so the other seven positions together lost about $86. Tap **Portfolio** for every position and its matched report.
3. Open **Reel inbox → On repeat → Analyze this clip → Save to my mix**. Watch the remix and tap **Compare original** mid-sentence. The original resumes at the same point. Return to your mix and skip to the next company.
4. Uncheck that reference. Analyze **Slow down** instead. Expect longer captions, a warmer background, a quieter soundtrack and more time to read. Check both to hear the combined edit.
5. Tap **Add a reel**. Paste an Instagram URL and choose the pace, captions and music, or import your own short video. You can adjust suggestions before saving. Tap a saved item to change or delete it. Switch the replay date to see different companies in the same style.

<img src="Launch.png" alt="Early portfolio test" width="275"> <img src="Inbox.png" alt="Original browser inbox" width="275">

## What this experiment tested

We tested a narrow question. Could someone change the pace and feel of the same portfolio update by sharing a short reference? The browser version accepts an Instagram link with manual choices or analyzes a local file using browser video APIs. It adjusts spoken playback speed, caption cues and music in a prebuilt story. The sample clips remain available for comparison.

The experiment led to two decisions for the iOS app. Keep the numerical story independent from style choices. Put the creative controls in the task of making a reel so that checking the portfolio takes one tap.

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
