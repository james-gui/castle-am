# Run Castle AM on a Mac

Open full Xcode once, finish setup and install an **iPhone simulator with iOS 17 or later**. Keep the whole repository together. Both launchers build the native SwiftUI app and its share extension for Simulator without an Apple Developer membership or signing team.

## Test the switch

[Watch the one-minute recording](../docs/Before-the-scroll.mp4?raw=true) or follow [Before the first scroll](../docs/MORNING.md). Tap the sunrise on Portfolio. Try **Preview reel** or run **Check morning brief** manually in Apple Shortcuts. The **CastleAMPhone** scheme is for a physical iPhone using a Personal Team. The two launchers below target **CastleAM** on Simulator.

## Watch the demo with Xcode alone

Double-click [Preview Castle.command](../Preview%20Castle.command) in Finder. The first build may take a minute. Once Xcode and the simulator are installed, the preview works offline. It uses the Python supplied with Xcode and skips all renderer downloads, provider accounts and Mac pairing.

1. On **Portfolio**, tap the featured film. The eight simulated holdings gained $440.89 on October 31, 2025. Amazon alone added $512.64.
2. Open **Reels → Replays** to compare four edits. **Transcript** shows the chapters and sources.
3. Choose **New reel → Visual style**, then **Play sample**. Under **Voice & length**, listen to Heart or Michael. Back on **Reels**, tap **Add reference** to import a local clip or still for on-device analysis.
4. Try **Settings → About → Test the format** for the video versus headlines exercise.

**Offline** in Settings is expected on a fresh preview. You can close Terminal after launch. Both launchers keep the same app data. Preview leaves existing pairings alone, so a previously paired phone can still reconnect to a running companion. For a clean demo, choose an unused simulator below.

You can also open [CastleAM.xcodeproj](CastleAM.xcodeproj) in Xcode, select the **CastleAM** scheme and an iPhone Simulator, then press **⌘R**.

## Create a new reel

1. Install **uv**, **Node.js 18 or newer with npm**, and **Google Chrome**. With Homebrew, use `brew install uv node` and `brew install --cask google-chrome` for any missing tools. The launcher also recognizes Chromium in Applications or your home Applications folder. To choose another compatible browser, set `CHROMIUM` to the absolute path of its executable.
2. Double-click [Run Castle.command](../Run%20Castle.command) with an internet connection. It sets up Python 3.12 in `.venv`, installs the Python and renderer packages, then downloads and verifies about 354 MB of [Kokoro narration files](../server/AUDIO.md). The default folder is `../sound/timed` relative to the repository. Set `KOKORO_DIR` before launch to use another folder.
3. Look for **Settings → Mac companion → Connected locally**. For a recording or a demo without accounts, use **Market data → Amazon earnings** and leave **Astra direction** off.
4. Open **Reels → New reel**, choose a style, voice and length, then tap **Create reel**. Tap **Your reel is ready** to play it. Find it again in **Reels → My reels**.

Keep the Mac awake and Terminal open for new films and scheduled morning briefs. **Control-C** stops the companion started in that window. Opening the launcher again reuses a healthy companion and leaves it running.

For optional online features, open [Save Castle API Key.command](../Save%20Castle%20API%20Key.command) once per provider. The hidden prompt saves the credential to your macOS Keychain. Keep keys out of chat, source files and screenshots. Stop and reopen the companion after replacing a key. [Massive](../server/MARKET.md) supplies **Latest close** after you tap **Refresh prices & news**. [Gemini](../server/INSPIRE.md) analyzes public YouTube references. **Astra direction** can use a signed-in Codex CLI for camera choices. The launcher installs no provider credentials or login items.

## Prepare a quiet morning update

On the paired simulator, choose **Settings → Morning brief → Prepare on Mac**. Leave **Daily reminder** off for a quiet render and tap **Save schedule**. Check the next edition and watch for a warning if the Mac is disconnected. The companion starts ten minutes before the chosen time on an awake Mac. This schedule is separate from the window for app switching.

For [daily iPhone delivery](../docs/MORNING.md#get-a-fresh-personal-reel-each-morning), choose a private folder through [Share iPhone Briefs.command](../Share%20iPhone%20Briefs.command). To transfer just one reel use [Prepare iPhone Brief.command](../Prepare%20iPhone%20Brief.command). These tools handle verified personal closes and keep the pairing token on the Mac.

## Choose a simulator or run from Terminal

The launcher prefers a booted iPhone, then one already starting up, then an iPhone 17e. It leaves other devices alone. From the repository root, run either launcher. To target a specific simulator, replace the placeholder with its identifier from the list.

```sh
xcrun simctl list devices available
CASTLE_DEVICE_ID="YOUR-IPHONE-UDID" ./Preview\ Castle.command
```

For the paired app, substitute `./Run\ Castle.command`. If a downloaded archive lost the executable flags, use `/bin/zsh -f "Preview Castle.command"` or `/bin/zsh -f "Run Castle.command"` from the repository root.

## Reconnect

If the paired app shows **Offline**, reopen **Run Castle.command** and use the circular arrow beside **Mac companion** in Settings. If the local port is busy, stop an older Castle session in its own Terminal window. The [companion](../server/BRIDGE.md) listens only on `127.0.0.1:58271`. The full launcher verifies the private file at `~/Library/Application Support/CastleAM/token` and copies it to this app’s simulator container. Keep that file private. There’s no need to paste a token or reset the phone.
