"""Local sharing tests. No real support directory, notifications, processes or sockets."""

import hashlib
import io
import json
import os
import plistlib
import shutil
import tempfile
import unittest
from contextlib import ExitStack, redirect_stderr, redirect_stdout
from datetime import timedelta
from pathlib import Path
from unittest.mock import patch

from server import bridge, brief, market, phone_publication as sharing
from tests.test_phone_export import FIXTURE, IDENT, NOW, SECRET, fixture
from tools import phone_folder as command


class PhoneFolder(unittest.TestCase):
    def setUp(self):
        stack = ExitStack()
        self.addCleanup(stack.close)
        self.root = Path(stack.enter_context(tempfile.TemporaryDirectory())).resolve()
        self.support = self.root / "Support"
        self.folder = self.root / "My Private Folder"
        self.folder.mkdir(mode=0o755)
        self.config = self.support / sharing.CONFIG
        self.latest = self.folder / sharing.LATEST
        state = fixture()
        self.prices = state["personal"]
        self.episode = state["episodes"][0]
        self.prefs = brief.preferences(state["settings"])
        stack.enter_context(patch.object(Path, "home", return_value=self.root))
        stack.enter_context(patch.object(bridge, "SUPPORT", self.support))
        stack.enter_context(patch.object(market, "snapshot", return_value=self.prices))
        stack.enter_context(patch.object(market, "cached", return_value=None))
        stack.enter_context(patch("socket.create_connection", side_effect=AssertionError("Unexpected network")))
        stack.enter_context(patch("subprocess.Popen", side_effect=AssertionError("Unexpected process")))
        self.app = bridge.Bridge(self.support, self.root / "Cache", now=lambda: NOW, render=self.render)
        self.addCleanup(self.app.stop)

    def render(self, snapshot, prefs, films, progress):
        dest = films / self.episode["id"]
        dest.mkdir(parents=True, exist_ok=True)
        (dest / "episode.json").write_text(json.dumps(self.episode))
        for item in bridge.MEDIA:
            shutil.copyfile(FIXTURE / item, dest / item)
        return self.episode

    def run_job(self, prefs=None, status="ready"):
        self.app.start(prefs or self.prefs)
        self.app.worker.join(timeout=10)
        self.assertFalse(self.app.worker.is_alive())
        self.assertEqual(self.app.job["status"], status)

    def cli(self, args, responses=()):
        output = io.StringIO()
        with patch("builtins.input", side_effect=responses), redirect_stdout(output), redirect_stderr(output):
            command.main(args)
        self.assertNotIn(SECRET, output.getvalue())
        self.assertNotIn(self.app.token, output.getvalue())
        return output.getvalue()

    def status(self):
        return sharing.status(self.support)

    def enable(self):
        sharing.enable(self.support, self.folder)

    def publish(self, number=0, day="2026-07-06"):
        # Small stand-ins for the file-system cases. Full packet validation is tested separately.
        data = f"brief {number}".encode()
        record = dict(day=day, created=market._iso(NOW + timedelta(seconds=number)),
                      digest=hashlib.sha256(data).hexdigest())
        with patch.object(sharing, "_package", return_value=(record, data)):
            sharing.publish(self.app, self.prices, self.prefs, self.episode)
        return data

    def test_disabled_by_default_and_never_configurable_over_http(self):
        before = set(self.support.iterdir())
        with patch.object(sharing, "_package") as prepare:
            self.run_job()
            prepare.assert_not_called()
        for route in ("/settings", "/generate", "/phone-folder"):
            with self.assertRaises(bridge.Problem):
                self.app.post(route, {"phoneFolder": str(self.folder)})
        self.assertIsNone(self.status())
        self.assertEqual(before, set(self.support.iterdir()))
        self.assertEqual([], list(self.folder.iterdir()))

    def test_consent_cli_status_and_disable_preserve_schedule_and_export(self):
        self.app.configure(dict(self.prefs, enabled=True, minute=790))
        settings = self.app.path.read_bytes()
        args = ["--enable", str(self.folder)]
        for response in ("", "yes", "share"):
            self.assertIn("remains off", self.cli(args, [response]))
            self.assertIsNone(self.status())
        with patch.object(command, "choose", return_value=None):
            self.cli([], ["CHOOSE"])
        self.assertIsNone(self.status())
        output = self.cli(args, ["SHARE"])
        self.assertIn("no file-level encryption", output)
        self.assertIn("Sharing is on", output)
        self.assertEqual(self.config.stat().st_mode & 0o777, 0o600)
        self.assertEqual(self.folder.stat().st_mode & 0o777, 0o700)
        self.assertEqual([], list(self.folder.iterdir()))
        data = self.publish()
        status = self.cli(["--status"])
        self.assertIn("13:10", status)
        self.assertIn("2026-07-06", status)
        self.assertNotIn(str(self.folder), json.dumps(self.app.state()))
        self.assertNotIn(sharing.CONFIG, json.dumps(self.app.state()))
        self.cli(["--disable"])
        self.assertIsNone(self.status())
        self.assertEqual(self.app.path.read_bytes(), settings)
        self.publish(1)
        self.assertEqual(self.latest.read_bytes(), data)

    def test_schedule_publishes_just_rendered_reel_using_private_format(self):
        self.enable()
        self.app.configure(dict(self.prefs, enabled=True, minute=790))
        self.app.tick()
        self.app.worker.join(timeout=10)
        self.assertEqual(self.app.job["trigger"], "morning")
        self.assertEqual(self.app.job["status"], "ready")
        self.assertEqual(self.status()["result"], "saved")
        self.assertEqual([self.latest], list(self.folder.iterdir()))
        self.assertEqual(self.latest.stat().st_mode & 0o777, 0o600)
        data = self.latest.read_bytes()
        for marker in (SECRET.encode(), self.app.token.encode(), str(self.root).encode(), b"file://"):
            self.assertNotIn(marker, data)
        packet = plistlib.loads(data)
        self.assertEqual(set(packet), {"version", "market", "episode", "video", "cover"})
        self.assertEqual(packet["version"], 1)
        self.assertEqual(packet["video"], (FIXTURE / "film.mp4").read_bytes())
        self.assertEqual(packet["cover"], (FIXTURE / "cover.jpg").read_bytes())
        self.assertEqual(json.loads(packet["episode"])["id"], IDENT)
        self.assertEqual(json.loads(packet["market"])["news"][0]["url"], "https://news.example/story")
        self.episode.update(id="cc" * 16, createdAt=market._iso(NOW))
        self.run_job()
        updated = plistlib.loads(self.latest.read_bytes())
        self.assertEqual(json.loads(updated["episode"])["id"], "cc" * 16)

    def test_unconfirmed_prices_wrong_film_or_tampered_manifest_do_not_replace(self):
        self.enable()
        data = self.publish(-900)
        self.render(self.prices, self.prefs, self.app.films, None)
        for prices, prefs, episode in (
            (dict(self.prices, stale=True), self.prefs, self.episode),
            (dict(self.prices, provider="Historical replay"), self.prefs, self.episode),
            (dict(self.prices, asOf="2026-07-02"), self.prefs, self.episode),
            (self.prices, self.prefs, dict(self.episode, total=0)),
            (self.prices, self.prefs, dict(self.episode, title="Unrelated film")),
            (self.prices, dict(self.prefs, music=not self.episode["music"]), self.episode),
        ):
            sharing.publish(self.app, prices, prefs, episode)
            self.assertEqual(self.status()["result"], "skipped")
            self.assertEqual(self.latest.read_bytes(), data)
        (self.app.films / IDENT / "film.mp4").write_bytes(b"broken")
        sharing.publish(self.app, self.prices, self.prefs, self.episode)
        self.assertEqual(self.latest.read_bytes(), data)
        self.assertEqual(self.status()["result"], "skipped")

    def test_replay_cancellation_failure_and_publication_error_are_isolated(self):
        self.enable()
        with patch.object(sharing, "publish") as publish:
            with patch.object(market, "historical", return_value=self.prices):
                self.run_job(dict(self.prefs, edition="replay"))
            with patch.object(self.app, "render", side_effect=OSError(SECRET)):
                self.run_job(status="failed")
            def cancel(*args):
                self.app.cancelled.set()
                raise bridge.Cancelled()
            with patch.object(self.app, "render", side_effect=cancel):
                self.run_job(status="cancelled")
            publish.assert_not_called()
            publish.side_effect = OSError(SECRET)
            self.run_job()
            self.assertEqual(self.app.job["episode"], IDENT)
            self.assertIsNone(self.app.job["error"])
        self.assertFalse(self.latest.exists())

    def test_refuse_unrelated_folders_and_links(self):
        link = self.root / "link"
        link.symlink_to(self.folder)
        with self.assertRaises(ValueError):
            sharing.enable(self.support, link)
        self.folder.chmod(0o777)
        with self.assertRaises(ValueError):
            self.enable()
        self.folder.chmod(0o700)
        self.latest.write_text("owned by somebody else")
        with self.assertRaises(ValueError):
            self.enable()
        self.assertIsNone(self.status())
        self.assertEqual(self.latest.read_text(), "owned by somebody else")
        self.assertFalse(self.config.exists())

    def test_replaced_directory_or_symlink_cannot_redirect_publication(self):
        self.enable()
        old = self.root / "moved"
        self.folder.rename(old)
        self.folder.mkdir(mode=0o700)
        self.publish()
        self.assertEqual(self.status()["result"], "blocked")
        self.assertFalse(self.latest.exists())
        self.folder.rmdir()
        self.folder.symlink_to(old)
        self.publish()
        self.assertFalse(self.latest.exists())
        sharing.disable(self.support)
        self.assertIsNone(self.status())

    def test_unrecognized_modified_symlink_and_hardlink_are_never_overwritten(self):
        self.enable()
        self.latest.write_text("unrelated")
        self.publish()
        self.assertEqual(self.latest.read_text(), "unrelated")
        self.latest.unlink()
        data = self.publish()
        other = self.root / "other"
        os.link(self.latest, other)
        self.publish(1)
        self.assertEqual(self.latest.read_bytes(), data)
        self.latest.unlink()
        self.latest.symlink_to(other)
        self.publish(2)
        self.assertTrue(self.latest.is_symlink())
        self.assertEqual(other.read_bytes(), data)
        self.latest.unlink()
        self.latest.write_bytes(b"modified")
        self.latest.chmod(0o600)
        self.publish(3)
        self.assertEqual(self.latest.read_bytes(), b"modified")
        self.assertEqual(self.status()["result"], "blocked")

    def test_permissions_or_configuration_tampering_fail_closed(self):
        self.enable()
        self.folder.chmod(0o755)
        self.publish()
        self.assertEqual(self.status()["result"], "blocked")
        self.config.chmod(0o644)
        with self.assertRaises(ValueError):
            self.publish()
        old = self.root / "other"
        self.config.rename(old)
        self.config.symlink_to(old)
        with self.assertRaises(OSError):
            self.publish()
        self.assertFalse(self.latest.exists())
        self.assertTrue(self.config.is_symlink())

    def test_refresh_cannot_roll_back_previous_day_or_later_render(self):
        self.enable()
        data = self.publish(8)
        first = self.latest.stat().st_ino
        self.publish(1)
        self.publish(14, "2026-07-02")
        self.assertEqual(self.latest.read_bytes(), data)
        self.assertEqual(self.latest.stat().st_ino, first)
        latest = self.publish(9)
        self.assertEqual(self.latest.read_bytes(), latest)
        self.assertNotEqual(self.latest.stat().st_ino, first)

    def test_first_install_is_exclusive_even_when_a_file_appears_after_preflight(self):
        self.enable()
        create = sharing._create_only

        def race(folder, temp):
            self.latest.write_text("unrelated")
            create(folder, temp)

        with patch.object(sharing, "_create_only", side_effect=race):
            self.publish()
        self.assertEqual(self.status()["result"], "blocked")
        self.assertEqual(self.latest.read_text(), "unrelated")
        self.assertEqual(list(self.folder.iterdir()), [self.latest])

    def test_interrupted_install_recovers_only_its_journaled_temporary_file(self):
        self.enable()
        with patch.object(sharing, "_create_only", side_effect=OSError(SECRET)), \
                patch.object(sharing, "_discard_stage", side_effect=OSError(SECRET)):
            self.publish()
        stage = self.folder / self.status()["pending"]["file"]
        self.assertTrue(stage.is_file())
        saved = self.root / "saved-stage"
        stage.rename(saved)
        stage.symlink_to(saved)
        self.publish(1)
        self.assertTrue(stage.is_symlink())
        self.assertFalse(self.latest.exists())
        stage.unlink()
        saved.rename(stage)
        self.assertEqual(self.publish(2), self.latest.read_bytes())
        self.assertEqual(list(self.folder.iterdir()), [self.latest])
        self.assertIsNone(self.status()["pending"])

    def test_atomic_install_failure_retry_and_interrupted_acknowledgement(self):
        self.enable()
        data = self.publish()
        replace = os.replace

        def fail_file_only(src, dst, **kwargs):
            if dst == sharing.LATEST:
                raise OSError(SECRET)
            return replace(src, dst, **kwargs)

        with patch.object(os, "replace", side_effect=fail_file_only):
            self.publish(1)
        self.assertEqual(self.latest.read_bytes(), data)
        self.assertEqual(list(self.folder.iterdir()), [self.latest])
        self.assertEqual(self.status()["result"], "blocked")
        self.assertNotIn(SECRET, self.config.read_text())
        real_save = sharing._save

        def fail_ack(support, state):
            if state["result"] == "saved":
                raise OSError(SECRET)
            real_save(support, state)

        with patch.object(sharing, "_save", side_effect=fail_ack), self.assertRaises(OSError):
            self.publish(3)
        self.assertEqual(self.status()["result"], "writing")
        self.publish(2)
        self.assertEqual(self.latest.read_bytes(), b"brief 3")
        self.assertEqual(self.status()["result"], "saved")
        self.assertEqual(self.publish(4), self.latest.read_bytes())

    def test_disable_or_reselect_during_packaging_vetoes_in_flight_publication(self):
        self.enable()
        other = self.root / "second"
        other.mkdir(mode=0o700)
        def revoke(*args):
            sharing.disable(self.support)
            sharing.enable(self.support, other)
            return {}, b"must not publish"
        with patch.object(sharing, "_package", side_effect=revoke):
            sharing.publish(self.app, self.prices, self.prefs, self.episode)
        self.assertEqual(self.status()["result"], "waiting")
        self.assertFalse(self.latest.exists())
        self.assertEqual([], list(other.iterdir()))


if __name__ == "__main__":
    unittest.main()
