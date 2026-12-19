# Castle AM for iPhone

**CastleFocus** requires iOS 26.5 or later. [Preview Focus.command](../Preview%20Focus.command) builds the standalone edition. Play four [bundled films](Reels/), explore the portfolio, import references and try the [Safari interruption](../docs/FOCUS.md) without a provider account. [Run Focus.command](../Run%20Focus.command) builds the Simulator edition paired to a local Mac for new films. Both use a shared App Group for five extensions and the app.

Apple Screen Time handles installed-app selections. Safari web access uses a separate permission. The [Instagram demo](../docs/Instagram-in-Safari.mp4?raw=true) shows a real Safari → Castle → Safari switch. Installed-app enforcement still needs a signed iPhone test. The [iOS 17 editions](RUN.md#older-ios-17-builds) use the earlier Shortcuts design.

[Build and run](RUN.md) · [Watch the walkthrough](../docs/DEMO.md) · [Set up daily delivery](../docs/MORNING.md)

## Where to start in the code

| Files | Responsibility |
| --- | --- |
| [CastleAM.swift](App/CastleAM.swift), [Library.swift](App/Library.swift), [Models.swift](App/Models.swift) | SwiftUI lifecycle, shared state and persistence |
| [FocusView.swift](Focus/FocusView.swift), [ScreenRules.swift](Focus/ScreenRules.swift), [CastleMonitor.swift](Focus/Schedule/CastleMonitor.swift) | Site choices, Family Controls picker, authorization, named store and daily window |
| [CastleShield.swift](Focus/Shield/CastleShield.swift), [CastleShieldAction.swift](Focus/Action/CastleShieldAction.swift) | Screen Time appearance and iOS 26.5 button response |
| [Safari](Focus/Safari/), [SafariHandler.swift](Focus/SafariHandler.swift) | Approved HTTPS origins, native messages and Safari overlay |
| [FocusLedger.swift](Focus/FocusLedger.swift), [MorningGate.swift](App/MorningGate.swift), [MorningVisit.swift](App/MorningVisit.swift) | One-use handoffs, daily playback state and approved returns |
| [MorningPlayer.swift](App/MorningPlayer.swift) | Linear playback, checkpoints, Finish later and return |
| [PhoneEdition.swift](App/PhoneEdition.swift), [PhoneFolder.swift](App/PhoneFolder.swift), [PhoneStyle.swift](App/PhoneStyle.swift) | Standalone phone import, coordinated Files access and optional style transfer |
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
4. The simulator polls the [companion](../server/BRIDGE.md) over authenticated loopback and caches downloaded films. **Prepare on Mac** starts ten minutes before the daily target while the Mac is awake. A local alert is optional. The six-second test opens an existing film.
5. On a standalone phone, a new morning session can check a chosen folder. Each material update is validated and installed locally. A resumed session keeps its previously saved film ID and timestamp. Voluntary resumes stay in Castle. Safari returns use a fixed site home address. Native shielding offers a fixed app choice or a manual switch.

## References and privacy

The app and extension sample up to 15 frames from the first ten seconds of a movie. Color, edges and frame differences guide editable style suggestions. Camera movement can resemble a cut. Stills use preset timing. The extension queues aggregate measurements or a normalized link and choice. The app retains 30 references at most. **My mix** gives newer entries more weight among the five latest enabled, usable references. Original footage and audio stay out of the film.

Instagram and TikTok links use manual choices. Choosing [YouTube analysis](../server/INSPIRE.md) sends the public URL through the Mac to Gemini. The Mac handles provider credentials. Use the historical replay for shared recordings and keep personal editions private.

## Verification and device limits

From the repository root on macOS 14 or later with Xcode and Python 3.11+, run the [native checks](../tests/native/README.md) and delivery tests.

```sh
python3 -I -B tests/native/check.py
tests/delivery/run.sh
tests/morning/run.sh
tests/phone/run.sh
tests/focus/run.sh
node --test tests/focus-safari/focus.test.mjs
```

These check replay arithmetic, media decoding, Swift and Python compatibility and reminder routing with simulated services. The [Simulator workflow](../.github/workflows/ios.yml) also builds both Focus variants, verifies all five extension bundles and their Simulator entitlements, builds both earlier targets and captures the original app at launch. See [the iOS UI suite](../tests/iosui/README.md) for cross-app tests.

For Focus on a physical iPhone, follow the [hardware checklist](../docs/FOCUS.md#check-a-native-app-on-hardware). For the older standalone build, start with [CastleAMPhone](../docs/MORNING.md#put-it-on-your-own-iphone). Set a unique `CASTLE_ID` in [Config.xcconfig](Config.xcconfig) and select a signing team for that single target. Import links, photos and files inside the app. The phone receives rendered editions and can send a style preset through a folder it shares with the Mac. It has no loopback connection to the Mac, share extension or App Group requirement.

The full scheme’s share extension uses an App Group. Signing that separate configuration for hardware requires provisioning `group.<CASTLE_ID>.inbox` for both `CastleAM` and `CastleShare`. On-demand Mac rendering, price refresh and optional Gemini analysis use the paired simulator.
