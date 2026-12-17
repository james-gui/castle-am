# Early browser experiments

The [current iPhone app](README.md) has a different portfolio and renderer. These local prototypes exercise alternate delivery ideas, editable holdings and larger portfolios. Open the HTML files in a browser from a local copy.

- [Reel inbox for mobile browsers](ios/WEB.md) explores importing references and remixing an existing story.
- [Desktop studio](index.html) compares a shareable attachment with a simulated first-open interruption. Try the 100-stock portfolio to inspect the grouping logic or edit the holdings to explore another mix.

## Original desktop studio

**Open [index.html](index.html) and press Play with sound.** No install, sign-in or API key is required. The portfolios are hypothetical. The closing prices and announcements come from a fixed October 2025 replay. No message is sent and no account is connected.

![Castle AM showing the sample portfolio, player and chapter controls](preview.jpg)

## Four cuts to try

| Watch | What to notice |
| --- | --- |
| [Amazon in 18 seconds](media/quick.mp4) | One company, one comparison and one closing calculation. My candidate for a daily message. |
| [The same day in 30 seconds](media/amazon.mp4) | The account gains $446. How did Amazon alone add $479? The longer version gives the question time to land. |
| [The same three stocks on Tuesday](media/tuesday.mp4) | The parcel gives way to an office building. Amazon's staffing announcement and Microsoft's cloud agreement replace Friday's earnings story. |
| [100 stocks in 39 seconds](media/broad.mp4) | A hundred colored tiles show the direction of every position. Three companies get chapters. The remaining 97 still affect the result. |

**My recommendation** is to send one short, private briefing on mornings with a meaningful update. Offer the full explanation and the sources on demand. Keep First Open optional. A forced interruption could quickly become a reason to disable the service.

## Try changing the inputs

- **3 stocks** starts with $5,000 in Amazon, $3,000 in Alphabet and $2,000 in Microsoft. Choose **Oct 31** and then Tuesday or Thursday. The dollar amounts reset at the beginning of each interval, so these are independent replays.
- **100 stocks** loads a $10,000 example for the full week. Use **Why these stories?** to inspect eligibility. **See all 100 holdings** opens a searchable ledger. Sort it by biggest move or filter it to the companies with reports.
- **Edit holdings** accepts a table, CSV or hand-entered dollar amounts. Try the bundled restaurant, energy and chip portfolios. Change an amount and build again. Each amount represents starting market value in US dollars. Repeated symbols combine. GOOG and GOOGL keep their individual returns and share one issuer story.
- **Quick** switches to a single company and an abbreviated opening and recap. **Full** restores the automatic selection. The settings button offers a slower voice, captions and a music toggle. Select a chapter, swipe vertically, scrub or select a sentence in **Transcript**.
- **iMessage** previews a video attachment. **First Open** simulates the first morning launch of Instagram. Skip it and try again on the same morning. The second attempt passes through. A price-only update also passes through. The phone preview and the on-screen demo have separate session state.
- **Save MP4** uses the browser's H.264 and AAC encoders. The file includes holdings, weights and balances. Treat it as private. For a phone test, read [the local preview instructions](BUILD.md#phone-preview).

## Why these stories

The selection starts with a question a member can check. Which holding changed my balance the most?

1. Compute each position's price contribution using its starting dollars multiplied by the percentage change in its own closing price. Keep positive and negative amounts. Use unrounded values for the account total. Round speech to dollars and most ledger values to cents.
2. Match only announcements available within the selected interval. An after-close report enters the next trading session. Remove duplicate URLs and use the latest matching announcement per issuer. Keep earlier items in the source drawer.
3. Put the largest absolute dollar contribution first. When it lacks a matching announcement, show the observed prices and say that no report was matched. A company filing supplies context. Price movements alone cannot establish causality.
4. For remaining reports, require a move of at least $5 per $10,000 of starting balance or a weight of at least 10%. Prefer distinct topics before reusing the same one. Include up to three companies. Measure the assembled narration and drop the last story if the video exceeds 42 seconds. The threshold and time budget are prototype choices to test.
5. Include every holding in the closing balance. Small portfolios keep their individual rows. Larger ones combine the remainder in the video and keep every row in the app. The coverage percentage uses the sum of absolute dollar changes, so gains and losses cannot cancel each other out in its denominator.

