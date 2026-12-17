import copy
import unittest

from server import brief as b
from server import director, market


def portfolio(*changes, news=(), starting=None):
    """Synthetic, cent-accurate positions. No provider or cache required."""
    starting = starting or [1000] * len(changes)
    rows = []
    names = ["Pine", "Birch", "Cedar", "Oak"]
    for i, (start, change) in enumerate(zip(starting, changes, strict=True)):
        name = names[i] if i < len(names) else f"Firm {i}"
        value = round(start + change, 2)
        shares = i + 1
        rows.append(
            dict(
                name=name,
                symbol=name.upper() if i < len(names) else f"X{i}",
                shares=shares,
                value=value,
                change=change,
                changePct=100 * change / start,
                history=[start / shares, value / shares],
            )
        )
    previous = sum(starting)
    delta = round(sum(changes), 2)
    total = round(previous + delta, 2)
    return dict(
        provider="Massive",
        asOf="2025-04-04",
        fetchedAt="2025-04-05T02:00:00Z",
        change=delta,
        changePct=100 * delta / previous,
        total=total,
        previousTotal=previous,
        history=[previous, total],
        holdings=rows,
        news=list(news),
    )


def article(title, symbol="PINE", published="2025-04-04T20:00:00Z"):
    return dict(
        id="story-" + symbol,
        title=title,
        symbol=symbol,
        source="Example News",
        publishedAt=published,
        summary="",
        url="https://example.org/" + symbol,
    )


