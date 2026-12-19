"""Exercise the launcher without running Xcode, a simulator or the companion."""

import json
import os
import plistlib
import tempfile
import unittest
from contextlib import ExitStack
from pathlib import Path
from unittest.mock import call, patch

from tools import run_simulator as launcher


class LauncherTests(unittest.TestCase):
    def setUp(self):
        stack = ExitStack()
        self.addCleanup(stack.close)
        self.printed = stack.enter_context(patch("builtins.print"))
        stack.enter_context(patch.dict(os.environ, CASTLE_DEVICE_ID="b"))
        derived = Path(stack.enter_context(tempfile.TemporaryDirectory()))
        stack.enter_context(patch.object(launcher, "DERIVED", derived))
        self.bundle = derived / "Build/Products/Debug-iphonesimulator/CastleAM.app"
        self.bundle.mkdir(parents=True)
        info = plistlib.dumps({"CFBundleIdentifier": "org.test.castle"})
        (self.bundle / "Info.plist").write_bytes(info)
        self.focus_bundle = self.bundle.with_name("CastleFocus.app")
        self.focus_bundle.mkdir()
        focus_info = plistlib.dumps({"CFBundleIdentifier": "org.test.castle.focus"})
        (self.focus_bundle / "Info.plist").write_bytes(focus_info)

        self.build = stack.enter_context(patch.object(launcher.subprocess, "run"))
        self.output = stack.enter_context(patch.object(launcher, "output"))
        self.commands = stack.enter_context(patch.object(launcher, "run"))
        self.show = stack.enter_context(patch.object(launcher, "show_phone"))
        self.models = stack.enter_context(patch.object(launcher, "prepare_narration"))
        self.pair = stack.enter_context(patch.object(launcher, "pair"))
        self.probe = stack.enter_context(patch.object(launcher, "probe", return_value=True))
        forbidden = AssertionError("Unexpected attempt to start a companion")
        stack.enter_context(patch.object(launcher.subprocess, "Popen", side_effect=forbidden))

    def devices(self, state):
        devices = {
            "runtime.iOS-16-4": [dict(name="iPhone 12", udid="A", state="Booted")],
            "runtime.iOS-26-0": [
                dict(name="iPhone 17e", udid="B", state=state),
                dict(name="iPhone 17", udid="C", state="Booted"),
            ],
        }
        self.output.return_value = json.dumps({"devices": devices})

    def focus_devices(self):
        demo = dict(name="Castle Focus Demo", deviceTypeIdentifier="device.iPhone-17e")
        devices = {
            "runtime.iOS-26-4": [dict(**demo, udid="A", state="Booted")],
            "runtime.iOS-26-5": [dict(name="iPhone 14", udid="B", state="Booted")],
            "runtime.iOS-27-3": [
                dict(**demo, udid="D", state="Shutdown"),
                dict(**demo, udid="E", state="Booted", isAvailable=False),
                dict(name="Castle Focus Demo", deviceTypeIdentifier="device.iPad", udid="F", state="Booted"),
            ],
        }
        self.output.return_value = json.dumps({"devices": devices})

    def test_preview_leaves_pairing_alone_and_only_uses_the_selected_iphone(self):
        for state in ("Booted", "Booting", "Shutdown"):
            with self.subTest(state=state):
                self.devices(state)
                launcher.main(preview=True)
                self.assertIn("platform=iOS Simulator,id=B", self.build.call_args.args[0])
                flags = ["-b"] if state == "Shutdown" else []
                self.assertEqual(self.commands.call_args_list, [
                    call("xcrun", "simctl", "bootstatus", "B", *flags),
                    call("xcrun", "simctl", "install", "B", self.bundle),
                    call("xcrun", "simctl", "launch", "B", "org.test.castle"),
                ])
                self.commands.reset_mock()
                self.show.assert_called_with("B")
        self.models.assert_not_called()
        self.pair.assert_not_called()
        self.probe.assert_not_called()

    def test_full_launch_reuses_healthy_companion(self):
        self.devices("Booted")
        launcher.main()
        build = self.build.call_args.args[0]
        self.assertEqual(build[build.index("-scheme") + 1], "CastleAM")
        self.assertNotIn("CASTLE_FOCUS_MODE=CASTLE_PAIRED", build)
        self.models.assert_called_once_with()
        self.probe.assert_called_once_with()
        self.pair.assert_called_once_with("B", "org.test.castle")
        self.show.assert_called_once_with("B")

    def test_auto_selection_skips_older_ios_and_honors_an_explicit_choice(self):
        self.devices("Shutdown")
        os.environ.pop("CASTLE_DEVICE_ID")
        self.assertEqual(launcher.iphone()["udid"], "C")
        os.environ["CASTLE_DEVICE_ID"] = "A"
        with self.assertRaisesRegex(SystemExit, "CASTLE_DEVICE_ID"):
            launcher.main(preview=True)
        self.build.assert_not_called()
        self.commands.assert_not_called()

    def test_focus_preview_uses_standalone_build_on_named_device_and_manual_permissions(self):
        os.environ.pop("CASTLE_DEVICE_ID")
        self.focus_devices()
        launcher.main(focus=True, preview=True)
        build = self.build.call_args.args[0]
        self.assertEqual(build[build.index("-scheme") + 1], "CastleFocus")
        self.assertIn("platform=iOS Simulator,id=D", build)
        self.assertIn("CODE_SIGNING_ALLOWED=YES", build)
        self.assertIn("CODE_SIGN_IDENTITY=-", build)
        overrides = ("CODE_SIGN_ENTITLEMENTS=", "CASTLE_FOCUS_MODE=")
        self.assertFalse(any(str(arg).startswith(overrides) for arg in build))
        self.assertEqual(self.commands.call_args_list, [
            call("xcrun", "simctl", "bootstatus", "D", "-b"),
            call("xcrun", "simctl", "install", "D", self.focus_bundle),
            call("xcrun", "simctl", "launch", "D", "org.test.castle.focus"),
        ])
        self.show.assert_called_once_with("D")
        self.models.assert_not_called()
        self.probe.assert_not_called()
        self.pair.assert_not_called()
        self.assertIn("news.ycombinator.com", str(self.printed.call_args_list))

    def test_focus_pairing_honors_explicit_ios_26_5_device_and_uses_its_own_container(self):
        self.focus_devices()
        launcher.main(focus=True)
        build = self.build.call_args.args[0]
        self.assertEqual(build[build.index("-scheme") + 1], "CastleFocus")
        self.assertIn("platform=iOS Simulator,id=B", build)
        self.assertIn("CASTLE_FOCUS_MODE=CASTLE_PAIRED", build)
        self.assertEqual(self.commands.call_args_list, [
            call("xcrun", "simctl", "bootstatus", "B"),
            call("xcrun", "simctl", "install", "B", self.focus_bundle),
            call("xcrun", "simctl", "launch", "B", "org.test.castle.focus"),
        ])
        self.models.assert_called_once_with()
        self.probe.assert_called_once_with()
        self.pair.assert_called_once_with("B", "org.test.castle.focus")
        self.show.assert_called_once_with("B")
        self.assertIn("Safari sites", str(self.printed.call_args_list))

    def test_focus_rejects_old_requested_and_missing_runtimes_before_mac_setup(self):
        os.environ["CASTLE_DEVICE_ID"] = "a"
        self.focus_devices()
        with self.assertRaisesRegex(SystemExit, "CASTLE_DEVICE_ID.*iOS 26[.]5"):
            launcher.main(focus=True)
        os.environ.pop("CASTLE_DEVICE_ID")
        self.devices("Booted")
        with self.assertRaisesRegex(SystemExit, "Add an iPhone.*iOS 26[.]5"):
            launcher.main(focus=True)
        self.build.assert_not_called()
        self.commands.assert_not_called()
        self.models.assert_not_called()
        self.pair.assert_not_called()
        self.probe.assert_not_called()

    def test_focus_without_named_device_falls_back_to_available_iphone(self):
        os.environ.pop("CASTLE_DEVICE_ID")
        self.focus_devices()
        devices = json.loads(self.output.return_value)["devices"]
        devices["runtime.iOS-27-3"][0]["state"] = "Creating"
        self.output.return_value = json.dumps({"devices": devices})
        self.assertEqual(launcher.iphone(focus=True)["udid"], "B")
