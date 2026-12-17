# Castle AM for iPhone

Castle AM runs on iOS 17 and later. Offline, you can explore the portfolio, play four [bundled films](Reels/) and analyze local media. **Play sample** shows a prerecorded example of the selected style. **Create reel** sends your settings from iPhone Simulator to the Mac for a new render.

See [Run Castle AM](RUN.md) for setup and the [walkthrough](../docs/DEMO.md) for a demo without provider accounts.

## Where to start in the code

| Files | Responsibility |
| --- | --- |
| [CastleAM.swift](App/CastleAM.swift), [Library.swift](App/Library.swift), [Models.swift](App/Models.swift) | SwiftUI lifecycle, Shortcuts, shared state and persistence in UserDefaults |
| [Portfolio.swift](App/Portfolio.swift), [Charts.swift](App/Charts.swift) | Balance history, position details and daily contributions |
| [Reels.swift](App/Reels.swift), [Player.swift](App/Player.swift) | Library, AVPlayer, chapter seeking, source links and MP4 sharing |
| [Studio.swift](App/Studio.swift), [AddReference.swift](App/AddReference.swift) | Voice samples, editing controls and reference library |
| [ShareViewController.swift](Share/ShareViewController.swift), [Measure.swift](Share/Measure.swift), [Inbox.swift](Shared/Inbox.swift) | Share extension, media sampling, URL normalization and App Group queue |
| [Settings.swift](App/Settings.swift), [Companion.swift](App/Companion.swift) | Market selection, local notifications and authenticated requests to the Mac |
| [Comparison.swift](App/Comparison.swift) | Randomized [video versus headlines pilot](../docs/EVALUATION.md) with opt-in totals held in memory |

## From closing prices to a film

1. [Market calculations](../server/market.py) multiply closing prices by fixed, simulated share counts for eight companies. The [October 31, 2025 replay](../server/replay.json) pairs historical prices with public disclosures. Amazon added $512.64 to a portfolio that gained $440.89. **Latest close** uses [Massive](../server/MARKET.md) daily prices and news. Check the date and any stale-data notice.
2. [The script builder](../server/brief.py) ranks moves by absolute dollar impact. The replay uses a fixed Amazon earnings story. The personal edition applies rules to select relevant headlines. Reporting alone cannot explain why a price moved.
3. The [Mac renderer](../server/studio.py) synchronizes captions with [Kokoro narration](../server/AUDIO.md). Optional [Astra direction](../server/director.py) asks Codex for camera choices using generic scene descriptions, with a local fallback. Chromium draws the scenes. FFmpeg encodes the vertical H.264/AAC movie. Each reel includes a cover and chapter manifest.
4. The simulator polls the [companion](../server/BRIDGE.md) over authenticated loopback and caches downloaded films. iOS schedules reminders locally. The companion aims to render ten minutes early while the Mac is awake. The six-second preview opens an existing film.

## References and privacy

The app and extension sample up to 15 frames from the first ten seconds of a movie. Color, edges and frame differences guide editable style suggestions. Camera movement can resemble a cut. Stills use preset timing. The extension queues aggregate measurements or a normalized link and choice. The app retains 30 references at most. **My mix** gives newer entries more weight among the five latest enabled, usable references. Original footage and audio stay out of the film.

Instagram and TikTok links use manual choices. Choosing [YouTube analysis](../server/INSPIRE.md) sends the public URL through the Mac to Gemini. The Mac handles provider credentials. Use the historical replay for shared recordings and keep personal editions private.

## Verification and device limits

From the repository root on macOS 14 or later with Xcode and Python 3.11+, run the [native checks](../tests/native/README.md) and delivery tests.

```sh
python3 -I -B tests/native/check.py
tests/delivery/run.sh
```

These check replay arithmetic, media decoding, Swift and Python compatibility and reminder routing with simulated services. The [Simulator workflow](../.github/workflows/ios.yml) also builds both targets, checks the inbox and recall scoring, installs the app and captures launch.

For a physical iPhone, set a unique `CASTLE_ID` in [Config.xcconfig](Config.xcconfig). Sign `CastleAM` and `CastleShare` with the same Apple development team and provision `group.<CASTLE_ID>.inbox` for both. Run the [CastleAM scheme](CastleAM.xcodeproj/) on the phone. Test App Group delivery by sharing a clip from Photos and reopening Castle. Signed phones support offline features. Mac rendering, market refresh and Gemini require the paired simulator.
