"""Offline tests. Always use an isolated token, cache, renderer and ephemeral port."""

import errno
import http.client
import io
import json
import os
import tempfile
import threading
import time
import unittest
from contextlib import redirect_stderr
from datetime import datetime
from pathlib import Path
from unittest.mock import Mock, patch

from server import bridge as b
from server import brief, inspire, market

SECRET = "https://example.invalid/private?key=do-not-echo"
JPEG = b"JPEG\xff" * 313
MOVIE = b"MP4\x00" * 80000


def film(root, ident="demo", created="2026-12-17T03:10:55Z"):
    folder = root / ident
    folder.mkdir(parents=True)
    (folder / "cover.jpg").write_bytes(JPEG)
    (folder / "film.mp4").write_bytes(MOVIE)
    doc = {
        "id": ident,
        "createdAt": created,
        "asOf": "2025-10-31",
        "provider": "Historical replay",
        "lead": "AMZN",
        "change": 440.89,
        "total": 44278.65,
        "voice": "heart",
        "music": True,
        "length": "quick",
        "style": brief.DEFAULTS["style"],
        "director": "Studio",
        "title": "A closing bell",
        "duration": 2.0,
        "chapters": [
            {
                "id": "intro",
                "symbol": "AMZN",
                "at": 0,
                "duration": 2,
                "text": "Here’s your brief.",
                "title": "Your portfolio",
                "stat": "+$440.89",
            }
        ],
    }
    (folder / "episode.json").write_text(json.dumps(doc))
    return doc


def render(snapshot, settings, root, progress):
    progress("Animating", 0.55)
    return film(root, "episode-" + str(len(list(root.iterdir()))))


