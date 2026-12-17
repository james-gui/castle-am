"""Check the iPhone data contracts and bundled media offline from a Mac."""

import argparse
import filecmp
import json
import os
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
    parser.add_argument("--bundle", type=Path, help="also compare the built CastleAM.app with the sources")
    args = parser.parse_args()
    if not __debug__:
        parser.error("Run without Python optimizations so all assertions execute.")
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
