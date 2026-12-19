"""Check the iPhone data contracts and bundled media offline from a Mac."""

import argparse
import filecmp
import json
import os
import plistlib
import shutil
import subprocess
import sys
from datetime import date, datetime
from decimal import Decimal, ROUND_HALF_UP
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch
from urllib.parse import urlsplit

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT))
from server import bridge, brief, inspire, market, replay  # noqa: E402

REELS = {"morning": "dimensional", "arcade": "pixel", "noir": "ink", "tape": "editorial"}
FOCUS_EXTENSIONS = {
    "CastleFocusShare": ("share", "com.apple.share-services", "ShareViewController"),
    "CastleMonitor": ("monitor", "com.apple.deviceactivity.monitor-extension", "CastleMonitor"),
    "CastleShield": ("shield", "com.apple.ManagedSettingsUI.shield-configuration-service", "CastleShield"),
    "CastleShieldAction": ("action", "com.apple.ManagedSettings.shield-action-service", "CastleShieldAction"),
    "CastleSafari": ("safari", "com.apple.Safari.web-extension", "SafariHandler"),
}


def simulator_entitlements(binary):
    # Simulator reads these from the Mach-O section, not the ad-hoc signing blob.
    dump = subprocess.check_output([
        "xcrun", "dyld_info", "-arch", os.uname().machine, "-section", "__TEXT", "__entitlements", binary,
    ], text=True)
    rows = [line.partition(":")[2] for line in dump.splitlines() if line.startswith("0x")]
    assert rows, f"Missing Simulator entitlements in {binary.name}"
    return plistlib.loads(bytes.fromhex(" ".join(rows)))


def check_focus(bundle):
    app = plistlib.loads((bundle / "Info.plist").read_bytes())
    identifier = app["CFBundleIdentifier"]
    group = "group." + identifier
    assert identifier.endswith(".focus") and app["CFBundleExecutable"] == "CastleFocus"
    assert any("castlefocus" in item["CFBundleURLSchemes"] for item in app["CFBundleURLTypes"])
    plugins = {path.stem: path for path in (bundle / "PlugIns").glob("*.appex")}
    assert plugins.keys() == FOCUS_EXTENSIONS.keys(), f"Unexpected Focus extensions: {sorted(plugins)}"
    simulator = "iPhoneSimulator" in app["CFBundleSupportedPlatforms"]
    if simulator:
        subprocess.run(["codesign", "--verify", "--deep", "--strict", bundle], check=True)
    for name, path in {"CastleFocus": bundle, **plugins}.items():
        info = plistlib.loads((path / "Info.plist").read_bytes())
        binary = path / name
        assert info["CFBundleExecutable"] == name and binary.is_file() and os.access(binary, os.X_OK), name
        assert info["InboxGroup"] == group, f"{name} has a different App Group in Info.plist"
        assert info["CFBundleSupportedPlatforms"] == app["CFBundleSupportedPlatforms"], name
        if name in plugins:
            suffix, point, principal = FOCUS_EXTENSIONS[name]
            assert info["CFBundleIdentifier"] == f"{identifier}.{suffix}", name
            extension = info["NSExtension"]
            assert extension["NSExtensionPointIdentifier"] == point, name
            assert extension["NSExtensionPrincipalClass"] == f"{name}.{principal}", name
        if simulator:
            permissions = simulator_entitlements(binary)
            assert permissions.get("com.apple.security.application-groups") == [group], f"{name} App Group entitlement"
            needs_controls = name not in ("CastleFocusShare", "CastleSafari")
            assert permissions.get("com.apple.developer.family-controls", False) is needs_controls, (
                f"{name} Family Controls entitlement"
            )
    for filename in ("manifest.json", "background.js", "gate.js"):
        source = ROOT / "ios/Focus/Safari" / filename
        assert filecmp.cmp(source, plugins["CastleSafari"] / filename, shallow=False), filename
    print("Verified the Focus URL scheme, App Group, five embedded extensions and Safari scripts.", flush=True)


def stage_files(stage, bundle):
    # Only copy the licensed fixtures. Never enumerate an installed app's storage.
    files = [Path("replay.json"), Path("replay.LICENSE"), Path("exchange-closures.json")]
    files += [Path("VoiceSamples", f"{voice}.m4a") for voice in ("heart", "michael")]
    files += [Path("Reels", name, f) for name in REELS for f in ("episode.json", "film.mp4", "cover.jpg")]
    for relative in files:
        source = ROOT / ("server" if len(relative.parts) == 1 else "ios") / relative
        packaged = bundle / relative if bundle else source
        if not packaged.is_file() or not filecmp.cmp(source, packaged, shallow=False):
            raise ValueError(f"Missing or stale bundle resource: {relative}")
        (stage / relative).parent.mkdir(exist_ok=True, parents=True)
        shutil.copyfile(packaged, stage / relative)


