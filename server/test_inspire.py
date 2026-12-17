"""Offline integration tests. No network calls, Keychain lookups or paid requests."""
from __future__ import annotations

import io
import json
import os
import ssl
import subprocess
import tempfile
import unittest
import urllib.error
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from unittest.mock import patch

if __package__:
    from . import inspire
else:
    import inspire


SHORT = "https://www.youtube.com/shorts/iXMrCCMSr7A"
WATCH = "https://www.youtube.com/watch?v=iXMrCCMSr7A"


def style(**updates):
    data = {
        "seen": True, "title": "Silk Cubes",
        "treatment": "dimensional", "pace": 1.1, "type": "kinetic",
        "texture": "grain", "motion": "spring", "cut": "dissolve",
        "confidence": 0.82, "palette": ["#032de2", "#f7f7f7", "#0e0e0e"],
    }
    return {**data, **updates}


def fixture(**updates):
    return {
        "candidates": [{
            "finishReason": "STOP",
            "content": {"parts": [
                {"thought": True, "text": "omitted"},
                {"text": json.dumps(style(**updates))},
            ]},
        }],
    }


class LinkTests(unittest.TestCase):
    def test_share_sheet_urls(self):
        for link in [
            SHORT, WATCH, "youtu.be/iXMrCCMSr7A", "www.youtube.com/shorts/iXMrCCMSr7A/",
            "http://m.youtube.com/shorts/iXMrCCMSr7A?feature=shared",
            "Watch this!\nhttps://youtu.be/iXMrCCMSr7A?si=private#t=1",
            "https://youtube.com/watch?share=1&v=iXMrCCMSr7A",
            "https://youtube.com/embed/iXMrCCMSr7A#ignored",
            "https://music.youtube.com/watch?v=iXMrCCMSr7A&t=24",
            "<https://www.youtube.com/live/iXMrCCMSr7A>",
        ]:
            with self.subTest(link=link):
                self.assertEqual(inspire.normalize_youtube(link), WATCH)

    def test_hosts_ambiguity_and_missing_id(self):
        for link in [
            None, {}, "", "   ", "abc", "javascript:alert(1)", "https://example.com",
            "https://www.youtube.com.bad/shorts/iXMrCCMSr7A",
            "https://youtu.be@127.0.0.1/iXMrCCMSr7A", "https://www.youtube.com:9999/shorts/iXMrCCMSr7A",
            "https://www.youtube.com/shorts/abc", "https://youtube.com/watch?",
            "https://www.youtube.com/redirect?url=https://youtu.be/iXMrCCMSr7A",
            WATCH + "&v=abcdefghijk", WATCH + " " + SHORT,
            WATCH + "x", WATCH + "/etc/passwd", SHORT + "/path",
            SHORT + "?" + "a" * 4100, "https://[", "https://youtube.com/shorts/1234567890!",
            "https://youtube.com/shorts/'onload='x",
        ]:
            with self.subTest(link=link), self.assertRaises(inspire.InspireError) as context:
                inspire.normalize_youtube(link)
            self.assertEqual(context.exception.code, "invalid_url")


class StyleTests(unittest.TestCase):
    def test_each_preset_is_isolated_and_complete(self):
        for name in ["editorial", "ink", "pixel", "dimensional"]:
            ref = inspire.style_preset(name)
            self.assertEqual(ref["source"], "manual")
            self.assertEqual(name, ref["treatment"])
            self.assertEqual(set(ref), set(inspire._validation(style(), WATCH, "example")))
            ref["palette"][0] = "changed"
            self.assertNotIn("changed", inspire.style_preset(name)["palette"])
        with self.assertRaises(inspire.InspireError):
            inspire.style_preset("other")

    @patch.object(inspire, "_request_json", side_effect=AssertionError("unexpected network"))
    def test_local_measurements_and_still(self, _):
        rush = dict(change=0.221, warm=18, cool=34, chroma=101)
        dusk = dict(change=0.002, warm=48, cool=0, chroma=75)
        first = inspire.style_from_features(rush)
        self.assertEqual(first["source"], "local")
        self.assertEqual(first["treatment"], "ink")
        self.assertEqual(first["cut"], "hard")
        self.assertEqual(first["id"], inspire.style_from_features(rush)["id"])
        slow = inspire.style_from_features(dusk)
        self.assertEqual(slow["treatment"], "dimensional")
        self.assertLess(slow["pace"], first["pace"])
        photo = inspire.style_from_features(
            dict(warm=18, cool=59, chroma=109, edges=0.7, still=True, dominant="#3ffcd4")
        )
        self.assertIn("still", photo["summary"])
        self.assertEqual("pixel", photo["treatment"])
        self.assertEqual("#3FFCD4", photo["palette"][0])
        for broken in [
            {}, None, dict(rush, dominant=[]), dict(rush, change=2), dict(rush, warm=True),
            dict(rush, chroma=float("nan")), dict(rush, edges=float("inf")), dict(rush, still=1),
        ]:
            with self.assertRaises(inspire.InspireError):
                inspire.style_from_features(broken)

    def test_shading_survives_native_decoder_variation(self):
        stats = dict(change=0.03, warm=3, cool=28, chroma=72)
        for edges in [0.05, 0.10, 0.15, 0.17]:
            with self.subTest(edges=edges):
                shaded = inspire.style_from_features(dict(stats, edges=edges))
                muted = inspire.style_from_features(dict(stats, chroma=24, edges=edges))
                self.assertEqual(shaded["treatment"], "dimensional")
                self.assertEqual(muted["treatment"], "editorial")
        self.assertEqual(inspire.style_from_features(stats)["treatment"], "editorial")

    def test_palette_contrast(self):
        for shade in range(256):
            color = "#" + f"{shade:02x}" * 3
            accent, bg, fg = inspire._readable([color, color, color])
            y = inspire._luminance(bg)
            for swatch, minimum in [(accent, 3), (fg, 4.5)]:
                z = inspire._luminance(swatch)
                self.assertGreaterEqual((max(y, z) + .05) / (min(y, z) + .05), minimum)

    def test_untrusted_output(self):
        result = inspire._validation(
            style(title="<script>alert('x')</script>", url="javascript", source="external",
                  summary="arbitrary prompt", unrelated="arbitrary prompt"), WATCH, "example")
        self.assertNotIn("<", result["title"])
        self.assertEqual(WATCH, result["url"])
        self.assertEqual("gemini", result["source"])
        self.assertNotIn("arbitrary prompt", str(result))
        for invalid in [
            {}, None, 0, [], style(seen=False), style(palette="bad"),
            style(palette=["red", "#123456", "#111111"]), style(pace=True), style(cut="javascript"),
            style(confidence=0.22), style(tempo=999, pace=float("inf")), style(type=1),
        ]:
            with self.assertRaises(inspire.InspireError):
                inspire._validation(invalid, WATCH, "example")


