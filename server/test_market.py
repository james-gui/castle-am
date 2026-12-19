"""Offline checks. No Keychain access or HTTP request is allowed by these tests."""

import json
import subprocess
import sys
import tempfile
import unittest
from datetime import datetime, date, timezone
from pathlib import Path
from unittest.mock import patch

from server import brief, market as m

UTC = timezone.utc
NOW = datetime(2026, 12, 17, 3, 0, tzinfo=UTC)
END = date(2026, 12, 16)
DAYS = ["2026-12-14", "2026-12-15", "2026-12-16"]


class Clock(datetime):
    @classmethod
    def now(cls, tz=None):
        return NOW.astimezone(tz)


def bars(symbol):
    rows = []
    for i, day in enumerate(DAYS):
        ts = datetime.fromisoformat(day + "T02:00:00+00:00")
        rows.append({"t": int(ts.timestamp() * 1000), "c": (100 + i)})
    return {"ticker": symbol, "adjusted": True, "results": rows}


def article(key=1, **kwargs):
    row = {
        "id": str(key), "tickers": ["AMZN"], "title": f"Amazon update {key}",
        "article_url": f"https://example.org/story-{key}", "published_utc": "2026-12-16T23:00:00Z",
        "publisher": {"name": "Example"},
    }
    return {**row, **kwargs}


def fixture_request(key, endpoint, options):
    if endpoint == "/v2/reference/news":
        return {"status": "OK", "results": [article()]}
    return bars(endpoint.split("/")[4])


