# Castle AM

**Amazon added $512.64. Why did the portfolio gain only $440.89?**

Castle turns the biggest changes in your account into a short, narrated video. The October 31 replay answers that question in 35 seconds. Tap the daily gain to check all eight contributions or open the transcript to trace a claim to its source.

Open Instagram Reels in Safari and Castle can pause it for **one portfolio update**. Put the phone down five seconds in and the next visit offers to resume the same film. Watch to the end and the sites you chose stay unlocked for the day.

[Watch Instagram in Safari → Castle → Instagram](docs/Instagram-in-Safari.mp4?raw=true) · [Try it on a Mac](docs/FOCUS.md) · [Portfolio demo](docs/Castle-AM-demo.mp4?raw=true) · [Demo guide](docs/DEMO.md)

<img src="docs/assets/instagram-gate.png" width="247" alt="The Castle AM Safari extension pauses a selected site"> <img src="docs/assets/instagram-player.png" width="247" alt="A narrated Amazon scene with a countdown"> <img src="docs/assets/instagram-resume.png" width="247" alt="Safari asks to resume the unfinished update">

The 58-second recording shows Instagram’s website on an iPhone 14 Simulator, with the original narrated replay audio restored. A [second test on Hacker News](docs/Safari-to-Castle.mp4?raw=true) shows **Finish later** and a reload after completion. The separate Screen Time implementation for installed apps needs a signed iPhone test. The Simulator let us choose categories and open apps without showing a shield. Castle Focus uses no Shortcuts.

## Try Castle AM

| Goal | What to open | What you need |
| --- | --- | --- |
| Watch the demo offline | [Watch.html](docs/Watch.html) in the extracted source | A browser. Three films have clickable chapters. |
| Try a real app switch | [Preview Focus.command](Preview%20Focus.command) | Xcode and an iPhone Simulator with iOS 26.5 or later. [Allow the Safari extension](docs/FOCUS.md#try-it-in-simulator). |
| Share clips and make new reels | [Run Focus.command](Run%20Focus.command) | The same Simulator, uv, Node.js with npm, Chrome or Chromium and internet for setup |
| Refresh prices or analyze a public Short | [Save Castle API Key.command](Save%20Castle%20API%20Key.command) | A suitable Massive or Gemini account for the selected feature |

Keep the whole repository together and double-click a launcher in Finder. The preview includes four narrated films, charts, local media measurements, a share extension and a recall exercise. The paired build adds the Mac renderer. No paid Apple membership is needed for either Simulator build. See [running Castle](ios/RUN.md) or [the Xcode project](ios/CastleAM.xcodeproj).

<img src="docs/assets/portfolio.png" width="252" alt="Portfolio balance and daily gain"> <img src="docs/assets/impact.png" width="252" alt="Amazon's gain versus the other seven positions"> <img src="docs/assets/brief.png" width="252" alt="Amazon packages in a warehouse">

## What earns a place in the reel?

The member owns a fixed, simulated number of shares in eight companies. Every dollar shown comes from the same set of closing prices. A small position with a big percentage move can matter less to this person than a large position with a quiet day.

1. **Find the biggest effects.** Multiply each share count by the change in its closing price. Rank by absolute dollar contribution and keep the sign. The first chapter goes to the largest contributor, even on a day with no qualifying news.
2. **Check the reporting.** Latest close uses [Massive](server/MARKET.md). Castle matches issuer tags and company names, removes duplicates and looks for a recent, attributable action or filing about a leading position. A story supplies context. It cannot establish why someone bought or sold. When no report qualifies, Castle explains the move using prices and position size.
3. **Keep the ending auditable.** A full reel covers up to two movers and combines the rest. Every holding stays available under Daily impact. In the replay, Amazon added $512.64 and Tesla added $197.52. The other six lost $269.27. That leaves a gain of $440.89 and a closing balance of $44,278.65.

The bundled story uses [historical closes](server/replay.LICENSE) and [Amazon’s quarterly results](https://www.sec.gov/Archives/edgar/data/1018724/000101872425000121/amzn-20250930xex991.htm). AWS earned roughly 66% of operating profit on 18% of revenue. The film illustrates that contrast with cloud servers and coins. Captions, voice and scene timing come from the same script.

## Let the member set the style

<img src="docs/assets/reels.png" width="240" alt="Reels library with a New reel button"> <img src="docs/assets/reference.png" width="240" alt="Pulse selected in the compact New reel sheet"> <img src="docs/assets/remix.png" width="240" alt="The same Amazon impact in the custom Ticker tape cut">

On the paired simulator choose **Reels → New reel**. In the standalone preview use **Reels → Morning style**. Share [Pulse](docs/assets/Pulse.mp4?raw=true) from Photos or add a permitted clip in Castle. The iPhone estimates color, movement and pace. A mix can draw on five enabled references. The Mac uses those settings and the member’s portfolio to draw new scenes, record narration and encode a vertical MP4. A signed-in Codex CLI can optionally suggest camera moves.

Public YouTube analysis needs Gemini access and credit. Instagram and TikTok links can be saved with a manual style. Import a permitted local video for automatic measurements without a provider account. [Reference guide](server/INSPIRE.md)

## Meet the member in the morning

Tap the sunrise on Portfolio to set hours and choose apps or Safari sites. A Safari visit opens the player after a tap and any system confirmation. A native Screen Time shield has its own **Watch brief** button. The player has pause and mute. **Finish later** saves progress. No scrubbing or ordinary skip is available in this flow. The owner can disable the rule at any time.

For a fresh update, **Prepare on Mac** can run without a notification. Keep the companion awake. The standalone app can check a private folder for a new film and its matching portfolio. [Morning setup and delivery](docs/MORNING.md)

## Would someone remember more?

Try **Settings → Test the format**. Participants are randomly assigned a reel or headlines with the same facts, then answer three questions. Compare the fraction of all participants in each group who get all three right. Count exits, track time and check next-day recall before making a product decision. The app includes a local pilot. No participant results are claimed. [Study design](docs/EVALUATION.md)

### Explore the project

- [Native architecture](ios/README.md), [companion API](server/BRIDGE.md), [audio](server/AUDIO.md) and [verification](docs/TESTING.md)
- [Product decisions and tradeoffs](docs/DECISIONS.md)
- [Earlier browser experiments](WEB.md) with editable holdings, a 100-stock example, an attachment preview and a simulated first-open interruption