class BriefTests(unittest.TestCase):
    def setUp(self):
        self.data = market.historical()
        self.prefs = b.preferences({})

    def test_replay(self):
        title, cuts = b.script(self.data, self.prefs)
        self.assertIn("Amazon", title)
        self.assertEqual(
            [s["id"] for s in cuts], ["intro", "lead", "news", "news", "second", "recap", "outro"]
        )
        self.assertEqual(cuts[0]["stat"], "+$440.89")
        self.assertEqual(cuts[1]["stat"], "+$512.64")
        self.assertEqual(cuts[2]["stat"], "18%")
        self.assertIn("sec.gov", cuts[2]["source"]["url"])
        self.assertAlmostEqual(cuts[1]["delta"] + cuts[4]["delta"] + cuts[5]["delta"], self.data["change"])
        self.assertEqual(cuts[-1]["stat"], "$44,278.65")
        self.assertEqual(cuts[2]["topic"], "cloud")

    def test_filings_do_not_imply_causality(self):
        filing = article("Birch just filed its 10-Q. Will it rally?", "BIRCH")
        data = portfolio(-85, -30, 15, news=[filing])
        for length in ("quick", "full"):
            _, cuts = b.script(data, {**self.prefs, "length": length})
            (event,) = (cut for cut in cuts if "source" in cut)
            self.assertEqual(event["symbol"], "BIRCH")
            self.assertEqual(event["source"], filing)
            self.assertEqual(event["stat"], "10-Q")
            self.assertIn("Example News", event["text"])
            self.assertIn("Birch filed its quarterly report", event["text"])
            self.assertNotRegex(" ".join(c["text"] for c in cuts), r"rally|because|sales|expenses|risks")
            if length == "quick":
                self.assertIn("85% OF NET LOSS", cuts[1]["label"])

    def test_no_headline_no_claim(self):
        _, cuts = b.script(portfolio(55, -20, 4), self.prefs)
        self.assertIn("Position size", [s["title"] for s in cuts])
        self.assertFalse(any("source" in s for s in cuts))

    def test_named_subjects_are_preserved_and_tied_to_the_right_holding(self):
        for symbol, subject in [
            ("GOOGL", "Google"),
            ("JPM", "JPMorgan"),
            ("JPM", "JPMorgan Chase"),
            ("JPM", "J.P. Morgan"),
            ("JPM", "JP Morgan"),
            ("META", "Meta Platforms"),
            ("META", "Meta"),
        ]:
            with self.subTest(symbol=symbol, subject=subject):
                text = subject + " reports quarterly results"
                story = article(text, symbol)
                data = portfolio(60, -10, news=[story])
                data["holdings"][0].update(symbol=symbol, name=market.SHARES[symbol][0])
                _, cuts = b.script(data, self.prefs)
                (event,) = (cut for cut in cuts if "source" in cut)
                self.assertEqual(event["source"], story)
                self.assertEqual(event["text"], "Example News says " + text + ".")
                self.assertEqual(event["symbol"], symbol)

    def test_named_subjects_do_not_admit_predictions_or_incidental_mentions(self):
        titles = [
            "Google launches a new service after shares surge",
            "Google announces plans to acquire a rival",
            "Google reports possible growth",
            "Google reports rumored merger",
            "Meta Platforms reports quarterly results",
            "Google analyst reports quarterly results",
            "Why Google launches a new service",
            "Waymo reports quarterly results",
        ]
        data = portfolio(60, -10, news=[article(text, "GOOGL") for text in titles])
        data["holdings"][0].update(symbol="GOOGL", name="Alphabet")
        _, cuts = b.script(data, self.prefs)
        self.assertFalse(any("source" in cut for cut in cuts))

    def test_only_recent_completed_issuer_actions(self):
        selected = article("Birch launches a new mapping service", "BIRCH")
        data = portfolio(
            70,
            -20,
            5,
            news=[
                article("Pine filed its Form 10-Q", published="2025-04-04T22:00:00Z"),
                article("Pine opened an office in Denver", published="2025-04-02T22:00:00Z"),
                selected,
            ],
        )
        _, cuts = b.script(data, self.prefs)
        (event,) = (cut for cut in cuts if "source" in cut)
        self.assertEqual(event["source"], selected)
        self.assertEqual(event["text"], "Example News says Birch launches a new mapping service.")
        _, stale = b.script(dict(data, stale=True), self.prefs)
        self.assertIn(data["asOf"], stale[0]["text"])
        self.assertFalse(any("source" in s for s in stale))

    def test_skip_forecasts_mistagged_dated_or_incomplete_reports(self):
        bad = [
            article("Cedar filed its 10-Q"),
            article("Could Pine win a contract?"),
            article("Pine announces plans to acquire a rival"),
            article("Pine launches a new phone after shares surge"),
            article("Pine reports earnings guidance for next year"),
            article("Pine opened a store", published="2025-04-05T03:00:00Z"),
            article("Pine opened a store", published="2025-03-29T10:00:00Z"),
            article("Pine opened a store", published="unverified"),
            article("Pine opened a store", published="2025-04-04T12:00:00"),
            dict(article("Pine filed its 10-Q"), url=""),
            dict(article("Pine filed its 10-Q"), source=""),
        ]
        _, cuts = b.script(portfolio(-15, 3, news=bad), self.prefs)
        self.assertFalse(any("source" in s for s in cuts))

    def test_contribution_and_starting_weight_are_distinct(self):
        for sign, result in ((1, "gain"), (-1, "loss")):
            data = portfolio(75 * sign, 35 * sign, -10 * sign, starting=[500, 1000, 1000])
            original = copy.deepcopy(data)
            title, cuts = b.script(data, self.prefs)
            self.assertIn(result, title)
            self.assertIn("2 of 3", cuts[0]["text"])
            self.assertIn("15%", cuts[1]["text"])
            self.assertIn("1 share ", cuts[1]["text"])
            self.assertEqual(cuts[2]["stat"], "75%")
            self.assertIn("20% of your starting balance", cuts[2]["text"])
            self.assertIn("75% of your net " + result, cuts[2]["text"])
            self.assertIn("3.5%", cuts[3]["text"])
            self.assertIn("$35", cuts[3]["text"])
            self.assertEqual(cuts[-1]["value"], data["total"])
            self.assertEqual(data, original)

    def test_offsetting_and_opposite_moves(self):
        title, cuts = b.script(portfolio(-90, 65, 40), self.prefs)
        self.assertIn("gain despite Pine", title)
        self.assertIn("STARTING WEIGHT", cuts[2]["label"])
        title, cuts = b.script(portfolio(-90, 35, 5), self.prefs)
        self.assertIn("offset Pine’s loss", title)
        self.assertNotIn("225%", cuts[2]["text"])
        self.assertEqual(cuts[0]["stat"], "−$50.00")
        _, cuts = b.script(portfolio(90, 50, -40, -25), self.prefs)
        self.assertIn("Cedar lost $40", cuts[-2]["text"])
        self.assertEqual(cuts[-2]["stat"], "−$65.00")

    def test_ties_flat_closes_and_offsetting_remainders(self):
        title, cuts = b.script(portfolio(10, 10, -5, 5), self.prefs)
        self.assertIn("tie", title)
        self.assertIn("canceled out", cuts[-2]["text"])
        for changes, phrase in [((20, -20), "matched"), ((0, 0, 0), "held steady")]:
            title, cuts = b.script(portfolio(*changes), self.prefs)
            self.assertIn("flat", cuts[0]["text"])
            self.assertIn(phrase, cuts[0]["text"])
            self.assertEqual(cuts[0]["stat"], "$0.00")
            self.assertNotRegex(title, r"\b(biggest|led)\b")
            self.assertFalse(any("net gain" in s["text"] or "net loss" in s["text"] for s in cuts))

    def test_tiny_move_one_mover_single_holding(self):
        title, cuts = b.script(portfolio(-0.01, 0, 0), self.prefs)
        self.assertIn("Only Pine", title)
        self.assertEqual(cuts[1]["stat"], "−$0.01")
        self.assertIn("fell less than 0.01%", cuts[1]["text"])
        self.assertNotIn("second", [s["id"] for s in cuts])
        self.assertIn("other 2 holdings held steady", cuts[-2]["text"])
        for length in ("quick", "full"):
            _, cuts = b.script(portfolio(0.25), {**self.prefs, "length": length})
            self.assertTrue(cuts[0]["label"].endswith("1 STOCK"))
            self.assertNotIn("other 0", " ".join(cut["text"] for cut in cuts))
            self.assertEqual(cuts[-1]["stat"], "$1,000.25")
            self.assertIn("$1,000.25", cuts[-1]["text"])

    def test_large_portfolio_includes_every_cent_and_fits_six_recap_cells(self):
        data = portfolio(50.43, -30.31, *[0.11, -0.08] * 60)
        _, cuts = b.script(data, self.prefs)
        self.assertIn("122 STOCKS", cuts[0]["label"])
        self.assertEqual(cuts[1]["topic"], "finance")
        recap = cuts[-2]
        self.assertEqual(recap["label"], "REMAINING 120  /  COMBINED")
        self.assertEqual(len(recap["parts"]), 6)
        self.assertEqual(recap["parts"][-1]["symbol"], "OTHERS")
        self.assertAlmostEqual(sum(p["change"] for p in recap["parts"]), recap["delta"])
        self.assertAlmostEqual(cuts[1]["delta"] + cuts[3]["delta"] + recap["delta"], data["change"])
        self.assertTrue(all(len(s["label"]) <= 34 and len(s["text"]) <= 135 for s in cuts))

    def test_shorter_script(self):
        _, full = b.script(self.data, self.prefs)
        _, quick = b.script(self.data, {**self.prefs, "length": "quick"})
        self.assertLess(len(quick), len(full))
        self.assertEqual(quick[-1]["value"], full[-1]["value"])

    def test_control_validation(self):
        for setting in [
            {"music": 1},
            {"enabled": "yes"},
            {"minute": 1440},
            {"style": {}},
            {"style": {**self.prefs["style"], "pace": float("nan")}},
            {"voice": "../../"},
        ]:
            with self.assertRaises(ValueError):
                b.preferences(setting)
        for style in b.TITLES:
            valid = director.builtin(style)
            self.assertEqual(director.validate(valid), valid)
            bad = copy.deepcopy(valid)
            bad["intro"]["camera"] = "foo()"
            with self.assertRaises(director.DirectionError):
                director.validate(bad)
