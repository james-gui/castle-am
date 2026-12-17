"""Exercise the real pairing checks and CLI using synthetic responses. No open sockets."""

import hashlib
import io
import json
import os
import plistlib
import stat
import tempfile
import unittest
from contextlib import ExitStack, redirect_stderr, redirect_stdout
from copy import deepcopy
from datetime import datetime, timedelta
from http.client import HTTPConnection
from pathlib import Path
from unittest.mock import patch

from server import bridge, brief, market
from tools import export_phone_brief as phone

FIXTURE = Path(__file__).resolve().parents[1] / "ios/Reels/morning"
NOW = datetime(2026, 7, 7, 13, tzinfo=market.UTC)
TOKEN = b"ab" * 32
SECRET = "discard-this-private-value"
IDENT = "a1" * 16
BASE = "/file/" + IDENT + "/"


class Reply(io.BytesIO):
    def __init__(self, data, mime="application/json; charset=utf-8", status=200):
        super().__init__(data)
        self.status = status
        self.headers = {"Content-Type": mime, "Server": "CastleAM ", "Content-Length": str(len(data))}

    def getheader(self, name, default=None):
        return self.headers.get(name, default)


def article(url):
    return dict(
        symbol="AMZN", title="Amazon reports results", source="Example Daily", publishedAt=market._iso(NOW),
        id=hashlib.sha256(url.encode()).hexdigest()[:24], url=url, summary=SECRET, timestampSource=SECRET,
    )


def fixture():
    prices = {symbol: {"2026-07-02": 10, "2026-07-06": 12} for symbol in market.SHARES}
    prices["AMZN"]["2026-07-06"] = 17
    cited = article("https://news.example/story?utm_source=" + SECRET + "#share")
    snap = market._summary(prices, [cited], provider="Massive", fetched=NOW)
    snap.update(priceSource=phone.PRICE_SOURCE, rawResponse=SECRET, notice=SECRET)
    snap["holdings"][0]["path"] = "/Users/" + SECRET
    snap["news"].append({"extra": SECRET})
    film = json.loads((FIXTURE / "episode.json").read_bytes())
    film.update({k: snap[k] for k in ("provider", "asOf", "lead", "total", "change")})
    film.update(id=IDENT, createdAt=market._iso(NOW - timedelta(minutes=2)), analysisClip=SECRET)
    for part in film["chapters"]:
        part["raw"] = SECRET
        part.pop("source", None)
    film["chapters"][1]["source"] = cited
    prefs = brief.preferences(film)
    prefs["private"] = SECRET
    return dict(personal=snap, episodes=[film], settings=prefs, refreshing=False, issue="", job={"error": SECRET})