class RequestTests(unittest.TestCase):
    @patch.object(inspire, "_session_key", None)
    @patch.object(inspire.subprocess, "run")
    @patch.object(inspire.urllib.request, "build_opener")
    def test_real_request_shape_and_private_credentials(self, opener, run):
        token = b"fake-key-for-mocked-server"
        run.return_value = subprocess.CompletedProcess([], 0, stdout=token)
        client = opener.return_value
        client.open.return_value = io.BytesIO(json.dumps(fixture()).encode())
        result = inspire.analyze_youtube("Private share text\n" + SHORT + "?si=private")
        request = client.open.call_args.args[0]
        self.assertIn("https://generativelanguage.googleapis.com/", request.full_url)
        self.assertEqual(request.get_method(), "POST")
        self.assertNotIn(token.decode(), request.full_url)
        self.assertNotIn(token, request.data)
        self.assertNotIn(b"private", request.data.lower())
        self.assertEqual(request.get_header("X-goog-api-key"), token.decode())
        payload = json.loads(request.data)
        part = payload["contents"][0]["parts"][0]
        self.assertEqual(part["fileData"]["fileUri"], WATCH)
        self.assertEqual(part["videoMetadata"]["endOffset"], "12s")
        self.assertEqual(result["source"], "gemini")
        self.assertEqual(result["title"], "Silk Cubes")
        self.assertNotIn("omitted", str(result))
        self.assertIsNone(inspire._NoRedirect().redirect_request(request))
        self.assertNotIn(token.decode(), str(run.call_args.args))

    @patch.object(inspire, "_session_key", None)
    @patch.object(inspire.subprocess, "run")
    def test_keychain_errors(self, run):
        for failure in [FileNotFoundError(), subprocess.TimeoutExpired("security", 1)]:
            run.side_effect = failure
            with self.assertRaises(inspire.InspireError) as caught:
                inspire.analyze_youtube(SHORT)
            self.assertEqual(caught.exception.code, "keychain")

    @patch.object(inspire, "_api_key", return_value="not-a-key")
    @patch.object(inspire.urllib.request, "build_opener")
    def test_http_errors_redacted(self, opener, _):
        for code, error in [(402, "billing"), (403, "credentials"), (404, "unavailable"),
                            (400, "unavailable"), (429, "quota"), (503, "network")]:
            opener.return_value.open.side_effect = urllib.error.HTTPError(
                "local", code, "provider details", {}, io.BytesIO(b"private response")
            )
            with self.assertRaises(inspire.InspireError) as caught:
                inspire.analyze_youtube(SHORT)
            self.assertEqual(caught.exception.code, error)
            self.assertNotIn("private", str(caught.exception))
            self.assertNotIn("provider details", str(caught.exception))
        for cause in [ssl.SSLError("details"), TimeoutError(), urllib.error.URLError("details")]:
            opener.return_value.open.side_effect = cause
            with self.assertRaises(inspire.InspireError) as caught:
                inspire.analyze_youtube(SHORT)
            self.assertEqual(caught.exception.code, "network")

    @patch.object(inspire, "_request_json")
    def test_unavailable_and_malformed(self, request):
        for invalid in [
            {}, None, {"candidates": []}, {"candidates": [{"finishReason": "SAFETY"}]},
            {"candidates": [{"finishReason": "MAX_TOKENS"}]},
            {"promptFeedback": {"blockReason": "BLOCKED"}},
            fixture(seen=False), fixture(confidence=0.1),
        ]:
            with self.assertRaises(inspire.InspireError):
                request.return_value = invalid
                inspire.analyze_youtube(SHORT)

    @patch.object(inspire, "_request_json", return_value=fixture())
    def test_parallel_cache_expiration_and_repair(self, request):
        with tempfile.TemporaryDirectory() as folder:
            def evaluate(link):
                return inspire.analyze_youtube(link, cache_dir=folder)
            with ThreadPoolExecutor(4) as pool:
                results = list(pool.map(evaluate, [WATCH, SHORT] * 4))
            self.assertTrue(all(r == results[0] for r in results))
            self.assertEqual(request.call_count, 1)
            file, = Path(folder).glob("*.json")
            self.assertEqual(file.stat().st_mode & 0o077, 0)
            file.write_text("broken")
            self.assertEqual(evaluate(SHORT), results[0])
            self.assertEqual(request.call_count, 2)
            os.utime(file, (100, 100))
            self.assertEqual(evaluate(WATCH), results[0])
            self.assertEqual(request.call_count, 3)


if __name__ == "__main__":
    unittest.main()