class Isolated(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.support = self.root / "support"
        self.cache = self.root / "cache"
        self.now = datetime(2026, 12, 16, 6, 49)
        self.snapshot = self.enterContext(patch.object(market, "snapshot", side_effect=OSError(SECRET)))
        self.provider = self.enterContext(patch.object(inspire, "_request_json", side_effect=OSError(SECRET)))
        self.render = Mock(side_effect=render)
        self.app = self.restart()
        self.entered, self.release = threading.Event(), threading.Event()
        self.addCleanup(self.release.set)

    def restart(self):
        app = b.Bridge(self.support, self.cache, now=lambda: self.now, render=self.render)
        self.addCleanup(app.stop)
        return app

    def wait(self, status="ready"):
        self.app.worker.join(timeout=3)
        self.assertFalse(self.app.worker.is_alive())
        self.assertEqual(self.app.job["status"], status)
        return self.app.job

    def blocked(self, *args):
        args[-1]("Animating", 0.52)
        self.entered.set()
        if not self.release.wait(3):
            raise RuntimeError()
        return render(*args)


class LocalFiles(Isolated):
    def test_owner_only_pairing_survives_a_restart(self):
        path = self.support / "token"
        self.assertRegex(path.read_text(), r"^[a-f0-9]{64}$")
        self.assertEqual(path.stat().st_mode & 0o777, 0o600)
        self.assertEqual(self.support.stat().st_mode & 0o777, 0o700)
        self.assertEqual(self.app.token, self.restart().token)
        self.snapshot.assert_not_called()
        self.provider.assert_not_called()
        self.assertIsNone(self.app.state()["personal"])
        self.assertIsNone(self.app.job)

    def test_no_symlink_pairing_or_malformed_secret(self):
        path = self.support / "token"
        path.write_text("weak")
        with self.assertRaises(OSError):
            self.restart()
        other = self.root / "other"
        path.rename(other)
        path.symlink_to(other)
        with self.assertRaises(OSError):
            self.restart()
        self.assertEqual(other.read_text(), "weak")

    def test_corrupt_morning_settings_disable_automatic_work(self):
        for raw in [
            '{"settings":{"enabled":true},"first":"bad-date","last":null}',
            '{"settings":{"enabled":false,"minute":400},"first":"2026-12-12","last":null}',
        ]:
            self.app.path.write_text(raw)
            app = self.restart()
            app.tick()
            self.assertTrue(app.state()["issue"])
            self.assertFalse(app.settings["enabled"])
            self.assertIsNone(app.job)
        self.snapshot.assert_not_called()

    def test_cold_and_corrupt_cached_data_do_not_trigger_network(self):
        with patch.object(market, "cached", return_value={"total": float("nan")}):
            state = self.restart().state()
        self.assertIsNone(state["personal"])
        self.assertEqual(state["issue"], b.MARKET)
        self.snapshot.assert_not_called()


class MarketJobs(Isolated):
    def setUp(self):
        self.fetch = market.snapshot
        # Keep these mocks active through worker cleanup, including test failures.
        self.key = self.enterContext(patch.object(market, "_key", return_value="test-placeholder"))
        self.request = self.enterContext(patch.object(market, "_request", side_effect=AssertionError()))
        super().setUp()

    def test_only_known_steps_reach_the_job_and_progress_never_rewinds(self):
        observed = []

        def prices(folder, *, refresh, progress, wait):
            for stage, count in [
                ("prices", 0), ("prices", 5), ("limited", 5), ("prices", 5),
                (SECRET, 5), ("prices", 999), ("prices", 7),
                ("limited", 8), ("headlines", 8),
            ]:
                progress(stage, count)
                observed.append(self.app.state()["job"])
            return dict(market.historical(), provider="Massive")

        self.snapshot.side_effect = prices
        self.app.post("/generate", {"edition": "personal"})
        self.wait()
        self.assertEqual([job["phase"] for job in observed], [
            "Checking price 1 of 8", "Checking price 6 of 8", "Waiting for Massive · 5/8",
            "Checking price 6 of 8", "Checking price 6 of 8", "Checking price 6 of 8",
            "Checking price 8 of 8", "Waiting for Massive · news", "Checking headlines",
        ])
        fractions = [job["progress"] for job in observed]
        self.assertEqual(fractions, sorted(fractions))
        self.assertEqual(fractions[1:4], [fractions[1]] * 3)
        self.assertGreater(fractions[1], 0.02)
        self.assertLess(fractions[-1], 0.07)
        self.assertNotIn(SECRET, json.dumps(observed))

    def cancel_during_wait(self, label):
        self.snapshot.side_effect = self.fetch
        original_wait = self.app._market_wait

        def waiting(seconds):
            self.entered.set()
            original_wait(seconds)

        with patch.object(self.app, "_market_wait", side_effect=waiting):
            job = self.app.post("/generate", {"edition": "personal"})
            self.assertTrue(self.entered.wait(2))
            self.assertEqual(self.app.state()["job"]["phase"], label)
            self.app.post("/cancel", {"id": job["id"]})
            stopped = self.wait("cancelled")
        self.request.assert_not_called()
        self.assertIsNone(stopped["error"])
        self.assertEqual(self.app.state()["issue"], "")
        self.render.assert_not_called()

    def test_real_quota_wait_cancels_without_request_cache_replacement_or_error(self):
        folder = self.cache / "market"
        folder.mkdir()
        reservations = [time.time()] * 5
        market._write(folder / "requests.json", reservations)
        self.cancel_during_wait("Waiting for Massive · 0/8")
        self.assertEqual(market._read(folder / "requests.json"), reservations)
        self.assertFalse((folder / "snapshot.json").exists())

    def test_cancel_behind_another_refresh_does_not_wait_for_its_lock(self):
        with market._lock:
            self.cancel_during_wait("Waiting for refresh")
        self.key.assert_not_called()

    def test_standalone_refresh_does_not_inherit_the_cancelled_job(self):
        self.app.cancelled.set()
        self.snapshot.side_effect = None
        self.snapshot.return_value = dict(market.historical(), provider="Massive")
        self.app._refresh()
        self.snapshot.assert_called_once_with(self.cache / "market", refresh=True)
        self.assertIsNone(self.app.job)
        self.assertEqual(self.app.state()["issue"], "")
        self.assertEqual(self.app.personal["provider"], "Massive")


class Morning(Isolated):
    def enable(self, minute=420):
        self.app.post("/settings", {"enabled": True, "minute": minute, "edition": "replay"})

    def test_new_schedule_after_zero_seconds_starts_tomorrow(self):
        self.now = self.now.replace(hour=7, minute=0, microsecond=1)
        self.enable()
        self.app.tick()
        self.assertIsNone(self.app.state()["morningJob"])
        self.app = self.restart()
        self.now = self.now.replace(day=17, hour=6, minute=50)
        self.app.tick()
        self.wait()
        self.assertEqual(self.app.state()["morningJob"]["alertDate"], "2026-12-17")

    def test_exact_minute_and_later_edits_claim_only_one_morning(self):
        self.now = self.now.replace(hour=7, minute=0)
        self.enable()
        self.app.tick()
        first = self.wait()
        self.enable(430)
        self.app.tick()
        self.assertEqual(self.render.call_count, 1)
        self.assertEqual(self.app.state()["morningJob"]["id"], first["id"])

    def test_ten_minutes_before_and_no_repeat_even_after_restart(self):
        self.enable()
        self.app.tick()
        self.assertIsNone(self.app.job)
        self.now = self.now.replace(minute=50)
        self.app.tick()
        self.assertEqual(self.wait()["trigger"], "morning")
        self.app = self.restart()
        self.now = self.now.replace(hour=19)
        self.app.tick()
        self.assertIsNone(self.app.job)
        self.now = self.now.replace(day=17, hour=12)
        self.app.tick()  # The Mac slept through its target minute.
        self.wait()
        self.assertEqual(self.render.call_count, 2)
        self.snapshot.assert_not_called()

    def test_midnight_uses_the_alert_date(self):
        self.now = self.now.replace(hour=23, minute=49)
        self.enable(0)
        self.app.tick()
        self.assertIsNone(self.app.job)
        self.now = self.now.replace(minute=50)
        self.app.tick()
        job = self.wait()
        self.now = self.now.replace(day=17, hour=0, minute=0)
        self.app = self.restart()
        self.app.tick()
        self.assertIsNone(self.app.job)
        self.assertEqual(self.app.state()["morningJob"], dict(job, alertDate="2026-12-17"))
        self.assertEqual(self.render.call_count, 1)

    def test_repeated_local_hour_does_not_repeat_a_render(self):
        self.now = datetime(2026, 11, 1, 1, 20)
        self.enable(90)
        self.app.tick()
        self.wait()
        self.now = self.now.replace(fold=1)
        self.app.tick()
        self.assertEqual(self.render.call_count, 1)

    def test_newly_enabled_next_minute_and_disabled(self):
        self.enable(408)  # 06:48 has already passed when the switch is turned on.
        self.app.tick()
        self.assertIsNone(self.app.job)
        self.enable(410)
        self.app.tick()
        self.wait()
        self.app.post("/settings", {"enabled": False})
        self.app = self.restart()
        self.now = self.now.replace(day=17, hour=10)
        self.app.tick()
        self.assertIsNone(self.app.job)

    def test_catch_up_when_a_manual_job_finishes(self):
        self.now = self.now.replace(hour=23, minute=55)
        self.render.side_effect = self.blocked
        self.addCleanup(self.release.set)
        self.app.post("/generate", {"edition": "replay"})
        self.assertTrue(self.entered.wait(2))
        self.enable(5)
        self.app.tick()
        self.assertIsNone(self.app.last)
        self.assertIsNone(self.app.state()["morningJob"])
        self.now = self.now.replace(day=17, hour=0, minute=6)
        self.release.set()
        self.wait()
        self.app.tick()
        self.assertEqual(self.wait()["trigger"], "morning")
        self.assertEqual(self.app.state()["morningJob"]["alertDate"], "2026-12-17")
        self.assertEqual(self.render.call_count, 2)

    def test_manual_job_does_not_replace_the_daily_reel_even_after_restart(self):
        self.enable(410)
        self.app.tick()
        morning = dict(self.wait(), alertDate="2026-12-16")
        self.app.post("/generate", {"edition": "replay"})
        manual = self.wait()
        state = self.app.state()
        self.assertNotEqual(morning["episode"], manual["episode"])
        self.assertEqual(state["job"], manual)
        self.assertEqual(state["morningJob"], morning)
        self.app = self.restart()
        self.assertIsNone(self.app.state()["job"])
        self.assertEqual(self.app.state()["morningJob"], morning)
        self.app.post("/delete", {"id": morning["episode"]})
        missing = self.app.state()["morningJob"]
        self.assertEqual(missing["status"], "failed")
        self.assertIsNone(missing["episode"])
        self.assertIn("no longer", missing["error"])

    def test_completion_preserves_settings_edited_during_render(self):
        self.render.side_effect = self.blocked
        self.addCleanup(self.release.set)
        self.enable(410)
        self.app.tick()
        self.assertTrue(self.entered.wait(2))
        running = self.app.state()["morningJob"]
        self.assertEqual(running["status"], "running")
        self.assertEqual(running["progress"], 0.52)
        self.app.post("/settings", {"enabled": False, "voice": "michael"})
        self.release.set()
        self.wait()
        after = self.restart()
        self.assertFalse(after.settings["enabled"])
        self.assertEqual(after.settings["voice"], "michael")
        self.assertEqual(after.state()["morningJob"]["status"], "ready")

    def test_failure_to_save_result_keeps_claim_and_does_not_replay_another_film(self):
        self.render.side_effect = self.blocked
        self.addCleanup(self.release.set)
        self.enable(410)
        self.app.tick()
        self.assertTrue(self.entered.wait(2))
        with patch.object(b.os, "fsync", side_effect=OSError(errno.ENOSPC, SECRET)):
            self.release.set()
            completed = self.wait()
        self.assertEqual(self.app.state()["issue"], b.STORAGE)
        self.app = self.restart()
        self.app.tick()
        self.assertIsNone(self.app.job)
        interrupted = self.app.state()["morningJob"]
        self.assertEqual(interrupted["id"], completed["id"])
        self.assertEqual(interrupted["status"], "failed")
        self.assertEqual(interrupted["error"], b.INTERRUPTED)
        self.assertIsNone(interrupted["episode"])
        self.assertEqual(self.render.call_count, 1)

    def test_cancelled_morning_survives_restart(self):
        self.render.side_effect = self.blocked
        self.addCleanup(self.release.set)
        self.enable(410)
        self.app.tick()
        self.assertTrue(self.entered.wait(2))
        self.app.post("/cancel", {"id": self.app.job["id"]})
        self.release.set()
        self.wait("cancelled")
        self.app = self.restart()
        self.app.tick()
        self.assertEqual(self.app.state()["morningJob"]["status"], "cancelled")
        self.assertEqual(self.render.call_count, 1)

    def test_reservation_failure_and_failed_job_do_not_repeat(self):
        self.enable(410)
        with patch.object(b.os, "fsync", side_effect=OSError(errno.ENOSPC, SECRET)):
            self.app.tick()
        self.assertIsNone(self.app.job)
        self.assertEqual(self.app.state()["issue"], b.STORAGE)
        self.render.side_effect = OSError(errno.ENOSPC, SECRET)
        self.app.tick()
        self.assertEqual(self.wait("failed")["error"], b.STORAGE)
        self.assertNotIn(SECRET, self.app.path.read_text())
        self.app = self.restart()
        self.app.tick()
        self.assertIsNone(self.app.job)
        self.assertEqual(self.app.state()["morningJob"]["error"], b.STORAGE)
        self.assertEqual(self.render.call_count, 1)

    def test_untrusted_or_legacy_history_does_not_disable_the_schedule_or_reveal_errors(self):
        self.enable(410)
        self.app.tick()
        self.wait()
        raw = json.loads(self.app.path.read_text())
        raw["morningJob"].update(status="failed", failure=SECRET, error=SECRET)
        self.app.path.write_text(json.dumps(raw))
        state = self.restart().state()
        self.assertEqual(state["morningJob"]["error"], b.RENDER)
        self.assertIsNone(state["morningJob"]["episode"])
        self.assertNotIn(SECRET, json.dumps(state))
        del raw["morningJob"]
        self.app.path.write_text(json.dumps(raw))
        legacy = self.restart()
        legacy.tick()
        self.assertTrue(legacy.settings["enabled"])
        self.assertIsNone(legacy.state()["morningJob"])
        self.assertIsNone(legacy.job)


class HTTP(Isolated):
    def setUp(self):
        super().setUp()
        self.server = b.Server(self.app, port=0)
        self.assertEqual(self.server.server_address[0], "127.0.0.1")
        self.assertNotEqual(self.server.server_port, b.PORT)
        self.thread = threading.Thread(target=self.server.serve_forever, args=(0.01,), daemon=True)
        self.thread.start()
        self.addCleanup(self.server.server_close)
        self.addCleanup(self.thread.join, 3)
        self.addCleanup(self.server.shutdown)
        self.addCleanup(self.release.set)

    def call(self, path, body=None, expected=200, *, method=None, headers=None):
        conn = http.client.HTTPConnection(*self.server.server_address, timeout=3)
        opts = {"Authorization": "Bearer " + self.app.token, "Content-Type": "application/json"}
        opts.update(headers or {})
        if isinstance(body, dict):
            body = json.dumps(body).encode()
        method = method or ("POST" if body is not None else "GET")
        try:
            conn.request(method, path, body=body, headers=opts)
            response = conn.getresponse()
            data = response.read()
            self.assertEqual(response.status, expected)
            self.assertEqual(response.getheader("Content-Length"), str(len(data)))
            self.assertEqual(response.getheader("Cache-Control"), "no-store")
            self.assertIsNone(response.getheader("Access-Control-Allow-Origin"))
            self.assertNotIn(self.app.token.encode(), data)
            self.assertNotIn(SECRET.encode(), data)
            if response.getheader("Content-Type") in b.MEDIA.values():
                self.assertEqual(response.getheader("Content-Type"), b.MEDIA[path.split("/")[-1]])
                return data
            result = json.loads(data)
            self.assertIsInstance(result, dict)
            if expected >= 400:
                self.assertEqual(set(result), {"error", "code"})
            return result
        finally:
            conn.close()

    def test_auth_origin_host_methods_and_private_logs(self):
        output = io.StringIO()
        with redirect_stderr(output):
            for path, body in [
                ("/state", None),
                ("/job", None),
                ("/file/x/film.mp4", None),
                ("/refresh", {}),
                ("/delete", {"id": "x"}),
                ("/settings", {}),
            ]:
                self.call(path, body, 401, headers={"Authorization": "Bearer wrong"})
            self.call("/state", expected=403, headers={"Origin": "null"})
            self.call("/state", expected=403, headers={"Host": "example.invalid"})
            self.call("/state?token=" + self.app.token, expected=404)
            self.call("//state", expected=400)
            self.call("/state", expected=405, method="OPTIONS")
            self.call("/state", expected=405, method="PUT")
            self.call("/state", expected=400, headers={"Transfer-Encoding": "chunked"})
        self.assertEqual(output.getvalue(), "")
        self.snapshot.assert_not_called()

    def test_require_one_host_and_one_bearer_even_on_get(self):
        host = "localhost:" + str(self.server.server_port)
        auth = "Bearer " + self.app.token
        for headers, status in [
            ({"Host": [host]}, 401),
            ({"Host": [host], "Authorization": [auth, auth]}, 401),
            ({"Host": [host, host], "Authorization": [auth]}, 403),
            ({"Authorization": [auth]}, 403),
            ({"Host": [host], "Authorization": [auth], "Content-Length": ["0", "0"]}, 400),
        ]:
            conn = http.client.HTTPConnection(*self.server.server_address, timeout=3)
            try:
                conn.putrequest("GET", "/state", skip_host=True)
                for name, entries in headers.items():
                    for entry in entries:
                        conn.putheader(name, entry)
                conn.endheaders()
                reply = conn.getresponse()
                self.assertEqual(reply.status, status)
                self.assertEqual(set(json.loads(reply.read())), {"code", "error"})
            finally:
                conn.close()

    def test_enabled_clock_runs_without_polling_the_app(self):
        self.call("/settings", {"edition": "replay", "minute": 410, "enabled": True})
        for _ in range(200):
            if self.app.worker is not None and self.app.worker.ident is not None:
                break
            time.sleep(0.01)
        self.assertIsNotNone(self.app.worker)
        job = self.wait()
        self.assertEqual(job["trigger"], "morning")
        state = self.call("/state")
        self.assertEqual(len(state["episodes"]), 1)
        self.assertEqual(state["morningJob"], dict(job, alertDate="2026-12-16"))
        self.assertEqual(self.call("/job")["job"], job)

    def test_malformed_oversized_and_invalid_preferences(self):
        for body in [
            b"",
            b"{",
            b"[]",
            b"null",
            b"\xff",
            b'{"minute":NaN}',
            b'{"minute":1e999}',
            b'{"minute":1,"minute":2}',
            b'{"music":"\\ud800"}',
            b"[" * 1500,
        ]:
            self.call("/settings", body, 400)
        self.call("/settings", b"x" * (b.MAX_BODY + 1), 413)
        self.call("/refresh", {}, 415, headers={"Content-Type": "text/plain"})
        for invalid in [
            {"voice": SECRET},
            {"enabled": 1},
            {"minute": 1440},
            {"style": {}},
            {"style": dict(brief.DEFAULTS["style"], pace=True)},
            {"other": 1},
        ]:
            self.call("/settings", invalid, 400)
            self.call("/generate", invalid, 400)
        self.call("/delete", {}, 400)
        self.call("/cancel", {}, 400)
        self.call("/refresh", {"url": SECRET}, 400)
        self.call("/unknown", {}, 404)
        self.assertIsNone(self.app.job)
        self.assertFalse(self.app.path.exists())

    def test_settings_replace_atomically_or_leave_previous_state(self):
        self.assertEqual(self.call("/settings", {"voice": "michael", "music": False}), {"ok": True})
        self.assertEqual(self.app.path.stat().st_mode & 0o777, 0o600)
        before = self.call("/state")["settings"]
        with patch.object(b.os, "fsync", side_effect=OSError(errno.ENOSPC, SECRET)):
            self.assertEqual(self.call("/settings", {"music": True}, 500)["code"], "storage")
        self.assertEqual(self.restart().settings, before)
        self.assertEqual(self.call("/state")["settings"], before)
        self.call("/settings", {"length": "quick"})
        after = self.call("/state")["settings"]
        self.assertEqual(after, brief.preferences({"length": "quick"}))

    def test_job_polling_busy_and_cancel(self):
        self.assertIsNone(self.call("/job")["job"])
        self.render.side_effect = self.blocked
        job = self.call("/generate", {"edition": "replay"})
        self.assertEqual((job["status"], job["trigger"]), ("running", "manual"))
        self.assertTrue(self.entered.wait(2))
        self.assertEqual(self.call("/job")["job"]["progress"], 0.52)
        self.call("/generate", {"edition": "personal"}, 409)
        self.call("/cancel", {"id": "stale"}, 404)
        self.call("/cancel", {"id": job["id"]})
        self.release.set()
        self.wait("cancelled")
        self.assertEqual(self.call("/state")["episodes"], [])
        self.snapshot.assert_not_called()
        self.call("/generate", {"edition": "replay"})
        ready = self.wait()
        self.assertEqual(ready["progress"], 1)
        self.assertEqual(self.call("/state")["episodes"][0]["id"], ready["episode"])
        self.assertEqual(self.call("/job")["job"], ready)

    def test_network_and_renderer_exceptions_are_sanitized(self):
        self.call("/generate", {"edition": "personal"})
        self.assertEqual(self.wait("failed")["error"], b.MARKET)
        self.assertEqual(self.call("/state")["issue"], b.MARKET)
        self.render.side_effect = RuntimeError(SECRET)
        self.call("/generate", {"edition": "replay"})
        self.assertEqual(self.wait("failed")["error"], b.RENDER)
        self.assertIsNone(self.call("/job")["job"]["episode"])

    def test_malformed_refresh_preserves_last_usable_data_without_logging(self):
        self.snapshot.side_effect = [
            dict(market.historical(), provider="Massive"),
            None,
            {"provider": "Massive", "total": float("nan")},
        ]
        self.call("/refresh", {})
        saved = self.refreshed()["personal"]
        output = io.StringIO()
        with redirect_stderr(output):
            for _ in range(2):
                self.call("/refresh", {})
                state = self.refreshed()
                self.assertEqual(state["personal"], saved)
                self.assertEqual(state["issue"], b.MARKET)
        self.assertEqual(output.getvalue(), "")

    def test_refresh_nonblocking_coalesced_and_recoverable(self):
        def offline(*args, **kwargs):
            self.entered.set()
            self.release.wait(3)
            raise market.MarketError(SECRET)

        self.snapshot.side_effect = offline
        self.call("/refresh", {})
        self.assertTrue(self.entered.wait(2))
        self.call("/refresh", {})
        self.assertTrue(self.call("/state")["refreshing"])
        self.call("/generate", {"edition": "replay"})
        self.wait()
        self.snapshot.assert_called_once_with(self.cache / "market", refresh=True)
        self.release.set()
        self.assertEqual(self.refreshed()["issue"], b.MARKET)
        self.snapshot.side_effect = None
        self.snapshot.return_value = dict(market.historical(), provider="Massive")
        self.call("/refresh", {})
        state = self.refreshed()
        self.assertEqual(state["issue"], "")
        self.assertEqual(state["personal"]["provider"], "Massive")
        self.call("/generate", {"edition": "personal"})
        self.wait()
        self.assertEqual(self.render.call_args.args[0]["provider"], "Massive")

    def refreshed(self):
        for _ in range(100):
            state = self.call("/state")
            if not state["refreshing"]:
                return state
            time.sleep(0.01)
        self.fail("Refresh worker did not stop.")

    def test_youtube_canonical_cache_typed_errors_and_throttle(self):
        url = "https://youtu.be/abcdefghijk?share=private"
        profile = dict(inspire.style_preset("ink"), confidence=0.83, seen=True)
        self.provider.side_effect = None
        self.provider.return_value = {"candidates": [{"content": {"parts": [{"text": json.dumps(profile)}]}}]}
        first = self.call("/youtube", {"url": url})
        self.assertNotIn("private", first["url"])
        self.assertEqual(self.call("/youtube", {"url": url}), first)
        self.provider.assert_called_once()
        cached = list((self.cache / "styles").glob("*.json"))
        self.assertEqual(len(cached), 1)
        self.assertEqual(cached[0].stat().st_mode & 0o777, 0o600)
        self.assertEqual(self.call("/youtube", {"url": SECRET}, 400)["code"], "invalid_url")
        self.provider.side_effect = inspire.InspireError("billing", SECRET)
        other = {"url": "https://youtu.be/zbcdefghijk"}
        self.assertEqual(self.call("/youtube", other, 402)["code"], "billing")
        self.provider.side_effect = OSError(SECRET)
        self.assertEqual(self.call("/youtube", other, 503)["code"], "network")
        self.call("/youtube", {"url": url})
        self.assertEqual(self.call("/youtube", other, 429)["code"], "rate_limit")

    def test_library_sorting_bad_manifests_streaming_and_safe_delete(self):
        root = self.app.films
        film(root, "older", "2026-12-16T03:10:55Z")
        film(root, "latest")
        for ident in ("broken", "missing", "wrong", "empty", "invalid"):
            film(root, ident)
        (root / "broken/episode.json").write_text("{")
        (root / "missing/cover.jpg").unlink()
        (root / "wrong/episode.json").write_bytes((root / "older/episode.json").read_bytes())
        (root / "empty/film.mp4").write_bytes(b"")
        (root / "invalid/episode.json").write_text('{"id":"invalid"}')
        self.assertEqual([e["id"] for e in self.call("/state")["episodes"]], ["latest", "older"])
        self.assertEqual(self.call("/file/latest/cover.jpg"), JPEG)
        self.assertEqual(self.call("/file/latest/film.mp4"), MOVIE)
        self.call("/delete", {"id": "latest"})
        self.assertFalse((root / "latest").exists())
        self.call("/file/latest/film.mp4", expected=404)
        self.call("/delete", {"id": "latest"}, 404)
        (root / "older/keep").write_text("preserve")
        self.call("/delete", {"id": "older"}, 409)
        self.assertEqual((root / "older/keep").read_text(), "preserve")

    def test_forbid_traversal_symlink_hardlink_and_unlisted_files(self):
        root = self.app.films
        film(self.root, "external")
        film(root, "valid")
        (root / "external").symlink_to(self.root / "external", target_is_directory=True)
        for name in ("soft", "hard"):
            film(root, name)
            movie = root / name / "film.mp4"
            movie.unlink()
            if name == "soft":
                movie.symlink_to(self.support / "token")
            else:
                os.link(self.root / "external/film.mp4", movie)
        for name in ("..", "../external", "%2e%2e", "valid%2f..", "soft", "hard", "external", ".render-a"):
            self.call("/file/" + name + "/film.mp4", expected=404)
            self.call("/delete", {"id": name}, 404)
        self.call("/file/valid/episode.json", expected=404)
        self.call("/file/valid/film.mp4?secret=1", expected=404)
        self.assertEqual([x["id"] for x in self.call("/state")["episodes"]], ["valid"])
        self.assertEqual((self.root / "external/film.mp4").read_bytes(), MOVIE)
        self.assertEqual((self.support / "token").read_text(), self.app.token)


if __name__ == "__main__":
    unittest.main()
