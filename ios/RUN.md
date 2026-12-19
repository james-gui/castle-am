# Run Castle AM on a Mac

Open full Xcode once, finish setup and install an **iPhone simulator with iOS 26.5 or later**. Keep the whole repository together. The Focus launchers build the native SwiftUI app and its five extensions for Simulator. You can run them with a free Apple account.

## Test the switch

[Watch Instagram in Safari](../docs/Instagram-in-Safari.mp4?raw=true) or follow [the Focus guide](../docs/FOCUS.md). On the simulator tap the sunrise, choose **Safari sites** and select Hacker News or Instagram. Select **All day** and **Start focus**. In the simulated iPhone’s **Settings → Apps → Safari → Extensions**, turn on Castle AM and allow the relevant domain. Visit the site in Safari.

Tap **Watch brief** and accept the system prompt. Press Home after a few seconds. Tap Safari to resume. On completion wait for the return countdown, then reload the site. The first watch releases the selected sites for that local day. Use an unused simulator to repeat it immediately.

The installed-app option uses Apple Screen Time. The simulator let us save categories but showed no app shield. [Testing a native app](../docs/FOCUS.md#check-a-native-app-on-hardware) requires a properly provisioned device.

## Watch the demo with Xcode alone

Double-click [Preview Focus.command](../Preview%20Focus.command) in Finder. The first build may take a minute. It uses Python supplied with Xcode, skips all renderer downloads and needs no provider accounts or Mac pairing. The replay works offline. A website needs a network connection.

1. On **Portfolio**, tap the featured film. The eight simulated holdings gained $440.89 on October 31, 2025. Amazon alone added $512.64.
2. Open **Reels → Replays** to compare four edits. **Transcript** shows the chapters and sources.
3. Open **Reels → Morning style**. Try adding a permitted movie or still, or share a video from Photos to Castle AM. A connected daily folder can send the settings back to the Mac.
4. Try **Settings → About → Test the format** for the video versus headlines exercise.

You can close Terminal after launching the preview. It uses the same app identifier as the paired Focus build, so changing editions keeps the saved selection and watch state. The standalone preview can import a verified personal edition through Files. Run the paired build for on-demand generation.

To build directly in Xcode, open [CastleAM.xcodeproj](CastleAM.xcodeproj), select **CastleFocus** and an iPhone Simulator, then press **⌘R**. The project defaults to standalone. Keep simulator signing enabled so all extensions can use the same App Group.

## Create a new reel

1. Install **uv**, **Node.js 18 or newer with npm**, and **Google Chrome**. With Homebrew, use `brew install uv node` and `brew install --cask google-chrome` for any missing tools. The launcher also recognizes Chromium in Applications or your home Applications folder. To choose another compatible browser, set `CHROMIUM` to the absolute path of its executable.
2. Double-click [Run Focus.command](../Run%20Focus.command) with an internet connection. It sets up Python 3.12 in `.venv`, installs the Python and renderer packages, then downloads and verifies about 354 MB of [Kokoro narration files](../server/AUDIO.md). The default folder is `../sound/timed` relative to the repository. Set `KOKORO_DIR` before launch to use another folder.
3. Look for **Settings → Mac companion → Connected locally**. For a recording or a demo without accounts, use **Market data → Amazon earnings** and leave **Astra direction** off.
4. Open **Reels → New reel**, choose a style, voice and length, then tap **Create reel**. Tap **Your reel is ready** to play it. Find it again in **Reels → My reels**.

Keep the Mac awake and Terminal open for new films and scheduled morning briefs. **Control-C** stops the companion started in that window. Opening the launcher again reuses a healthy companion and leaves it running.

For optional online features, open [Save Castle API Key.command](../Save%20Castle%20API%20Key.command) once per provider. The hidden prompt saves the credential to your macOS Keychain. Keep keys out of chat, source files and screenshots. Stop and reopen the companion after replacing a key. [Massive](../server/MARKET.md) supplies **Latest close** after you tap **Refresh prices & news**. [Gemini](../server/INSPIRE.md) analyzes public YouTube references. **Astra direction** can use a signed-in Codex CLI for camera choices. The launcher installs no provider credentials or login items.

## Prepare a quiet morning update

On the paired simulator, choose **Settings → Morning brief → Prepare on Mac**. Leave **Daily reminder** off for a quiet render and tap **Save schedule**. Check the next edition and watch for a warning if the Mac is disconnected. The companion starts ten minutes before the chosen time on an awake Mac. This schedule is separate from the window for app switching.

For [daily iPhone delivery](../docs/MORNING.md#get-a-fresh-personal-reel-each-morning), choose a private folder through [Share iPhone Briefs.command](../Share%20iPhone%20Briefs.command). To transfer just one reel use [Prepare iPhone Brief.command](../Prepare%20iPhone%20Brief.command). These tools handle verified personal closes and keep the pairing token on the Mac.

## Choose a simulator or run from Terminal

The Focus launcher prefers an existing compatible simulator named **Castle Focus Demo**. Otherwise it prefers a booted iPhone, then one already starting up, then an iPhone 17e. It leaves other devices alone. From the repository root, run either launcher. To target a specific simulator, replace the placeholder with its identifier from the list.

```sh
xcrun simctl list devices available
CASTLE_DEVICE_ID="YOUR-IPHONE-UDID" ./Preview\ Focus.command
```

For the paired app, substitute `./Run\ Focus.command`. If a downloaded archive lost the executable flags, use `/bin/zsh -f "Preview Focus.command"` or `/bin/zsh -f "Run Focus.command"` from the repository root.

## Reconnect

If the paired app shows **Offline**, reopen **Run Focus.command** and use the circular arrow beside **Mac companion** in Settings. If the local port is busy, stop an older Castle session in its own Terminal window. The [companion](../server/BRIDGE.md) listens only on `127.0.0.1:58271`. The full launcher verifies the private file at `~/Library/Application Support/CastleAM/token` and copies it to this app’s simulator container. Keep that file private. There’s no need to paste a token or reset the phone.

## Older iOS 17 builds

The earlier [Preview Castle.command](../Preview%20Castle.command) and [Run Castle.command](../Run%20Castle.command) launch **CastleAM**. **CastleAMPhone** supports standalone file import with a Personal Team. Those builds predate Morning focus. Use one edition per simulator when testing the share sheet because both share extensions display the name Castle AM.
