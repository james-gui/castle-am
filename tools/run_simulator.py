"""Launch Castle AM in an iPhone Simulator, optionally pairing the Mac renderer."""

import argparse
import json
import os
import plistlib
import re
import signal
import stat
import subprocess
import sys
import time
from contextlib import contextmanager
from http.client import HTTPConnection, HTTPException
from pathlib import Path

from server import bridge

DERIVED = Path.home() / "Library/Caches/CastleAM/DerivedData"
PAIRING_ERROR = "Couldn’t verify the Mac pairing file. See ios/RUN.md."
PORT_ERROR = f"Couldn’t verify Castle AM at 127.0.0.1:{bridge.PORT}. Check the local port and try again."


def output(*args):
    return subprocess.check_output(args, text=True).strip()


def run(*args):
    subprocess.run(args, check=True, stdout=subprocess.DEVNULL)


def iphone(*, focus=False):
    devices = json.loads(output("xcrun", "simctl", "list", "devices", "available", "-j"))["devices"]
    requested = os.getenv("CASTLE_DEVICE_ID", "").strip().upper()
    minimum = (26, 5) if focus else (17,)
    choices = []
    for runtime, group in devices.items():
        if ".iOS-" not in runtime:
            continue
        version = tuple(map(int, re.findall(r"\d+", runtime.split(".iOS-")[-1])))
        if version < minimum:
            continue
        for device in group:
            model = device.get("deviceTypeIdentifier") or device["name"]
            if "iPhone" not in model or not device.get("isAvailable", True):
                continue
            if requested and requested != device["udid"].upper():
                continue
            state = device["state"]
            if state not in ("Booted", "Booting", "Shutdown"):
                continue
            demo = focus and device["name"] == "Castle Focus Demo"
            rank = (demo, state == "Booted", state == "Booting", model.endswith("17e"), version)
            choices.append((rank, device))
    if not choices:
        requirement = "iOS " + ".".join(map(str, minimum)) + " or later"
        if requested:
            raise SystemExit(f"CASTLE_DEVICE_ID must identify an available iPhone running {requirement}.")
        raise SystemExit(f"Add an iPhone simulator with {requirement} in Xcode and try again.")
    return max(choices, key=lambda pair: pair[0])[1]


def show_phone(udid):
    developer = Path(output("xcrun", "--find", "simctl")).parents[2]
    hub = developer.parent / "Applications/DeviceHub.app"
    if hub.is_dir():
        run("open", hub)
    else:
        run("open", developer / "Applications/Simulator.app", "--args", "-CurrentDeviceUDID", udid)


def probe(token=None):
    # Require Castle's unauthenticated response before sending the pairing token.
    # HTTPConnection makes a direct loopback request, with no proxies or redirects.
    connection = HTTPConnection("127.0.0.1", bridge.PORT, timeout=3)
    try:
        headers = {} if token is None else {"Authorization": b"Bearer " + token}
        connection.request("GET", "/job", headers=headers)
        response = connection.getresponse()
        if response.getheader("Server", "").strip() != "CastleAM":
            raise SystemExit(PORT_ERROR)
        result = json.loads(response.read(8192))
        if isinstance(result, dict):
            if token is None and response.status == 401 and result.get("code") == "unauthorized":
                return True
            if token is not None and response.status == 200 and "job" in result:
                return True
    except ConnectionRefusedError:
        if token is None:
            return False
    except (HTTPException, OSError, ValueError, RecursionError):
        pass
    finally:
        connection.close()
    raise SystemExit(PORT_ERROR)


