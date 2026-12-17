"""Regressions for scene-specific information and the actual local renderer."""

import shutil
import unittest
from unittest.mock import patch

from . import brief, market, studio


class StudioTests(unittest.TestCase):
    def test_source_date_follows_the_market_clock(self):
        # UTC midnight is still prior-day reporting in New York.
        snap = market.historical()
        snap["news"][0]["publishedAt"] = "2025-10-31T00:05:00Z"

        def timings(lines, *_, **__):
            return [dict(at=i, end=i + 1, duration=1) for i, _ in enumerate(lines)]

        with patch.object(studio.audio, "build_narration", timings):
            story = studio.build_story(snap, brief.preferences({}), None, None)
        self.assertEqual(story["scenes"][2]["marketDate"], "2025-10-30")
        self.assertTrue(all(s["stockCount"] == len(snap["holdings"]) for s in story["scenes"]))

    @unittest.skipUnless(
        studio.CHROME.is_file() and shutil.which(str(studio.RENDER / "node_modules/.bin/esbuild")),
        "Requires local Chrome and the renderer packages",
    )
    def test_real_canvas_labels_are_bound_to_the_correct_scene(self):
        with studio.sync_playwright() as pw:
            browser = pw.chromium.launch(headless=True, executable_path=studio.CHROME)
            try:
                page = browser.new_page()
                page.context.set_offline(True)
                page.set_content(studio.sheet())
                page.add_script_tag(content=studio.bundle("editorial"))
                page.evaluate(
                    """() => {
                    const original = CanvasRenderingContext2D.prototype.fillText
                    CanvasRenderingContext2D.prototype.fillText = function(text, ...rest) {
                        window.words.push(String(text))
                        return original.call(this,text,...rest)
                    }
                    }"""
                )

                def render(**kwargs):
                    style = studio.inspire.style_preset("editorial")
                    shot = dict(
                        id="news",
                        symbol="AMZN",
                        label="AMZN  /  STARTING WEIGHT",
                        stat="12.3%",
                        title="Position size",
                        at=0,
                        end=2,
                        duration=2,
                        index=0,
                        delta=0,
                        changePct=0,
                        history=[20, 21, 22],
                        stockCount=101,
                        phrases=[],
                        text="",
                        words=[],
                    )
                    shot.update(kwargs)
                    data = dict(scenes=[shot], date="Oct 31, 2025", disclosure="TEST", style=style)
                    return page.evaluate(
                        """story=>{
                        window.words=[]
                        window.startCastle(360,640,story)
                        window.renderFrame(1)
                        return window.words
                        }""",
                        data,
                    )

                weight = render()
                self.assertIn("STARTING WEIGHT", weight)
                self.assertNotIn("AMAZON WEB SERVICES", weight)
                aws = render(
                    stat="18%",
                    label="AWS  /  Q3 SALES",
                    marketDate="2025-10-30",
                    source=dict(
                        id="disclosure-AMZN-2025-10-30", source="Amazon", publishedAt="2025-10-31T00:05:00Z"
                    ),
                )
                self.assertIn("AMAZON WEB SERVICES", aws)
                self.assertIn("Amazon  ·  2025-10-30", aws)
                self.assertIn("101", render(id="intro", stat="+$20.00"))
                recap = render(
                    id="recap", parts=[dict(symbol="AAPL", change=0.14), dict(symbol="TSLA", change=-0.03)]
                )
                self.assertIn("+$0.14", recap)
                self.assertIn("−$0.03", recap)
            finally:
                browser.close()
