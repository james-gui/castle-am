# Castle AM

**Amazon added $512.64. Why did the portfolio gain only $440.89?**

Castle turns the biggest changes in your account into a short, narrated video. The October 31 replay answers that question in 35 seconds. Tap the daily gain to check all eight contributions or open the transcript to trace a claim to its source.

**Before the first scroll.** When you reach for Instagram, Castle can switch you into one portfolio reel. Leave early and the next app on your list resumes the same story. Finish it and the switch stays quiet for the rest of the day.

[Watch the 59-second switch](docs/Before-the-scroll.mp4?raw=true) · [Set up an iPhone](docs/MORNING.md) · [Full product demo](docs/Castle-AM-demo.mp4?raw=true) · [Demo guide](docs/DEMO.md)

For an offline walkthrough, open [docs/Watch.html](docs/Watch.html) in a browser after extracting the source. It includes the app switch, the full demo and the original reel with clickable chapters.

<img src="docs/assets/portfolio.png" width="252" alt="Portfolio balance, history and daily gain"> <img src="docs/assets/impact.png" width="252" alt="Daily impact with Amazon's gain and the other seven stocks' loss"> <img src="docs/assets/brief.png" width="252" alt="Amazon packages moving through a warehouse in the narrated reel">

## Try Castle AM

| Goal | What to open | What you need |
| --- | --- | --- |
| Test the switch on an iPhone | [CastleAMPhone scheme and Shortcuts steps](docs/MORNING.md) | Xcode, an Apple Account and your own phone. A Personal Team is sufficient for a short demo. |
| Try the complete historical replay | [Preview Castle.command](Preview%20Castle.command) | Xcode and an iPhone simulator running iOS 17 or later |
| Create new videos | [Run Castle.command](Run%20Castle.command) | Xcode, uv, Node.js with npm, Chrome or Chromium, internet for first setup |
| Use current market data or analyze a public Short | [Save Castle API Key.command](Save%20Castle%20API%20Key.command) | A suitable Massive or Gemini account for the selected feature |

Download the repository and double-click the launcher in Finder. The preview includes four fully narrated films, the charts, the reference importer, the share extension and a recall test. New films run on a paired Mac. No paid Apple membership is needed for the simulator. See [setup and troubleshooting](ios/RUN.md) or open the [Xcode project](ios/CastleAM.xcodeproj).

## What earns a place in the reel?

The member owns a fixed, simulated number of shares in eight companies. Every dollar shown comes from the same set of closing prices. A small position with a big percentage move can matter less to this person than a large position with a quiet day.

1. **Find the biggest effects.** Multiply each share count by the change in its closing price. Rank by absolute dollar contribution and keep the sign. The first chapter goes to the largest contributor, even on a day with no qualifying news.
2. **Check the reporting.** Latest close uses [Massive](server/MARKET.md). Castle matches issuer tags and company names, removes duplicates and looks for a recent, attributable action or filing about a leading position. A story supplies context. It cannot establish why someone bought or sold. When no report qualifies, Castle explains the move using prices and position size.
3. **Keep the ending auditable.** A full reel covers up to two movers and combines the rest. Every holding stays available under Daily impact. In the replay, Amazon added $512.64 and Tesla added $197.52. The other six lost $269.27. That leaves a gain of $440.89 and a closing balance of $44,278.65.

The bundled story uses [historical closes](server/replay.LICENSE) and [Amazon’s quarterly results](https://www.sec.gov/Archives/edgar/data/1018724/000101872425000121/amzn-20250930xex991.htm). AWS earned roughly 66% of operating profit on 18% of revenue. The film illustrates that contrast with cloud servers and coins. Captions, voice and scene timing come from the same script.

## Let the member set the style

<img src="docs/assets/reels.png" width="240" alt="Reels library with a New reel button"> <img src="docs/assets/reference.png" width="240" alt="Pulse selected in the compact New reel sheet"> <img src="docs/assets/remix.png" width="240" alt="The same Amazon impact in the custom Ticker tape cut">

Choose **Reels → New reel** to change the narrator, length or style. Add [Pulse](docs/assets/Pulse.mp4?raw=true) from Photos to try an original reference. The iPhone estimates color, movement and pace. It sends rendering choices to the Mac. The text and figures come from the portfolio. The Mac draws each scene, records the narration and encodes a vertical MP4. A signed-in Codex CLI can optionally suggest camera moves.

Public YouTube analysis needs Gemini access and credit. Instagram and TikTok links can be saved with a manual style. Import a permitted local video for automatic measurements without a provider account. [Reference guide](server/INSPIRE.md)

## Meet the member in the morning

<img src="docs/assets/morning-switch.png" width="244" alt="Choosing morning hours and Instagram"> <img src="docs/assets/morning-playing.png" width="244" alt="A narrated Amazon scene with no seek slider"> <img src="docs/assets/morning-resume.png" width="244" alt="Resume the same reel with 28 seconds left">

Tap the sunrise on Portfolio. Set a window, choose the apps in Apple Shortcuts and use **Check morning brief**. The default watch has pause and mute. **Finish later** saves the position. There’s no fast-forward. A timed skip is opt-in. Once the last frame plays, Castle can return to the originating app. iOS always lets the member leave or disable the trigger.

For a fresh update, **Prepare on Mac** can run without a notification. The companion needs an awake Mac. The standalone phone checks a private folder for the new film and its matching portfolio. A local notification and the iOS share sheet remain available. Keep personal editions private. [Setup, delivery and limits](docs/MORNING.md)

## Would someone remember more?

Try **Settings → Test the format**. Participants are randomly assigned a reel or headlines with the same facts, then answer three questions. Compare the fraction of all participants in each group who get all three right. Count exits, track time and check next-day recall before making a product decision. The app includes a local pilot. No participant results are claimed. [Study design](docs/EVALUATION.md)

### Explore the project

- [Native architecture](ios/README.md), [companion API](server/BRIDGE.md), [audio](server/AUDIO.md) and [verification](docs/TESTING.md)
- [Product decisions and tradeoffs](docs/DECISIONS.md)
- [Earlier browser experiments](WEB.md) with editable holdings, a 100-stock example, an attachment preview and a simulated first-open interruption