class MarketTests(unittest.TestCase):
    def test_offline_replay_from_another_directory(self):
        result = subprocess.run(
            [sys.executable, "-I", "-B", str(Path(m.__file__).resolve()), "--historical"],
            cwd=self.folder, capture_output=True, check=True, text=True, timeout=15,
        )
        self.assertIn("Historical replay 2025-10-31 8 holdings", result.stdout)
        self.assertEqual(list(self.folder.iterdir()), [])

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.folder = Path(tmp.name)
        self.addCleanup(tmp.cleanup)
        for obj, attr, kwargs in [
            (m, "datetime", {"new": Clock}),
            (m, "_request", {"side_effect": fixture_request}),
            (m, "_key", {"return_value": "test-placeholder"}),
            (m, "_reserve", {}),
        ]:
            patcher = patch.object(obj, attr, **kwargs)
            setattr(self, attr, patcher.start())
            self.addCleanup(patcher.stop)

    def test_no_implicit_network_or_replay(self):
        self.assertIsNone(m.cached(self.folder / "uninitialized"))
        self.assertFalse((self.folder / "uninitialized").exists())
        self._key.side_effect = m.MarketError("Key unavailable.")
        with self.assertRaisesRegex(m.MarketError, "Key unavailable"):
            m.snapshot(self.folder)
        self.assertFalse(self._request.called)

    def test_day_boundary_cutoff_holidays_and_dst(self):
        cases = {
            "2026-12-17T01:14:59Z": "2026-12-15",
            "2026-12-17T01:15:00Z": "2026-12-16",
            "2026-06-11T00:14:00Z": "2026-06-09",
            "2026-06-11T00:15:00Z": "2026-06-10",
            "2026-07-06T08:00:00Z": "2026-07-02",
            "2027-01-04T03:00:00Z": "2026-12-31",
            "2028-04-16T08:00:00Z": "2028-04-13",
        }
        for request_at, expected in cases.items():
            self.assertEqual(m._last_close(m._timestamp(request_at)).isoformat(), expected)

    def test_daily_bar_time_conventions(self):
        # Midnight ET before the change, then 21:00 on the previous Eastern evening.
        samples = ["2026-12-04T05:00:00Z", "2026-12-07T02:00:00Z", "2026-12-08T02:00:00Z"]
        data = bars("AMZN")
        for item, value in zip(data["results"], samples):
            item["t"] = int(m._timestamp(value).timestamp() * 1000)
        days = m._bars(data, "AMZN", date(2026, 12, 7))
        self.assertEqual(days, {"2026-12-04": 100, "2026-12-07": 101})

    def test_bad_bars_cannot_enter_ledger(self):
        for bad in [None, 0, -1, float("nan"), float("inf")]:
            data = bars("AMZN")
            data["results"][1]["c"] = bad
            with self.assertRaises(m.MarketError):
                m._bars(data, "AMZN", END)
        for data in [bars("AAPL"), dict(bars("AMZN"), adjusted=False), {"ticker": "AMZN"}]:
            with self.assertRaises(m.MarketError):
                m._bars(data, "AMZN", END)
        data = bars("AMZN")
        data["results"].append(data["results"][-1])
        with self.assertRaises(m.MarketError):
            m._bars(data, "AMZN", END)

    def test_intersects_dates_instead_of_forward_filling(self):
        prices = {s: dict(zip(DAYS, [1, 3, 2])) for s in m.SHARES}
        prices["JPM"].pop(DAYS[1])
        prices["META"][DAYS[-1]] = 10
        out = m._summary(prices, [], provider="test", fetched=NOW)
        self.assertEqual(out["dates"], [DAYS[0], DAYS[-1]])
        self.assertEqual(out["lead"], "META")
        self.assertAlmostEqual(sum(p["weight"] for p in out["holdings"]), 100, 4)
        self.assertEqual(sum(p["change"] for p in out["holdings"]), out["change"])
        with self.assertRaises(m.MarketError):
            m._summary(prices, [], provider="Massive", fetched=NOW)

    def test_daily_pair_skips_weekends_and_exchange_holidays_only(self):
        for previous, current in [
            ("2026-12-11", "2026-12-14"), ("2026-07-02", "2026-07-06"),
            ("2025-12-31", "2026-01-02"), ("2025-01-08", "2025-01-10"),
        ]:
            prices = {s: {"2025-01-03": 95, previous: 100, current: 102} for s in m.SHARES}
            doc = m._summary(prices, [], provider="Massive", fetched=NOW)
            self.assertEqual((doc["previousDate"], doc["asOf"]), (previous, current))
        for previous, current in [("2026-07-01", "2026-07-06"), ("2026-07-02", "2026-07-03")]:
            self.assertFalse(m._valid_series({previous: 100, current: 102}, date.fromisoformat(current)))

    def test_missing_previous_session_never_overwrites_a_good_edition(self):
        def gap(*args):
            reply = fixture_request(*args)
            if reply.get("ticker") == "JPM":
                reply["results"].pop(-2)
            return reply

        self._request.side_effect = gap
        with self.assertRaises(m.MarketError):
            m.snapshot(self.folder)
        self.assertIsNone(m.cached(self.folder))
        self.assertFalse((self.folder / "JPM.json").exists())
        self._request.side_effect = fixture_request
        with patch.object(m, "_last_close", return_value=date.fromisoformat(DAYS[-2])):
            saved = m.snapshot(self.folder)
        self._request.side_effect = gap
        fallback = m.snapshot(self.folder)
        self.assertTrue(fallback["stale"])
        self.assertEqual((fallback["previousDate"], fallback["asOf"]), tuple(DAYS[:2]))
        self.assertEqual(m._read(self.folder / "snapshot.json"), saved)

    def test_repair_legacy_gap_in_snapshot_and_ticker_cache(self):
        good = m.snapshot(self.folder)
        invalid = dict(good, previousDate="2026-12-11", dates=["2026-12-10", "2026-12-11", DAYS[-1]])
        m._write(self.folder / "snapshot.json", invalid)
        m._write(self.folder / "JPM.json", {"forDate": DAYS[-1], "history": {DAYS[0]: 100, DAYS[-1]: 102}})
        self.assertIsNone(m.cached(self.folder))
        self._request.reset_mock()
        self.assertEqual(m.snapshot(self.folder), good)
        self.assertEqual(self._request.call_count, 2)

    def test_skip_irrelevant_unsafe_duplicate_and_future_headlines(self):
        clean = article(1)
        payload = {"results": [
            None, {}, clean, article(1), article(2, article_url=clean["article_url"] + "?x=1"),
            article(3, title=clean["title"]), article(4, tickers=["UNRELATED"]),
            article(5, article_url="file:///etc/passwd"), article(6, article_url="https://u:p@a.b"),
            article(7, published_utc="2026-12-25T00:00:00Z"),
            article(8, published_utc="2026-11-15T00:00:00Z"),
            article(9, published_utc="2026-12-16"),
            article(10, tickers=["TSLA", "MSFT"], title="Market recap"),
            article(11, tickers=["GOOG", "MSFT"], title="Google grows faster than Microsoft"),
            article(12, tickers=["AAPL"], title="iPhone &amp; Mac"),
            article(13, article_url="https://example.org?apiKey=dummy"),
            article(14), article(15),
        ]}
        rows = m._articles(payload, NOW)
        self.assertEqual([r["symbol"] for r in rows], ["AMZN", "GOOGL", "AAPL", "AMZN"])
        self.assertEqual(rows[2]["title"], "iPhone & Mac")
        self.assertEqual(rows[-1]["title"], "Amazon update 14")

    def test_keep_newest_headline_and_best_report_for_the_reel(self):
        latest = article(1, title="Could Amazon rally?")
        other = article(2, title="Will Amazon surge?", published_utc="2026-12-16T22:00:00Z")
        report = article(3, title="Amazon launches a service", published_utc="2026-12-16T21:00:00Z")
        older = article(4, title="Amazon opens a new office", published_utc="2026-12-16T20:00:00Z")
        filing = article(5, title="Amazon filed its Form 10-Q", published_utc="2026-12-16T21:30:00Z")
        for candidates in ([latest, other, report], [older, latest, filing, report, other]):
            rows = m._articles({"results": candidates}, NOW)
            self.assertEqual({row["title"] for row in rows}, {latest["title"], report["title"]})
            prices = {s: dict(zip(DAYS, [100, 100, 102 if s == "AMZN" else 100])) for s in m.SHARES}
            snap = m._summary(prices, rows, provider="Massive", fetched=NOW)
            for length in ("quick", "full"):
                _, cuts = brief.script(snap, brief.preferences({"length": length}))
                urls = [c["source"]["url"] for c in cuts if "source" in c]
                self.assertEqual(urls, [report["article_url"]])

    def test_preserve_two_newest_when_no_better_report_is_available(self):
        cases = [("Could Amazon rally?", "2026-12-10"), ("Amazon opens a store", "2026-12-16")]
        for title, day in cases:
            latest = article(1, title=title)
            other = article(2, title="Will Amazon surge?", published_utc="2026-12-16T22:00:00Z")
            older = article(3, title="Amazon launches an app", published_utc=day + "T21:00:00Z")
            rows = m._articles({"results": [latest, other, older]}, NOW)
            self.assertEqual([r["title"] for r in rows], [title, other["title"]])

    def test_disk_cache_private_and_single_key_lookup(self):
        doc = m.snapshot(self.folder)
        self.assertEqual(9, self._request.call_count)
        self.assertEqual(9, self._reserve.call_count)
        self.assertEqual(len(doc["holdings"]), 8)
        self.assertEqual(doc["asOf"], DAYS[-1])
        self.assertFalse(doc["stale"])
        self.assertEqual(doc, m.cached(self.folder))
        self.assertEqual(doc, m.snapshot(self.folder))
        self.assertEqual(doc, m.snapshot(self.folder, refresh=True))
        self._key.assert_called_once_with()
        for path in self.folder.glob("*.json"):
            self.assertEqual(path.stat().st_mode & 0o777, 0o600)
            self.assertNotIn("test-placeholder", path.read_text())

    def test_incomplete_recent_close_marks_stale_and_recovers(self):
        def partial(*args):
            result = fixture_request(*args)
            if result.get("ticker") == "AMZN":
                result["results"].pop()
            return result
        self._request.side_effect = partial
        previous = m.snapshot(self.folder)
        self.assertTrue(previous["stale"])
        self.assertEqual(previous["asOf"], DAYS[-2])
        self._request.side_effect = fixture_request
        updated = m.snapshot(self.folder)
        self.assertFalse(updated["stale"])
        self.assertEqual(updated["asOf"], DAYS[-1])
        self.assertEqual(self._request.call_count, 11)

    def test_outage_uses_last_good_cache_never_forged_time(self):
        first = m.snapshot(self.folder)
        self._key.side_effect = m.MarketError("Offline")
        with patch.object(m, "_age", return_value=7200):
            stale = m.snapshot(self.folder)
        self.assertIn("Offline", stale["notice"])
        self.assertTrue(stale["stale"])
        self.assertEqual(stale["fetchedAt"], first["fetchedAt"])
        self.assertEqual(m.cached(self.folder), first)

    def test_partial_news_failure_preserves_prices(self):
        def prices_only(*args):
            if args[1] == "/v2/reference/news":
                raise m.MarketError("No news entitlement")
            return fixture_request(*args)
        self._request.side_effect = prices_only
        doc = m.snapshot(self.folder)
        self.assertIn("Headlines unavailable", doc["notice"])
        self.assertFalse(doc["news"])
        self.assertEqual(len(doc["holdings"]), 8)

    def test_replay_ledger_matches_source_and_each_day(self):
        doc = m.historical()
        self.assertEqual(len(doc["dates"]), 209)
        self.assertEqual(doc["asOf"], "2025-10-31")
        self.assertEqual(doc["lead"], "AMZN")
        self.assertEqual(doc["total"], 44278.65)
        self.assertEqual(doc["change"], 440.89)
        source = json.loads((m.ROOT.parent / "assets/quotes.json").read_text())
        for p in doc["holdings"]:
            self.assertEqual(p["history"][-6:], source["prices"][p["symbol"]][1:])
        self.assertEqual({r["symbol"] for r in doc["news"]}, set(m.SHARES))
        for story in doc["news"]:
            self.assertTrue(story["url"].startswith("https://"))
            self.assertLessEqual(m._timestamp(story["publishedAt"]).date().isoformat(), doc["asOf"])
        for i, total in enumerate(doc["history"]):
            calculated = sum(m._money(p["history"][i] * p["shares"]) for p in doc["holdings"])
            self.assertEqual(float(calculated), total)
        self.assertFalse(self._key.called)


