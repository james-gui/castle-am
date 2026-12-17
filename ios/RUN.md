# Run Castle AM on a Mac

Double-click **[Run Castle.command](../Run%20Castle.command)** in Finder. A Terminal window builds the native app, opens the simulated iPhone and pairs it with the Mac. In **Settings**, look for **Mac companion → Connected locally**.

Open **Reels** to play the included films. To make a reel without provider accounts, choose **Settings → Market data → Amazon earnings**, switch off **Astra direction**, then open **Studio**. The replay uses historical prices and simulated holdings.

Keep the Mac awake and Terminal open for new films and scheduled morning briefs. **Control-C** in that window stops the companion it started. A second launch reuses a healthy companion and leaves it running. Reinstalling the app preserves the simulator’s data.

## First launch on a new Mac

1. Open full Xcode, finish setup and install an iOS 17 or newer iPhone simulator.
2. Install uv, Node.js with npm, and Google Chrome. With Homebrew, run `brew install uv node` and `brew install --cask google-chrome` for any missing tools. You can also set `CHROMIUM` to a compatible browser executable.
3. Launch with an internet connection. The script prepares Python 3.12 in `.venv`, installs the pinned Python requirements and any missing renderer packages, then downloads and verifies about 354 MB of [Kokoro voice files](../server/AUDIO.md) in `../sound/timed` relative to the repository. Set `KOKORO_DIR` to use another directory.

The latest close uses [Massive](../server/MARKET.md). Public YouTube analysis uses [Gemini](../server/INSPIRE.md). Astra direction uses the Mac’s signed-in Codex CLI when available. The launcher installs no API credentials or login items.

## Choose a simulator

The launcher prefers an already booted iPhone, then an iPhone 17e. To choose a specific phone, run these commands from the repository root and replace the placeholder with an iPhone’s identifier.

```sh
xcrun simctl list devices available
CASTLE_DEVICE_ID="YOUR-IPHONE-UDID" ./Run\ Castle.command
```

## Reconnect

If **Settings** shows **Offline**, start the launcher again and tap **Check connection**. If the local port is busy, stop an older Castle session in its own Terminal window. The companion listens only on `127.0.0.1:58271`. The launcher verifies the private file at `~/Library/Application Support/CastleAM/token` against the companion and copies it to this app’s simulator container. Keep that file private. There’s no need to paste a token or reset the phone.
