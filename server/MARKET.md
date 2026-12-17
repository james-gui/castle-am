# Castle AM market data

The personal and demonstration editions use the same calculation code. Only the positions are simulated. A fixed number of shares in each company makes every change traceable to a closing price. This is price performance in USD. The account has no trades, taxes, fees, cash distributions or currency conversion.

## Run locally

The market module uses only the Python standard library on macOS. From the repository root run the following.

```sh
python3 -m server.market --historical
python3 -m unittest server.test_market
python3 -m server.market
```

The first two commands require no credentials or network. The last command requests a personal edition from Massive and prints only its dates, status and counts. Allow a little over a minute for the first data fetch. A Mac that already has the daily bars can normally refresh news in one request. The default cache is `~/Library/Caches/CastleAM/market`. It is separate from the workspace. The app can read `snapshot.json` there.

The local process looks for an existing `MASSIVE_API_KEY` environment variable, then checks the user’s macOS Keychain. Castle’s original setup named this item `com.jamesgui.castleam.benzinga`. It holds a **Massive** key. To save or replace it privately, run the following command in Terminal and type the key only at the hidden prompt. Keep the final flag at the end.

```sh
/usr/bin/security add-generic-password -U -a "$USER" -s com.jamesgui.castleam.benzinga -l "Castle AM — Benzinga" -T "" -w
```

