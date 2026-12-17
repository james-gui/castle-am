"""Offline storyboard → timed narration → deterministic 9:16 H.264/AAC movie."""

from __future__ import annotations

from base64 import b64decode, b64encode
from datetime import datetime, timezone
import json
import math
import os
from pathlib import Path
import re
import subprocess
from tempfile import TemporaryDirectory
import uuid

import imageio_ffmpeg
from playwright.sync_api import sync_playwright
from . import audio, brief, director, inspire, market

HERE = Path(__file__).resolve().parent
RENDER = HERE / "render"
CHROME = Path("/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
DEFAULT_ROOT = Path.home() / "Library/Caches/CastleAM/films"


def bundle(treatment):
    if treatment not in brief.TITLES:
        raise ValueError("Unknown animation style.")
    command = [str(RENDER / "node_modules/.bin/esbuild"), "--bundle", "--format=iife", "--log-level=error"]
    entry = f"""import * as layer from './{treatment}.js';
    import {{ start }} from './compositor.js';
    window.startCastle=(w,h,story)=>start(layer,w,h,story);"""
    return subprocess.run(
        command, cwd=RENDER, input=entry, capture_output=True, check=True, text=True, timeout=20
    ).stdout


def sheet():
    styles = ""
    for name, filename in (
        ("DM", "dm-sans"),
        ("Black", "archivo-black"),
        ("Mono", "ibm-plex-mono"),
        ("Bric", "bricolage-grotesque"),
    ):
        data = b64encode((HERE.parent / "assets/fonts" / (filename + ".woff2")).read_bytes()).decode()
        weight = "100 900" if name in ("DM", "Bric") else "400"
        styles += (
            f"@font-face{{font-family:{name};font-weight:{weight};src:url(data:font/woff2;base64,{data})}}"
        )
    return f"<html><meta charset='utf-8'><style>{styles}</style></html>"


def build_story(snap, prefs, output, plan):
    title, scenes = brief.script(snap, prefs, plan)
    timings = audio.build_narration(
        [s["text"] for s in scenes],
        output,
        voice=prefs["voice"],
        pace=prefs["style"]["pace"],
        music=prefs["music"],
        treatment=prefs["style"]["treatment"],
    )
    for i, (scene, cue) in enumerate(zip(scenes, timings, strict=True)):
        scene.update(cue, index=i, stockCount=len(snap["holdings"]))
        stamp = scene.get("source", {}).get("publishedAt", "")
        if stamp and "T" in stamp:
            published = datetime.fromisoformat(stamp)
            if published.tzinfo is not None:
                scene["marketDate"] = published.astimezone(market.EASTERN).date().isoformat()
    day = datetime.fromisoformat(snap["asOf"])
    return dict(
        title=title,
        date=day.strftime("%b %-d, %Y"),
        scenes=scenes,
        duration=scenes[-1]["end"],
        style=prefs["style"],
        disclosure=("MARKET REPLAY" if snap["provider"] != "Massive" else "CLOSING PRICES")
        + "   /   SIMULATED PORTFOLIO",
    )


def encoder(folder, w, h, fps):
    return [
        imageio_ffmpeg.get_ffmpeg_exe(),
        "-nostdin",
        "-y",
        "-loglevel",
        "error",
        "-f",
        "image2pipe",
        "-framerate",
        str(fps),
        "-vcodec",
        "mjpeg",
        "-i",
        "-",
        "-i",
        str(folder / "voice.wav"),
        "-map",
        "0:v",
        "-map",
        "1:a",
        "-c:v",
        "libx264",
        "-threads",
        "5",
        "-preset",
        "fast",
        "-crf",
        "18",
        "-vf",
        "scale=in_range=full:out_range=tv:out_color_matrix=bt709,format=yuv420p",
        "-colorspace",
        "bt709",
        "-color_primaries",
        "bt709",
        "-color_trc",
        "bt709",
        "-c:a",
        "aac",
        "-b:a",
        "144k",
        "-ar",
        "48000",
        "-movflags",
        "+faststart",
        str(folder / "film.mp4"),
    ]


def render(story, folder, progress, width=720, fps=30):
    height = width * 16 // 9
    engine = bundle(story["style"]["treatment"])
    count = math.ceil(fps * story["duration"])
    with sync_playwright() as pw:
        path = os.getenv("CHROMIUM", str(CHROME) if CHROME.is_file() else None)
        browser = pw.chromium.launch(headless=True, executable_path=path)
        try:
            page = browser.new_page(viewport={"width": width, "height": height})
            page.context.set_offline(True)
            page.set_content(sheet())
            page.add_script_tag(content=engine)
            page.evaluate(
                """async ([w,h,story])=>{
                await Promise.all([...document.fonts].map(f=>f.load()));
                await document.fonts.ready;window.startCastle(w,h,story)
            }""",
                [width, height, story],
            )
            # Clean frame for the card, sourced from this film, not a generic stock thumbnail.
            poster = page.evaluate(
                "t=>window.renderFrame(t,true)", min(1.55, story["scenes"][0]["duration"] * 0.65)
            )
            (folder / "cover.jpg").write_bytes(b64decode(poster))
            with subprocess.Popen(encoder(folder, width, height, fps), stdin=subprocess.PIPE) as proc:
                try:
                    for idx in range(0, count, 5):
                        frames = page.evaluate(
                            "a=>window.renderBatch(a)", [j / fps for j in range(idx, min(idx + 5, count))]
                        )
                        for jpeg in frames:
                            proc.stdin.write(b64decode(jpeg))
                        progress("Animating", 0.23 + 0.74 * min(1, (idx + 5) / count))
                    proc.stdin.close()
                    if proc.wait(timeout=45):
                        raise RuntimeError("Movie encoding failed")
                finally:
                    if proc.poll() is None:
                        proc.terminate()
        finally:
            browser.close()


def stamp():
    return datetime.now(timezone.utc).isoformat(timespec="seconds").replace("+00:00", "Z")


def generate(
    snap, raw, root=DEFAULT_ROOT, progress=lambda *_: None, *, width=720, fps=30, identifier=None, plan=None
):
    prefs = brief.preferences(raw)
    ident = identifier or uuid.uuid4().hex
    if not re.fullmatch(r"[a-zA-Z0-9_-]{1,64}", ident):
        raise ValueError("Invalid episode id")
    if width not in (360, 540, 720, 1080) or fps not in (12, 24, 30):
        raise ValueError("Unsupported format")
    treatment = prefs["style"]["treatment"]
    selected = "Studio"
    if plan is not None:
        director.validate(plan)
        selected = "Astra"
    elif prefs["direct"]:
        progress("Directing shots", 0.07)
        try:
            plan = director.direct(treatment)
            selected = "Astra"
        except director.DirectionError:
            selected = "Studio fallback"
    root = Path(root)
    root.mkdir(mode=0o700, parents=True, exist_ok=True)
    with TemporaryDirectory(prefix=".render-", dir=root) as temp:
        folder = Path(temp)
        progress("Recording voice", 0.14)
        story = build_story(snap, prefs, folder / "voice.wav", plan)
        progress("Building scenes", 0.22)
        render(story, folder, progress, width=width, fps=fps)
        progress("Finishing", 0.98)
        chapters = [
            {k: q[k] for k in ("id", "symbol", "at", "duration", "text", "title", "stat", "source") if k in q}
            for q in story["scenes"]
        ]
        result = dict(
            id=ident,
            createdAt=stamp(),
            asOf=snap["asOf"],
            provider=snap["provider"],
            lead=snap["lead"],
            change=snap["change"],
            total=snap["total"],
            voice=prefs["voice"],
            music=prefs["music"],
            length=prefs["length"],
            style=prefs["style"],
            director=selected,
            title=story["title"],
            duration=story["duration"],
            chapters=chapters,
        )
        (folder / "voice.wav").unlink()
        (folder / "episode.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
        os.rename(folder, root / ident)
    return result


if __name__ == "__main__":
    import argparse

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("look", choices=brief.TITLES)
    parser.add_argument(
        "--live", action="store_true", help="Use the personal cache only, never publish its contents"
    )
    parser.add_argument("--output", type=Path, default=DEFAULT_ROOT)
    parser.add_argument("--id")
    parser.add_argument("--width", type=int, default=720)
    parser.add_argument("--fps", type=int, default=30)
    parser.add_argument("--quick", action="store_true")
    parser.add_argument("--astra", action="store_true")
    parser.add_argument("--plan", type=Path)
    parser.add_argument("--voice", choices=["heart", "michael"], default="heart")
    config = parser.parse_args()
    snapshot = market.cached() if config.live else market.historical()
    if not snapshot:
        parser.error("No local market cache.")
    if config.live and Path.cwd().resolve() in config.output.resolve().parents:
        parser.error("Keep market data out of the project checkout.")
    style = inspire.style_preset(config.look)
    marks = set()

    def update(label, percent):
        key = int(percent * 10)
        if key not in marks:
            print(label, round(percent * 100), flush=True)
            marks.add(key)

    result = generate(
        snapshot,
        {
            "style": style,
            "voice": config.voice,
            "direct": config.astra,
            "length": "quick" if config.quick else "full",
        },
        config.output,
        update,
        width=config.width,
        fps=config.fps,
        identifier=config.id,
        plan=json.loads(config.plan.read_text()) if config.plan else None,
    )
    print(result["id"], result["duration"])