def ledger(doc):
    quotes = json.loads((ROOT / "assets/quotes.json").read_text())
    days = [date.fromisoformat(day) for day in doc["dates"]]
    assert days == sorted(set(days)) and doc["dates"][-2:] == [doc["previousDate"], doc["asOf"]]
    assert doc["priceSource"] == quotes["url"] and doc["provider"] == "Historical replay"
    assert len(doc["holdings"]) == len(market.SHARES) == 8
    assert {row["symbol"] for row in doc["holdings"]} == set(market.SHARES)
    totals = [Decimal(0)] * len(days)
    for row in doc["holdings"]:
        symbol = row["symbol"]
        assert (row["name"], row["shares"]) == market.SHARES[symbol], symbol
        assert row["history"][-len(quotes["dates"]):] == quotes["prices"][symbol][1:], symbol
        assert row["history"][-2:] == [row["previousPrice"], row["price"]], symbol
        values = [(Decimal(str(px)) * row["shares"]).quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)
                  for px in row["history"]]
        totals = [a + b for a, b in zip(totals, values, strict=True)]
        assert row["value"] == float(values[-1]) and row["change"] == float(values[-1] - values[-2]), symbol
        assert abs(row["weight"] - 100 * row["value"] / doc["total"]) < 1e-6, symbol
        assert abs(row["changePct"] - 100 * (row["price"] / row["previousPrice"] - 1)) < 1e-6, symbol
    assert list(map(float, totals)) == doc["history"]
    assert doc["history"][-2:] == [doc["previousTotal"], doc["total"]]
    assert doc["change"] == float(totals[-1] - totals[-2])
    assert abs(doc["changePct"] - 100 * doc["change"] / doc["previousTotal"]) < 1e-6
    assert sorted(doc["news"], key=lambda a: a["id"]) == sorted(replay.story_list(), key=lambda a: a["id"])
    for item in doc["news"]:
        assert datetime.fromisoformat(item["publishedAt"]).date() <= days[-1], item["id"]
        for key in ("url", "timestampSource"):
            url = urlsplit(item[key])
            assert url.scheme == "https" and url.hostname and not url.username, item["id"]
    print(f"Verified eight holdings across {len(days)} closes and {len(doc['news'])} disclosures.", flush=True)


def manifests(episodes, doc):
    assert {film["id"]: film["style"]["treatment"] for film in episodes} == REELS
    assert {film["voice"] for film in episodes} == {"heart", "michael"}
    assert {film["length"] for film in episodes} == {"quick", "full"}
    for film in episodes:
        name = film["id"]
        assert all(film[k] == doc[k] for k in ("asOf", "provider", "lead", "total", "change")), name
        prefs = brief.preferences(film)
        title, scenes = brief.script(doc, prefs)
        assert title == film["title"], name
        for index, (actual, scene) in enumerate(zip(film["chapters"], scenes, strict=True)):
            # A story can use consecutive news beats with one source. Preserve both.
            for key in ("id", "title", "stat", "symbol", "text", "source"):
                assert actual.get(key) == scene.get(key), (name, index, key)


def fixtures(stage):
    # Only the public replay supplies prices. The bridge never starts a listener.
    def render(snapshot, prefs, folder, progress):
        assert snapshot["provider"] == "Historical replay"
        return {"id": "morning"}

    with (patch.object(bridge, "_token", return_value=""),
          patch.object(market, "cached", return_value=None),
          patch.object(market, "snapshot", side_effect=AssertionError("No live data in native tests"))):
        app = bridge.Bridge(stage / "support", stage / "cache", render=render)
        empty = app.state()
        app.films = stage / "Reels"
        app.personal = market.historical()
        ledger(app.personal)
        prefs = {"edition": "replay", "enabled": True, "minute": 1439}
        reply = app.post("/settings", prefs)
        running = app.post("/generate", prefs)
        app.worker.join(timeout=5)
        ready = app.state()
        assert ready["job"]["status"] == "ready"
        manifests(ready["episodes"], app.personal)
        try:
            app.post("/settings", {"voice": "invalid"})
        except bridge.Problem as error:
            failure = error.body
        else:
            raise AssertionError("Companion accepted an unknown voice")
    stats = [
        dict(change=0.03, warm=55, cool=10, chroma=32, dominant="#171A23"),
        dict(change=0.078125, warm=55, cool=10, chroma=32, dominant="#02188E"),
        dict(change=0.15, warm=15, cool=42, chroma=90, dominant="#360c0b"),
        dict(change=0.50, warm=5, cool=45, chroma=90, edges=0.4, dominant="#ffbb44"),
        dict(change=0, warm=10, cool=20, chroma=3, still=True, dominant="#000000"),
    ]
    return dict(empty=empty, ready=ready, running=running, status={"job": ready["job"]},
                failure=failure, reply=reply, presets={k: inspire.style_preset(k) for k in brief.TITLES},
                samples=[{"stats": s, "style": inspire.style_from_features(s)} for s in stats])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bundle", type=Path, help="also compare a built Castle app with the sources")
    args = parser.parse_args()
    if not __debug__:
        parser.error("Run without Python optimizations so all assertions execute.")
    if args.bundle and args.bundle.name == "CastleFocus.app":
        check_focus(args.bundle)
    with TemporaryDirectory(prefix="castle-native-") as scratch:
        stage = Path(scratch)
        stage_files(stage, args.bundle)
        (stage / "contracts.json").write_bytes(bridge._encode(fixtures(stage)))
        sources = ["ios/Shared/Inbox.swift", "ios/App/Models.swift", "ios/App/Companion.swift",
                   "tests/native/Media.swift", "tests/native/main.swift"]
        exe = stage / "native"
        target = f"{os.uname().machine}-apple-macosx14.0"
        subprocess.run(["xcrun", "swiftc", "-target", target, *sources, "-o", exe], cwd=ROOT, check=True)
        subprocess.run([exe], cwd=stage, env={"HOME": scratch, "TMPDIR": scratch}, check=True, timeout=120)
        requests = json.loads((stage / "requests.json").read_text())
        for settings in requests:
            assert bridge._preferences(settings) == settings, "Swift options changed in transit"
            palette = settings["style"]["palette"]
            assert inspire._readable(palette) == palette, "Unreadable Swift accent or foreground"
        print(f"Companion accepted all {len(requests)} Swift settings combinations unchanged.")


if __name__ == "__main__":
    main()