Keychain may prompt for access on refresh. Check that permission before relying on an unattended run. The service uses the [documented Authorization header](https://massive.com/docs/rest/quickstart), verifies TLS, and rejects redirects. No key goes into the URL, generated edition, logs, iPhone app or repository.

## Local API

```python
from server.market import MarketError, cached, historical, snapshot

replay = historical()  # Bundled October 2025 data, explicitly labeled.
previous = cached()    # No I/O outside the cache. None before the first successful fetch.
personal = snapshot()  # Run on a worker. Handle MarketError if no prior edition exists.
```

- `snapshot(cache_dir, refresh=True)` requests a news refresh after a one-minute cooldown. Without that flag the same edition is reused for up to an hour. A change in the expected completed session invalidates the cache. Concurrent fetches share a lock. Partial downloads are resumable. The rolling limit of five calls per 61 seconds applies across processes using this cache.
- `asOf` and `previousDate` are aligned trading dates. `fetchedAt` is a UTC timestamp for the fetch or replay build. These three fields serve different purposes. The latest completed day can precede overnight headlines.
- A personal edition requires two consecutive trading closes for its daily change. Castle skips weekends and scheduled exchange holidays, checks both incoming and cached price histories, then checks the final two dates shared by all positions. A gap there leaves the last valid edition in place, marked stale. Without one, the refresh fails. Gaps earlier in the chart are allowed.
- The Mac and offline app read one [full-day closure list](exchange-closures.json). It combines the NYSE Group’s [2025 calendar](https://ir.theice.com/press/news-details/2024/NYSE-Group-Announces-2025-2026-and-2027-Holiday-and-Early-Closings-Calendar/default.aspx), the [additional January 9 closure](https://ir.theice.com/press/news-details/2024/The-New-York-Stock-Exchange-Will-Close-Markets-on-January-9-to-Honor-the-Passing-of-Former-President-Jimmy-Carter-on-National-Day-of-Mourning/default.aspx) and the [2026–2028 calendar](https://ir.theice.com/press/news-details/2025/NYSE-Group-Announces-2026-2027-and-2028-Holiday-and-Early-Closings-Calendar/). Update the list for new years or unscheduled closures and rebuild the app. Short sessions still count as trading days.
- `dates` indexes the portfolio’s `history` in USD and every holding’s `history` in USD per share. The service intersects dates across all eight symbols. Missing observations are never estimated or filled forward. Multiply price by simulated shares, round each position to cents and sum to reconcile `total`. Compare with `previousTotal` to obtain `change`. All percentages, including `weight` and `changePct`, are in percentage points.
- `lead` identifies the largest absolute **dollar** contribution across all eight positions. A company can lead without any news. Each item in `news` includes a company, publisher, UTC timestamp, title and HTTPS source. News adds context and does not establish the cause of a price move. A personal edition keeps only article metadata. Its `summary` is empty.
- A failed refresh can return the previous edition with `stale` set and a `notice`. News feed failures leave usable closes intact with a notice. A missing cache and failed first load raise `MarketError`. The caller should explicitly offer the dated replay in that case. Never label replay or stale data as current.

## Data sources and timing

[Massive custom bars](https://massive.com/docs/rest/stocks/aggregates/custom-bars) supply daily split-adjusted closes over a 372-calendar-day lookback. These are end-of-day aggregates, not live exchange quotes. The UTC date of the documented timestamp matches the session for both older midnight-Eastern bars and bars opening at 9 PM Eastern on the previous calendar day. Refetching daily history after each session lets the service pick up split revisions. [Massive describes the adjustments here.](https://massive.com/knowledge-base/article/is-massives-stock-data-adjusted-for-splits-or-dividends)

Stocks Basic [normally releases daily bars at 8:15 PM Eastern](https://massive.com/knowledge-base/article/on-the-free-basic-plan-when-can-i-pull-the-previous-trading-days-data). The module uses New York time, skips weekends and recognizes [scheduled NYSE full-day closures](https://www.nyse.com/markets/hours-calendars) through 2028. Update the closure table for later years. An unannounced closure or delayed bar causes the service to flag the previous aligned date as stale.

The [Massive news endpoint](https://massive.com/docs/rest/stocks/news) supplies the 500 most recent results in one call. Castle excludes future timestamps and articles older than seven days, matches ticker tags and company names, deduplicates headlines and source URLs, and keeps up to two articles per issuer. A busy news day can leave some companies without a match. The aggregation does not cover all publications. News can have different latency and access rights than prices.

Castle always keeps the newest matching headline for each issuer. The second slot normally goes to the next newest story. A recent company action or quarterly filing can take that slot when it would otherwise be missed. The reel considers the two largest dollar movers and prefers a clearly attributed company action over a routine filing. It names the subject of the report, such as Google when the holding is Alphabet.

## Reproducible presentation edition

The committed [replay](replay.json) uses 209 joint trading sessions from January 2 through October 31, 2025. Its closing prices come from [mospira’s MIT-licensed daily candles](https://huggingface.co/datasets/mospira/sp500-daily-candles-2025). Keep [the license notice](replay.LICENSE) with the data. To regenerate it, pass the original CSV to `python3 -m server.replay /path/to/history.csv`. The builder validates the SHA-256 and final six observations against [the original archive](../assets/quotes.json).

Historical titles and summaries describe public issuer disclosures. Each record links to its original announcement and a time source. For seven US issuers the timestamp is the SEC filing acceptance time in UTC. For the Nvidia investment it comes from Nokia’s announcement. October news spans several weeks. Keep publication dates visible when presenting these stories.

## Personal access and external presentations

The [Massive market data terms](https://massive.com/legal/market-data-terms-of-service) grant individual subscribers personal, non-business use within their plan. Review sections 1, 4, 5 and 8 for provider-specific conditions, data processing, redistribution and retention. The terms allow processing on the user’s behalf within applicable rights. They restrict training, model fine-tuning, independent third-party use, sharing and commercial use. A successful API call does not establish a right to present the data to other people.

Use the bundled replay for an interview, a shared recording, GitHub or a public walkthrough unless the relevant provider grants broader rights. Keep Massive-derived values, headlines, screenshots, audio and video on the subscriber’s device. Keep them out of cloud prompts and external AI services by default. A model can author generic visual instructions with placeholders. Inject numbers and article details locally after generation. When rights end, follow the provider’s retention and deletion rules, including for personal renders and caches. There is no automatic cancellation signal from the API.