class PhoneExport(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.video = (FIXTURE / "film.mp4").read_bytes()
        cls.cover = (FIXTURE / "cover.jpg").read_bytes()

    def setUp(self):
        stack = ExitStack()
        self.addCleanup(stack.close)
        self.home = Path(stack.enter_context(tempfile.TemporaryDirectory()))
        self.out = self.home / "Downloads"
        self.out.mkdir()
        self.file = self.out / "private.castlebrief"
        self.key = self.home / "token"
        self.key.write_bytes(TOKEN)
        self.key.chmod(0o600)
        self.state = fixture()
        self.requests = []
        self.override = {}
        self.clock = stack.enter_context(patch.object(phone, "datetime"))
        self.clock.now.return_value = NOW
        stack.enter_context(patch.object(bridge, "SUPPORT", self.home))
        stack.enter_context(patch.object(Path, "home", return_value=self.home))
        stack.enter_context(patch("socket.create_connection", side_effect=AssertionError("Unexpected network")))
        stack.enter_context(patch("subprocess.Popen", side_effect=AssertionError("Unexpected subprocess")))
        stack.enter_context(patch.object(HTTPConnection, "request", autospec=True, side_effect=self.request))
        stack.enter_context(patch.object(HTTPConnection, "getresponse", side_effect=self.reply))

    def request(self, connection, method, path, headers):
        self.assertEqual((connection.host, connection.port, method), ("127.0.0.1", 58271, "GET"))
        self.assertIn(path, ["/job", "/state", BASE + "cover.jpg", BASE + "film.mp4"])
        self.assertEqual(headers, {"Authorization": b"Bearer " + TOKEN} if headers else {})
        if not headers:
            self.assertEqual(path, "/job")
        self.requests.append((path, bool(headers)))

    def reply(self):
        path, paired = self.requests[-1]
        if path in self.override:
            return self.override[path]
        if path == "/job":
            return Reply(b'{"job":null}') if paired else Reply(b'{"code":"unauthorized"}', status=401)
        if path == "/state":
            return Reply(json.dumps(self.state).encode())
        if path == BASE + "film.mp4":
            return Reply(self.video, "video/mp4")
        return Reply(self.cover, "image/jpeg")

    def reject(self, *, output=None):
        log = io.StringIO()
        with redirect_stdout(log), redirect_stderr(log), self.assertRaises(SystemExit) as failure:
            phone.main(["--output", str(output or self.file)])
        self.assertNotEqual(failure.exception.code, 0)
        report = log.getvalue() + str(failure.exception)
        for marker in (SECRET, TOKEN.decode(), str(self.home)):
            self.assertNotIn(marker, report)
        self.assertFalse(self.file.exists())

    def test_private_bundle_and_no_unsolicited_fields(self):
        with redirect_stdout(io.StringIO()):
            phone.main([])
        output = self.out / "Castle AM 2026-07-06.castlebrief"
        self.assertEqual(list(self.out.iterdir()), [output])
        self.assertEqual(stat.S_IMODE(output.stat().st_mode), 0o600)
        raw = output.read_bytes()
        self.assertTrue(raw.startswith(b"bplist00"))
        for marker in (SECRET.encode(), TOKEN, b"/Users/", b"utm_source", b"timestampSource"):
            self.assertNotIn(marker, raw)
        package = plistlib.loads(raw)
        self.assertEqual(set(package), {"version", "episode", "market", "video", "cover"})
        self.assertIs(type(package["version"]), int)
        self.assertEqual(package["version"], 1)
        for key in ("episode", "market", "video", "cover"):
            self.assertIsInstance(package[key], bytes)
        self.assertEqual(package["video"], self.video)
        self.assertEqual(package["cover"], self.cover)
        close, film = (json.loads(package[k]) for k in ("market", "episode"))
        self.assertEqual(len(close["holdings"]), 8)
        self.assertEqual(close["news"], [film["chapters"][1]["source"]])
        self.assertEqual(close["news"][0]["url"], "https://news.example/story")
        self.assertEqual(close["news"][0]["summary"], "")
        self.assertEqual(close["news"][0]["source"], "Example Daily")
        self.assertTrue(all(close[k] == film[k] for k in ("provider", "asOf", "lead", "total", "change")))
        self.assertEqual(self.requests, [
            ("/job", False), ("/job", True), ("/state", True),
            (BASE + "film.mp4", True), (BASE + "cover.jpg", True), ("/state", True),
        ])

    def test_latest_matching_preferences_win_over_manual_previews_and_other_edits(self):
        chosen = self.state["episodes"][0]
        older = dict(chosen, id="1" * 32, createdAt=market._iso(NOW - timedelta(hours=1)))
        self.state["episodes"].insert(0, dict(chosen, id="studio-preview", createdAt=market._iso(NOW)))
        self.state["episodes"].insert(0, older)
        for field, value in (("voice", "michael"), ("music", False), ("length", "quick"),
                             ("style", dict(chosen["style"], pace=1.13))):
            with self.subTest(field=field):
                other = dict(chosen, id="2" * 32, createdAt=market._iso(NOW), **{field: value})
                self.state["episodes"].insert(0, other)
                self.assertEqual(phone.metadata(TOKEN)[1]["id"], IDENT)
                self.state["episodes"].pop(0)
        self.state["settings"]["voice"] = "michael"
        self.assertEqual(phone.metadata(TOKEN)[1]["id"], IDENT)

    def test_reject_unconfirmed_or_nonmatching_data_before_media_download(self):
        for changes in (
            {"personal": None}, {"issue": SECRET}, {"refreshing": True}, {"episodes": []},
        ):
            with self.subTest(fields=tuple(changes)):
                self.state = dict(fixture(), **changes)
                self.reject()
        for field, value in [
            ("stale", True), ("provider", "Historical replay"), ("asOf", "2026-07-02"),
            ("fetchedAt", market._iso(NOW - timedelta(days=1))), ("fetchedAt", market._iso(NOW + timedelta(seconds=1))),
            ("priceSource", "https://unknown.example"), ("previousDate", "2026-07-01"),
            ("total", 0), ("lead", "JPM"), ("holdings", []),
        ]:
            with self.subTest(market=field):
                self.state = fixture()
                self.state["personal"][field] = value
                self.reject()
        for field, value in [
            ("id", "../token"), ("id", "morning"), ("id", "https://example.com"), ("change", 9),
            ("provider", "Historical replay"), ("asOf", "2026-07-02"), ("total", 1), ("lead", "NVDA"),
            ("title", "/Users/" + SECRET), ("title", TOKEN.decode()), ("duration", float("nan")),
        ]:
            with self.subTest(episode=field):
                self.state = fixture()
                self.state["episodes"][0][field] = value
                self.reject()
        self.state = fixture()
        self.state["episodes"] *= 2
        self.reject()
        self.assertTrue(all(path in ("/job", "/state") for path, _ in self.requests))

    def test_reject_nonpublic_sources_and_wrong_source_id(self):
        for url in ("file:///Users/test", "https://localhost/", "https://127.0.0.1/",
                    "https://name:password@news.example/", "http://news.example/",
                    "https://home.local/", "https://news.example/%2FUsers/test"):
            with self.subTest(url=url):
                self.state["episodes"][0]["chapters"][1]["source"] = article(url)
                self.reject()
        self.state = fixture()
        self.state["episodes"][0]["chapters"][1]["source"]["id"] = "wrong"
        self.reject()

    def test_wrong_server_and_readable_pairing_file_never_receive_authentication(self):
        self.override["/job"] = Reply(b'{"code":"unauthorized"}', status=401)
        self.override["/job"].headers["Server"] = "Unrelated"
        self.reject()
        self.override.clear()
        self.key.chmod(0o644)
        self.reject()
        self.assertEqual(self.requests, [("/job", False), ("/job", False)])

    def test_http_framing_redirects_and_limits(self):
        for header, value in [
            ("Content-Length", "3, 3"), ("Content-Length", str(phone.MAX_STATE + 1)),
            ("Content-Type", "text/plain"), ("Transfer-Encoding", "chunked"),
            ("Content-Encoding", "gzip"), ("Server", "Other"),
        ]:
            with self.subTest(header=header):
                broken = Reply(SECRET.encode())
                broken.headers[header] = value
                self.override["/state"] = broken
                self.reject()
                self.assertEqual(broken.tell(), 0)
        for path, mime, limit in [("film.mp4", "video/mp4", phone.MAX_MOVIE),
                                  ("cover.jpg", "image/jpeg", phone.MAX_COVER)]:
            broken = Reply(SECRET.encode(), mime)
            broken.headers["Content-Length"] = str(limit + 1)
            self.override = {BASE + path: broken}
            self.reject()
            self.assertEqual(broken.tell(), 0)
        redirected = Reply(b"", status=302)
        redirected.headers["Location"] = "https://other.example/" + SECRET
        self.override = {"/state": redirected}
        self.reject()
        self.assertEqual(self.requests[-1], ("/state", True))
        truncated = Reply(SECRET.encode())
        truncated.headers["Content-Length"] = "999"
        self.override = {"/state": truncated}
        self.reject()
        with patch.object(phone, "MAX_JSON", 1):
            self.assertRaises(phone.ExportError, phone.encode, {})

    def test_bad_media_and_inconsistent_second_read(self):
        with self.assertRaises(phone.ExportError):
            phone.verify_media(self.video.replace(b"avc1", b"hvc1"), self.cover, 34.7)
        with self.assertRaises(phone.ExportError):
            phone.verify_media(self.video, b"not a cover", 34.7)
        with self.assertRaises(phone.ExportError):
            phone.verify_media(self.video, self.cover, 12)
        original = phone.metadata(TOKEN)
        modified = deepcopy(original)
        modified[1]["id"] = "b" * 32
        with patch.object(phone, "metadata", side_effect=[original, modified]):
            self.reject()

    def test_atomic_output_does_not_clobber_or_leave_temporary_files(self):
        existing = self.out / "earlier.castlebrief"
        existing.write_bytes(b"earlier")
        link = self.out / "link.castlebrief"
        link.symlink_to(existing)
        self.reject(output=existing)
        self.reject(output=link)
        self.assertTrue(link.is_symlink())
        self.assertEqual(existing.read_bytes(), b"earlier")
        with patch.object(os, "fsync", side_effect=OSError(SECRET)):
            self.reject()
        self.assertEqual(set(self.out.iterdir()), {existing, link})
        self.reject(output=self.out / "brief.zip")
        with patch.object(phone, "ROOT", self.home):
            self.reject()


if __name__ == "__main__":
    unittest.main()