class TransportTests(unittest.TestCase):
    def test_progress_tracks_real_requests_waits_and_cache_without_private_fields(self):
        events = []
        delays = []

        def report(stage, completed):
            events.append((stage, completed))

        def advance(seconds):
            delays.append(seconds)
            clock.time.return_value += seconds

        with (
            tempfile.TemporaryDirectory() as tmp,
            patch.object(m, "datetime", Clock),
            patch.object(m, "time") as clock,
            patch.object(m, "_key", return_value="test-placeholder"),
            patch.object(m, "_request", side_effect=fixture_request) as request,
        ):
            folder = Path(tmp)
            clock.time.return_value = 200
            doc = m.snapshot(folder, progress=report, wait=advance)
            self.assertEqual(delays, [61])
            self.assertEqual(request.call_count, 9)
            self.assertEqual(events, [
                ("checking", 0), *(("prices", i) for i in range(6)),
                ("limited", 5), *(("prices", i) for i in range(5, 8)), ("headlines", 8),
            ])
            self.assertEqual(m._read(folder / "requests.json"), [261] * 4)

            events.clear()
            self.assertEqual(m.snapshot(folder, progress=report, wait=advance), doc)
            self.assertEqual(events, [("checking", 0)])
            self.assertEqual(request.call_count, 9)

            # Price files are still valid. Only the optional news request needs a slot.
            m._reserve(folder)
            events.clear()
            request.side_effect = m.MarketError("Headlines unavailable")
            with patch.object(m, "_age", return_value=7200):
                result = m.snapshot(folder, progress=report, wait=advance)
            self.assertEqual(delays, [61, 61])
            self.assertEqual(request.call_count, 10)
            self.assertEqual(events, [
                ("checking", 0), *(("prices", i) for i in range(8)),
                ("headlines", 8), ("limited", 8), ("headlines", 8),
            ])
            self.assertEqual(result["holdings"], doc["holdings"])
            self.assertEqual(result["news"], [])
            clock.sleep.assert_not_called()

    def test_interrupting_a_queued_fetch_leaves_owner_and_quota_alone(self):
        events = []
        with (
            tempfile.TemporaryDirectory() as tmp,
            patch.object(m.fcntl, "flock", side_effect=BlockingIOError),
            patch.object(m, "_key") as key,
            patch.object(m, "_request") as request,
        ):
            def cancel(seconds):
                raise InterruptedFetch()

            class InterruptedFetch(Exception):
                pass

            with self.assertRaises(InterruptedFetch):
                m.snapshot(tmp, progress=lambda *args: events.append(args), wait=cancel)
            self.assertEqual(events, [("queued", 0)])
            self.assertFalse((Path(tmp) / "requests.json").exists())
            request.assert_not_called()
            key.assert_not_called()

    def test_no_redirects_or_credentials_in_url(self):
        token = "test-placeholder"
        with patch.object(m.http.client, "HTTPSConnection") as connect:
            connection = connect.return_value
            response = connection.getresponse.return_value
            response.status = 302
            with self.assertRaises(m.MarketError) as error:
                m._request(token, "/a", {"limit": 1})
            self.assertNotIn(token, str(error.exception))
            self.assertEqual(connection.request.call_count, 1)
            args, kwargs = connection.request.call_args
            self.assertEqual(args, ("GET", "/a?limit=1"))
            self.assertEqual(kwargs["headers"]["Authorization"], "Bearer " + token)
            self.assertEqual(connect.call_args.args[0], "api.massive.com")
            response.status = 200
            response.read.return_value = json.dumps({"status":"OK", "echo":token}).encode()
            with self.assertRaises(m.MarketError):
                m._request(token, "/a", {})

    def test_rate_limit_survives_restart(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(m.time, "time") as epoch:
            folder = Path(tmp)
            epoch.return_value = 200
            for _ in range(5):
                m._reserve(folder)
            with patch.object(m.time, "sleep") as sleep:
                epoch.side_effect = [201, 261]
                m._reserve(folder)
                sleep.assert_called_once_with(60)
            self.assertEqual(m._read(folder / "requests.json"), [261])


if __name__ == "__main__":
    unittest.main()