In the large example, Amazon added $75.86, Meta subtracted $69.49 and Chipotle subtracted $66.89. Chipotle started at 2.9% of the portfolio. Its price fell about 23% during the week, enough to earn a chapter ahead of several larger positions. The other 97 holdings added $41.18. The account ended $19.33 lower. Independently rounded rows can differ from the total by a cent.

## What makes the video practical

The same animation can serve every reader who owns a company. A reviewed event supplies the story, figures, source and animation type. Position sizes, returns, shot order, narration and the closing calculation are composed on the device. Each clip is timed to the voice. The renderer uses an original vector scene, a small audio library and a shared clock for captions, the browser player and both MP4 encoders. A new viewer does not require a new generative-video request.

A production experiment could use a licensed feed, issuer matching and a model to draft concise explanations. Keep return calculations separate, require source-backed numbers and review claims before publishing a story. New material event types need appropriate illustrations. A future urgent-event rule should be evaluated independently for news that merits attention before a share price reacts.

## Test whether it works

Use **Compare with headlines** to practice with the same portfolio. This is a demonstration of a test, with no analytics service or reported study results.

For a real study, assign first-time members at random to headlines, the quick video or the fuller cut. Hold the portfolio, news window and underlying facts constant across arms. Where the full cut contains more companies, score the questions shared by all three arms. Balance the assignment by portfolio size and prior checking frequency.

- **Primary outcome** — Of all members assigned, how many can correctly identify the largest dollar mover and explain one company fact? Include skips and nonresponses in the denominator. Ask again the next morning.
- **Clarity check** — Can they distinguish the stock return from the company's business metric? For Amazon, 9.58% describes Friday's share-price move. The 18% figure is the cloud share of quarterly sales.
- **Engagement** — Compare voluntary opens over the next seven days, completion and replays. Measure time to a correct answer. Separate autoplay from a deliberate play.
- **Guardrails** — Track opt-outs, skipped interruptions and false beliefs about price causation. Run the delivery experiment separately so a forced first open cannot inflate perceived interest in the video.

Choose the shorter cut if recall is comparable and the time cost is lower. Use the extra animation only if it buys understanding or repeat voluntary use.

## Sources and limits

The replay covers six closes for 499 symbols, plus cash, and 13 selected announcements across 11 issuers. A missing announcement means this small archive has no match. The samples do not reproduce an index. Price changes assume fractional holdings and no trading, taxes, fees or additional cash distributions. There is no live brokerage, news or Instagram connection.

The source drawer contains direct links to every matched release and the closing-price dataset. The Amazon comparison uses [Amazon's third-quarter SEC exhibit](https://www.sec.gov/Archives/edgar/data/1018724/000101872425000121/amzn-20250930xex991.htm). AWS provided 18.3% of sales and 65.6% of reported operating profit. Two special charges reduced total operating profit. [Meta's report](https://investor.atmeta.com/investor-news/press-release-details/2025/Meta-Reports-Third-Quarter-2025-Results/default.aspx) explains the non-cash tax charge. [Chipotle's release](https://newsroom.chipotle.com/2025-10-29-CHIPOTLE-ANNOUNCES-THIRD-QUARTER-2025-RESULTS) distinguishes sales across all locations from sales at comparable restaurants.

The [price archive](https://huggingface.co/datasets/mospira/sp500-daily-candles-2025) supplies the closes. Cross-check the featured moves in the historical tables for [Amazon](https://chartexchange.com/symbol/nasdaq-amzn/historical/), [Microsoft](https://chartexchange.com/symbol/nasdaq-msft/historical/), [Alphabet](https://chartexchange.com/symbol/nasdaq-googl/historical/), [Meta](https://chartexchange.com/symbol/nasdaq-meta/historical/) and [Chipotle](https://chartexchange.com/symbol/nyse-cmg/historical/). See [BUILD.md](BUILD.md) for the code, tests, licenses and reproduction steps.
