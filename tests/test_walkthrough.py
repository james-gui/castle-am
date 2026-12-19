"""Keep the offline reviewer package tied to the historical Safari recording."""

import re
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
from zipfile import ZipFile

from tools import walkthrough


class WalkthroughTests(unittest.TestCase):
    def test_primary_film_is_the_continuous_instagram_web_capture(self):
        page = walkthrough.viewer().decode()
        self.assertRegex(page, r'<video [^>]+src="Instagram-in-Safari.mp4"')
        self.assertIn('poster="assets/instagram-gate.png"', page)
        self.assertIn('aria-pressed="true" data-film="0">Instagram', page)
        self.assertIn('data-film="1">Hacker News', page)
        self.assertIn('href="Instagram-in-Safari.srt"', page)
        self.assertIn("Instagram in Safari · Signed out", page)
        self.assertIn("One continuous iPhone Simulator recording", page)
        self.assertIn("Finish later", page)
        self.assertIn("Two iOS Simulator recordings join", page)
        self.assertNotIn("Shortcuts", page)
        self.assertNotIn("Before-the-scroll", page)
        self.assertNotIn(".command", page)

    def test_both_website_chapter_lists_match_their_timed_scene_notes(self):
        page = walkthrough.viewer().decode()
        recordings = {
            "Instagram-in-Safari": [0.03, 5, 13.58, 15.22, 21, 50.4, 53.55, 55.6],
            "Safari-to-Castle": [0, 4.85, 12.89, 18.85, 24.15, 53.51, 58.90],
        }
        for name, expected in recordings.items():
            with self.subTest(name=name):
                film = page.split(f"file:'{name}.mp4'", 1)[1].split("file:'", 1)[0]
                self.assertIn(f"subtitle:'{name}.srt'", film)
                chapters = [float(t) for t in re.findall(r"\[([\d.]+),'", film)]
                notes = (walkthrough.ROOT / f"docs/{name}.srt").read_text(encoding="utf-8")
                starts = {
                    int(m) * 60 + int(s) + int(ms) / 1000
                    for m, s, ms in re.findall(r"00:(\d\d):(\d\d),(\d{3}) -->", notes)
                }
                self.assertEqual(chapters, expected)
                self.assertTrue(set(chapters) <= starts)

    def test_review_copy_is_self_contained_and_historical(self):
        expected = {
            "Start Here.html",
            "Instagram-in-Safari.mp4",
            "Instagram-in-Safari.srt",
            "assets/instagram-gate.png",
            "assets/instagram-player.png",
            "assets/instagram-resume.png",
            "Safari-to-Castle.mp4",
            "Safari-to-Castle.srt",
            "Castle-AM-demo.mp4",
            "Castle-AM-demo.srt",
            "assets/Amazon.mp4",
            "assets/focus-gate.png",
            "assets/focus-player.png",
            "assets/focus-resume.png",
            "Data license.txt",
        }
        with tempfile.TemporaryDirectory() as folder:
            target = Path(folder) / "Review.zip"
            walkthrough.package(target)
            with ZipFile(target) as bundle:
                self.assertEqual(set(bundle.namelist()), {"Castle AM/" + f for f in expected})
                html = bundle.read("Castle AM/Start Here.html").decode()
                self.assertIn('href="Data%20license.txt"', html)
                self.assertNotIn("../", html)
                self.assertNotIn("DEMO.md", html)
            with self.assertRaises(FileExistsError):
                walkthrough.package(target)

    def test_unexpected_and_missing_dependencies_fail_packaging(self):
        with patch.dict(walkthrough.FILES, {"assets/unlinked.png": "unused"}):
            with self.assertRaisesRegex(ValueError, "Unlinked"):
                walkthrough.viewer()
        with patch.dict(walkthrough.FILES):
            del walkthrough.FILES["Safari-to-Castle.srt"]
            with self.assertRaisesRegex(ValueError, "Unexpected"):
                walkthrough.viewer()


if __name__ == "__main__":
    unittest.main()
