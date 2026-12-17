"""Build and pair the native iPhone Simulator app from Run Castle.command."""

import json
import os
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

APP = "com.jamesgui.castleam"
DERIVED = Path.home() / "Library/Caches/CastleAM/DerivedData"
PAIRING_ERROR = "Couldn’t verify the Mac pairing file. See ios/RUN.md."
PORT_ERROR = f"Couldn’t verify Castle AM at 127.0.0.1:{bridge.PORT}. Check the local port and try again."


def output(*args):
    return subprocess.check_output(args, text=True).strip()


def run(*args):
    subprocess.run(args, check=True, stdout=subprocess.DEVNULL)


def iphone():
    devices = json.loads(output("xcrun", "simctl", "list", "devices", "available", "-j"))["devices"]
    requested = os.getenv("CASTLE_DEVICE_ID", "").strip().upper()
    choices = []
    for runtime, group in devices.items():
        if ".iOS-" not in runtime:
            continue
        version = tuple(map(int, re.findall(r"\d+", runtime.split(".iOS-")[-1])))
        if version < (17,):
            continue
        for device in group:
            model = device.get("deviceTypeIdentifier") or device["name"]
            if "iPhone" not in model or not device.get("isAvailable", True):
                continue
            if requested and requested != device["udid"].upper():
                continue
            rank = (device["state"] == "Booted", model.endswith("17e"), version)
            choices.append((rank, device))
    if not choices:
        if requested:
            raise SystemExit("CASTLE_DEVICE_ID must identify an available iPhone running iOS 17 or later.")
        raise SystemExit("Add an iPhone simulator with iOS 17 or later in Xcode and try again.")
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


def pair(udid):
    token = pairing_token()
    data = Path(output("xcrun", "simctl", "get_app_container", udid, APP, "data"))
    relative = Path("Library/Application Support/Castle")
    target = data / relative
    if not data.is_absolute() or not data.is_dir() or target.resolve() != data.resolve() / relative:
        raise SystemExit("Couldn’t find a safe Castle AM data container on this simulator.")
    bridge._private(target)
    bridge._save(target / "token", token)  # Atomic replacement with mode 0600.


def main():
    phone = iphone()
    udid = phone["udid"]
    print("Preparing local narration (354 MB on the first run).")
    # Release the audio libraries before the launcher settles in for a long session.
    try:
        subprocess.run(
            [sys.executable, "-m", "server.audio", "--install-models"], check=True, capture_output=True
        )
    except subprocess.CalledProcessError:
        raise SystemExit("Couldn’t download or verify the voice files. See server/AUDIO.md.") from None

    print(f"Building Castle AM for {phone['name']}…")
    subprocess.run(
        [
            "xcodebuild",
            "-quiet",
            "-project",
            "ios/CastleAM.xcodeproj",
            "-scheme",
            "CastleAM",
            "-configuration",
            "Debug",
            "-destination",
            f"platform=iOS Simulator,id={udid}",
            "-derivedDataPath",
            DERIVED,
            "build",
        ],
        check=True,
    )

    print("Opening the iPhone and pairing it with this Mac…")
    run("xcrun", "simctl", "bootstatus", udid, "-b")
    run("xcrun", "simctl", "install", udid, DERIVED / "Build/Products/Debug-iphonesimulator/CastleAM.app")
    with companion() as child:
        pair(udid)
        run("xcrun", "simctl", "launch", udid, APP)
        show_phone(udid)
        if child is None:
            print("Castle AM is open. The existing Mac companion is still running.")
            return
        print("Castle AM is open. Keep this window open for new films and morning delivery.")
        print("Press Control-C here to stop the Mac companion.")
        if child.wait():
            raise SystemExit("The Mac companion stopped. Run Castle.command to reconnect.")


def stop(*_):
    raise KeyboardInterrupt


if __name__ == "__main__":
    signal.signal(signal.SIGHUP, stop)
    signal.signal(signal.SIGTERM, stop)
    try:
        main()
    except KeyboardInterrupt:
        print("\nCastle AM stopped.")
    except (OSError, subprocess.CalledProcessError, ValueError):
        raise SystemExit("Castle AM couldn’t finish setup. Check the message above and ios/RUN.md.") from None
