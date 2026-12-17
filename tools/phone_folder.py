"""Manage optional delivery of future personal Castle AM reels from this Mac."""

from __future__ import annotations

import argparse
import subprocess
from pathlib import Path

from server import bridge, phone_publication as sharing

GUIDE = """
For daily updates, open Run Castle.command and keep the Mac awake with the
companion running. Restart an older companion once to load this feature.
In the paired Simulator, choose Settings → Market data → Refresh prices & news,
select the Massive close, then Settings → Morning brief → Prepare on Mac.
Choose a time and Save schedule. Rendering starts ten minutes early.
For a redirect with no alert, leave Daily reminder off.
Making a personal reel manually also updates the folder.
On iPhone, choose the same private folder in Castle AM. Sync can take time.
An optional iPhone preset applies to scheduled personal reels only. Choose
the Mac settings again on your phone to reset it.
"""
NOTICE = """
Select a new, empty, unshared folder available in Files on your own iPhone.
Castle will restrict this folder to your Mac account. Each successful personal
render with a verified Massive close can replace Latest.castlebrief. This file
contains the film, cover, holdings, prices and cited headlines. It contains
no pairing key and has no file-level encryption. A sync provider such as
iCloud Drive can upload copies. Anyone with access to that folder could read
them. Check sharing permissions and the account on both devices first.

Saving a preset on iPhone puts MorningStyle.json in this folder. The Mac
uses its style, voice, music and length on the next scheduled personal reel
and later mornings. The preset contains no clips or URLs. Saving it starts
no renders and uses no credits. Scheduling and Astra direction stay under Mac control.
Turning this off stops future updates. Existing copies stay where they are.
"""


def schedule(support):
    try:
        raw = bridge._read_json(None, support / "settings.json", bridge.MAX_BODY)
        prefs = bridge._preferences(raw["settings"])
        if not prefs["enabled"]:
            return "Daily rendering is off."
        if prefs["edition"] != "personal":
            return "Scheduled for a historical replay. Replays are never shared."
        hour, minute = divmod(prefs["minute"], 60)
        return f"Personal reel scheduled for {hour:02d}:{minute:02d} Mac local time."
    except FileNotFoundError:
        return "No Mac schedule saved."
    except (bridge.Problem, ValueError, OSError, KeyError, TypeError, RecursionError):
        return "Couldn’t verify the schedule. Save it again in the paired Simulator."


def report(support):
    state = sharing.status(support)
    if state:
        print("iPhone sharing is on for", state["path"])
        if state["last"]:
            print("Last confirmed close", state["last"]["day"])
        print(sharing.RESULTS[state["result"]])
    else:
        print("iPhone sharing is off.")
    print(schedule(support))
    print(GUIDE)
    return state


def choose():
    result = subprocess.run(
        ["/usr/bin/osascript", "-e", 'POSIX path of (choose folder with prompt "Choose an empty private folder")'],
        capture_output=True, text=True, check=False,
    )
    return Path(result.stdout.removesuffix("\n")) if result.returncode == 0 else None


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, epilog=GUIDE)
    options = parser.add_mutually_exclusive_group()
    options.add_argument("--enable", type=Path, metavar="FOLDER", help="choose an empty folder and confirm sharing")
    options.add_argument("--disable", action="store_true", help="stop future publication and leave existing files")
    options.add_argument("--status", action="store_true", help="show local sharing and rendering status")
    args = parser.parse_args(argv)
    support = bridge.SUPPORT
    try:
        state = report(support)
        if args.status:
            return
        if not args.disable and args.enable is None:
            if state:
                args.disable = input("Type DISABLE to stop sharing, or press Return to leave it on. ").strip() == "DISABLE"
                if not args.disable:
                    return
            elif input("Type CHOOSE to select a folder, or press Return to leave sharing off. ").strip() != "CHOOSE":
                return
        if args.disable:
            sharing.disable(support)
            print("Sharing is off. Existing files and your Mac schedule are unchanged.")
            return
        if state:
            parser.exit(1, "Turn sharing off with --disable before choosing a new folder.\n")
        print(NOTICE)
        selected = args.enable or choose()
        if selected:
            folder = sharing.destination(selected)
            print("Selected folder", folder)
            if input("Type SHARE to allow future updates. Press Return to cancel. ").strip() == "SHARE":
                sharing.enable(support, folder)
                print("Sharing is on. The next verified personal reel will publish Latest.castlebrief.")
                return
        print("Sharing remains off.")
    except (EOFError, KeyboardInterrupt):
        print("\nCancelled. Run --status to check sharing.")
    except (OSError, ValueError, TypeError, RuntimeError, KeyError, ArithmeticError):
        parser.exit(1, "Couldn’t verify sharing. Use an empty folder you own outside this project. "
                    "Avoid aliases and shared or writable-by-others folders.\n")


if __name__ == "__main__":
    main()
