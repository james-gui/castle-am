import sys
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime
from pathlib import Path
from unittest import TestCase

root = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(root))
from tools.gather import extract, gather, parse, read
from tools.phone import Morning


class Quality(TestCase):
    def test_original_sources_and_math(self):
        articles = gather()
        self.assertEqual(len(articles), 13)
        # Validate extraction separately from the reviewed numerical checkpoints.
        demo = read("src/ledger.json")[0]
        newer = " ".join(read("assets/evidence.json")[0]["snippets"]).replace("40%", "41.5%")
        self.assertEqual(extract({**demo, "a": 41.5}, newer)["a"], 41.5)
        self.assertEqual(len({r["url"] for r in articles}), 13)
        self.assertTrue(
            all(r["url"].startswith("https://") and 27 <= r["day"] <= 31 for r in articles)
        )
        self.assertEqual(articles[9]["a"], round((7548 / 8610 - 1) * 100, 1))
        self.assertEqual(articles[9]["b"], round((1.76 / 1.92 - 1) * 100, 1))
        self.assertEqual(articles[8]["a"], round((3539 / 4487 - 1) * 100, 1))

    def test_bad_value_does_not_get_published(self):
        item = read("src/ledger.json")[0]
        body = " ".join(read("assets/evidence.json")[0]["snippets"])
        with self.assertRaises(ValueError):
            extract(item, body.replace("40%", "4%"))
        with self.assertRaises(ValueError):
            extract(item, "")
        with self.assertRaises(ValueError):
            extract({**item, "b": 100}, body)

    def test_parse(self):
        self.assertEqual(
            parse("<p>Revenue &amp; growth&nbsp;<b>10</b>%<script>broken</script></p>"),
            "Revenue & growth 10%",
        )

    def test_sessions_and_context(self):
        rows = {r["key"]: r for r in gather()}
        self.assertEqual(len(rows), 13)
        self.assertEqual(len({r["id"] for r in rows.values()}), 11)
        self.assertEqual(rows["AMZN"]["a"], round(33006 / 180169 * 100))
        self.assertEqual(rows["AMZN"]["b"], round(11434 / 17422 * 100))
        self.assertAlmostEqual(rows["META"]["a"] - rows["META"]["b"], 15.93)
        self.assertEqual(rows["WORK"]["a"], 14000)
        self.assertEqual(rows["DEAL"]["a"], 250)
        self.assertEqual(rows["SBUX"]["b"], -1)
        for r in rows.values():
            self.assertIn(r["session"] - r["day"], (0, 1))

    def test_market_data(self):
        q = read("assets/quotes.json")
        self.assertEqual(len(q["prices"]), 499)
        self.assertEqual(q["dates"], [24, 27, 28, 29, 30, 31])
        for key, series in q["prices"].items():
            self.assertEqual(len(series), 7)
            self.assertTrue(all(px > 0 for px in series[1:]), key)
        self.assertEqual(q["prices"]["AMZN"][-2:], [222.86, 244.22])
        self.assertEqual(q["prices"]["MSFT"][-2:], [525.76, 517.81])
        self.assertEqual(q["prices"]["GOOGL"][-2:], [281.48, 281.19])
        for k, b, e in [("META", 738.36, 648.35), ("CMG", 41.19, 31.69)]:
            self.assertEqual(q["prices"][k][1], b)
            self.assertEqual(q["prices"][k][-1], e)

    def test_voice_takes(self):
        import base64

        bank = read("assets/voice.json")
        self.assertGreater(len(bank), 250)
        for key, take in bank.items():
            self.assertGreater(take["length"], 0.10)
            self.assertLessEqual(take["length"], 46)
            actual = len(base64.b64decode(take["data"], validate=True)) / 10000
            self.assertLess(abs(actual - take["length"]), 0.12, key)
        self.assertGreaterEqual(bank["~bed"]["length"], 42)

    def test_atomic_single_claim(self):
        gate = Morning()
        self.assertEqual(gate.claim(datetime(2025, 10, 31, 4, 59)), "PASS")
        with ThreadPoolExecutor(8) as pool:
            responses = list(pool.map(lambda _: gate.claim(datetime(2025, 10, 31, 5, 0)), range(100)))
        self.assertEqual(responses.count("PLAY"), 1)
        self.assertEqual(gate.claim(datetime(2025, 11, 1, 11, 0)), "PASS")
        self.assertEqual(gate.claim(datetime(2025, 11, 2, 10, 59)), "PLAY")

    def test_phone_preview_mode(self):
        gate = Morning(True)
        self.assertEqual(gate.claim(datetime(2025, 10, 31, 22)), "PLAY")
        self.assertEqual(gate.claim(datetime(2025, 10, 31, 23)), "PASS")
