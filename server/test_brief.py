import copy
import unittest
from server import brief as b, director, market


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
        self.data["provider"] = "Private test"
        self.data["news"] = [
            dict(symbol="NVDA", title="Nvidia filed its 10-Q. Will it rally?", source="Example")
        ]
        h = next(x for x in self.data["holdings"] if x["symbol"] == "NVDA")
        h["change"] = 1000
        _, cuts = b.script(self.data, self.prefs)
        self.assertEqual(cuts[1]["symbol"], "NVDA")
        self.assertIn("quarterly report", cuts[2]["text"])
        self.assertNotIn("rally", cuts[2]["text"])
        self.assertNotIn("because", cuts[2]["text"])

    def test_no_headline_no_claim(self):
        self.data["news"] = []
        self.data["provider"] = "Test"
        _, cuts = b.script(self.data, self.prefs)
        self.assertIn("Position size", [s["title"] for s in cuts])
        self.assertFalse(any("source" in s for s in cuts))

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