def pairing_token():
    try:
        fd = os.open(bridge.SUPPORT / "token", os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
        with os.fdopen(fd, "rb") as file:
            info = os.fstat(fd)
            if not stat.S_ISREG(info.st_mode) or info.st_uid != os.getuid() or info.st_nlink != 1:
                raise SystemExit(PAIRING_ERROR)
            token = file.read(65)
            if info.st_mode & 0o077 or not re.fullmatch(rb"[0-9a-f]{64}", token):
                raise SystemExit(PAIRING_ERROR)
    except OSError:
        raise SystemExit(PAIRING_ERROR) from None
    probe(token)
    return token


@contextmanager
def companion():
    child = None
    try:
        if not probe():
            child = subprocess.Popen(
                [sys.executable, "-m", "server.bridge"],
                start_new_session=True,
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
            deadline = time.monotonic() + 20
            while not probe():
                if child.poll() is not None or time.monotonic() >= deadline:
                    raise SystemExit("Castle AM couldn’t start. Check Mac storage and the local port.")
                time.sleep(0.15)
        yield child
    finally:
        # Let the bridge cancel its render. Never signal a previously running bridge.
        if child is not None and child.poll() is None:
            child.send_signal(signal.SIGINT)
            try:
                child.wait(timeout=8)
            except subprocess.TimeoutExpired:
                child.terminate()
                child.wait()


def pair(udid, app_id):
    token = pairing_token()
    data = Path(output("xcrun", "simctl", "get_app_container", udid, app_id, "data"))
    relative = Path("Library/Application Support/Castle")
    target = data / relative
    if not data.is_absolute() or not data.is_dir() or target.resolve() != data.resolve() / relative:
        raise SystemExit("Couldn’t find a safe Castle AM data container on this simulator.")
    bridge._private(target)
    bridge._save(target / "token", token)  # Atomic replacement with mode 0600.


def prepare_narration():
    print("Preparing local narration (354 MB on the first run).")
    # Release the audio libraries before the launcher settles in for a long session.
    try:
        subprocess.run(
            [sys.executable, "-m", "server.audio", "--install-models"], check=True, capture_output=True
        )
    except subprocess.CalledProcessError:
        raise SystemExit(
            "Couldn’t download or verify the voice files. See server/AUDIO.md or use a Preview launcher."
        ) from None


def install(phone, *, focus=False, preview=False):
    udid = phone["udid"]
    scheme = "CastleFocus" if focus else "CastleAM"
    settings = []
    if focus:
        # Preserve the app and each extension's own App Group entitlements.
        # Preview uses the project's standalone phone configuration.
        settings = ["AD_HOC_CODE_SIGNING_ALLOWED=YES", "CODE_SIGNING_ALLOWED=YES", "CODE_SIGN_IDENTITY=-"]
        if not preview:
            settings.append("CASTLE_FOCUS_MODE=CASTLE_PAIRED")
    print(f"Building Castle AM for {phone['name']}…")
    subprocess.run(
        [
            "xcodebuild",
            "-quiet",
            "-project",
            "ios/CastleAM.xcodeproj",
            "-scheme",
            scheme,
            "-configuration",
            "Debug",
            "-destination",
            f"platform=iOS Simulator,id={udid}",
            "-derivedDataPath",
            DERIVED,
            *settings,
            "build",
        ],
        check=True,
    )

    bundle = DERIVED / "Build/Products/Debug-iphonesimulator" / f"{scheme}.app"
    app_id = plistlib.loads((bundle / "Info.plist").read_bytes()).get("CFBundleIdentifier")
    if not isinstance(app_id, str) or not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9.-]*", app_id):
        raise SystemExit("Castle AM has an invalid bundle identifier. Check ios/Config.xcconfig.")
    print(f"Opening {phone['name']}…")
    # Wait for just this iPhone. Never boot a different device or erase its app data.
    boot = ["-b"] if phone["state"] == "Shutdown" else []
    run("xcrun", "simctl", "bootstatus", udid, *boot)
    run("xcrun", "simctl", "install", udid, bundle)
    return app_id


def launch(udid, app_id):
    run("xcrun", "simctl", "launch", udid, app_id)
    show_phone(udid)


def safari_setup():
    print("In Castle AM, tap the sunrise → Safari sites → Hacker News.")
    print("For a demo now, choose All day and tap Start focus or Save changes.")
    print("In iPhone Settings → Apps → Safari → Extensions, enable Castle AM and allow news.ycombinator.com.")
    print("Open https://news.ycombinator.com in Safari and tap Watch brief. Finishing unlocks today’s sites.")


def main(*, preview=False, focus=False):
    phone = iphone(focus=focus)
    udid = phone["udid"]
    if not preview:
        prepare_narration()
    app_id = install(phone, focus=focus, preview=preview)
    if preview:
        # Do not probe a local service, copy a token or undo an existing pairing.
        launch(udid, app_id)
        if focus:
            safari_setup()
        else:
            print("Castle AM is open. Choose Reels → Replays to watch the four included films.")
            print("For Safari switching, open Preview Focus.command with iOS 26.5 or later.")
        return
    print("Pairing the iPhone with this Mac…")
    with companion() as child:
        pair(udid, app_id)
        launch(udid, app_id)
        if focus:
            safari_setup()
        if child is None:
            print("Castle AM is open. The existing Mac companion is still running.")
            return
        print("Castle AM is open. Keep this window open for new films and morning delivery.")
        print("Press Control-C here to stop the Mac companion.")
        if child.wait():
            name = "Run Focus.command" if focus else "Run Castle.command"
            raise SystemExit(f"The Mac companion stopped. Open {name} to reconnect.")


def stop(*_):
    raise KeyboardInterrupt


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--preview", action="store_true", help="Use the included reels without Mac setup")
    parser.add_argument("--focus", action="store_true", help="Build Castle Focus for an iOS 26.5+ iPhone")
    args = parser.parse_args()
    signal.signal(signal.SIGHUP, stop)
    signal.signal(signal.SIGTERM, stop)
    try:
        main(preview=args.preview, focus=args.focus)
    except KeyboardInterrupt:
        print("\nCastle AM stopped.")
    except (OSError, subprocess.CalledProcessError, ValueError):
        raise SystemExit("Castle AM couldn’t finish setup. Check the message above and ios/RUN.md.") from None
