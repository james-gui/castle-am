# How Castle chooses a story

A member has enough time for a short video before they start scrolling. The useful question is personal. Which holding mattered most to me, what did the company report, and where did my account finish?

## Start with the account

Take October 31, 2025. Three of eight companies rose. The account finished up 1.01%. Amazon gained 9.58%, a much larger number that would be easy to misread as the portfolio return.

| Position | How it affected the member |
| --- | --- |
| 24 Amazon shares | A $21.36 increase per share added $512.64. |
| Tesla | The second-largest absolute dollar move added $197.52. |
| Remaining six | Together they reduced the gain by $269.27, including $144.96 from Meta. |
| All eight | The account moved from $43,837.76 to $44,278.65. |

The difference between an outsized winner and a smaller net gain creates the opening question. A portfolio card anchors the day’s number above the chart. The chart’s three-month return has its own period label. Daily impact remains one tap away. An investor who wants the answer immediately can stop there.

## Decide what to say

**Collect.** For a personal edition, request daily prices and a batch of news from Massive. Require the final two common closes to be consecutive trading sessions. Reject partial stories with unusable dates or source URLs. Match the issuer using both names and tags and keep up to two recent items per holding. Preserve one concrete report when newer commentary would otherwise displace it. The [market guide](../server/MARKET.md) describes freshness and gaps.

**Rank.** Compute the absolute dollars earned or lost for each position. Break a tie using the larger ending value. Keep the original sign for every calculation and every on-screen value. Rank by dollars because a 20% change in a $100 holding matters less to the account than a 1% change in a $10,000 holding.

**Write.** The personal [script builder](../server/brief.py) checks the two largest movers. One recent, attributed report can earn a chapter. A short list of action verbs and exclusions filters guesses, recommendations and ambiguous headlines. This trades coverage for precision. If nothing qualifies, the reel compares the leading position with the rest of the portfolio. Other matched reporting remains available in the app. A source is evidence of what was reported, never proof of what moved the share price.

The historical replay uses a hand-authored earnings comparison that can be checked in a [public filing](https://www.sec.gov/Archives/edgar/data/1018724/000101872425000121/amzn-20250930xex991.htm). The personal feed does not extract new segment margins from arbitrary filings. Adding that capability would require checking the period, units, financial statement and denominators before accepting any figure.

**Scale.** The video has a small number of chapters. The ledger has every position. Quick combines more of the tail, while Full usually gives a second mover its own explanation. The [earlier browser experiment](../WEB.md) exercises 100 holdings and editable weights. The native app has eight fixed positions. For a larger book, I would also aggregate by issuer and sector to catch a broad selloff, then compare those explanations against individual movers.

## Personalize the delivery

A reference controls presentation. Measured color, motion, edge density and cuts produce editable settings. Saved styles influence a small family of original renderers. The system cannot reproduce an arbitrary creator’s animation. A single static image contributes color and detail only. The iPhone share extension can also receive a URL. Each provider path has [different inputs and limitations](../server/INSPIRE.md).

Local speech determines scene boundaries. Original objects, charts and captions are drawn against that clock. An optional Codex session picks from bounded camera and layout choices using generic scene prompts. Prices, source text, API keys and original clips stay out of that step. This makes an offline replay practical and lets a reviewer trace the same amount across the chart, speech, captions and transcript.

### Why interrupt a scroll?

A message is easy to leave unread. **Morning focus** puts a short portfolio reel at the point where a member opens a chosen app or site. In [the working Safari example](Instagram-in-Safari.mp4?raw=true), tapping **Watch brief** opens Castle. The first frame answers how the account did. The player shows how much time is left and offers to return after the final frame.

A pause or a different app preserves progress across launches. Completion is recorded before the return, which prevents a loop. The member can leave or turn off the rule. A playback failure offers a way out. Playback alone cannot establish attention. Keep this interruption only if members remember more and still want to use it.

The [native app design](FOCUS.md#check-a-native-app-on-hardware) uses an Apple Screen Time shield with a button. It still needs a signed device test. The browser extension works on permitted websites. Both require the owner's choices. Castle cannot insert a reel into Instagram's feed.

Rendering can run without sending an alert. The standalone app can receive updates through a private folder from an awake Mac. It checks a saved close when delivery is slow. A production service would need consent, secure device delivery, market-data rights and a renderer that works when the Mac sleeps.

## What would change the decision?

The premise fails if people finish the video and remember the stock return as their own. It also fails if extra time or unwanted reminders make them stop opening the update. The [built-in trial](EVALUATION.md) starts with three recall questions and counts early exits. A follow-up would test next-day memory and voluntary use across several market conditions before choosing a default.
