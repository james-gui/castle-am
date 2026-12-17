"""Export a private portfolio reel on a fixed 30 fps clock with H.264 video and AAC audio."""

import argparse
import base64
import json
import math
import os
import subprocess
import tempfile
from pathlib import Path

import imageio_ffmpeg as ff
from playwright.sync_api import sync_playwright

root = Path(__file__).resolve().parents[1]


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("destination")
    cli.add_argument("--html", default=str(root / "index.html"))
    cli.add_argument(
        "--portfolio",
        type=json.loads,
        help='JSON ticker to market value object, e.g. \'{"MSFT":600,"AMZN":200}\'',
    )
    cli.add_argument("--preset", type=int, default=0, choices=range(6))
    cli.add_argument(
        "--period", choices=["tue", "wed", "thu", "fri", "week"], help="Override the preset dates"
    )
    cli.add_argument("--quick", action="store_true", help="Run just the lead story")
    cli.add_argument("--voice-only", action="store_true", help="Omit the music bed and sound effects")
    cli.add_argument("--audio", action="store_true", help="Export only the soundtrack")
    cli.add_argument("--hd", action="store_true", help="1080 by 1920 instead of 720 by 1280")
    a = cli.parse_args()
    with sync_playwright() as p:
        b = p.chromium.launch(executable_path=os.getenv("CHROMIUM") or None, args=["--disable-gpu"])
        page = b.new_page()
        page.goto(Path(a.html).resolve().as_uri() + "#render")
        info = page.evaluate(
            """async a=>{
          await Promise.all([...document.fonts].map(f=>f.load()));
          const preset=BASKETS[a.preset];
          const film=makeFilm(a.portfolio||preset.holdings,a.period||preset.date,a.quick?'quick':'auto');
          const wav=Mix.wav(await Mix.buffer(film,!a.voice_only));
          const audio=await new Promise((resolve,reject)=>{
            const fr=new FileReader();fr.onerror=reject;
            fr.onload=()=>resolve(fr.result.split(',')[1]);fr.readAsDataURL(wav);
          });
          let ctx=document.createElement("canvas").getContext("2d",{alpha:false});
          ctx.canvas.width=a.hd?1080:720;ctx.canvas.height=a.hd?1920:1280;
          window.renderBatch=(f)=>f.map(i=>{
            Film.paint(ctx,film,i/30,true);
            return ctx.canvas.toDataURL('image/jpeg',.975).split(',')[1]
          });
          return {length:film.seconds,title:a.portfolio?"Custom portfolio":preset.name,date:film.a.span.date,
                  chapters:film.chapters.map(c=>c.id),audio}
        }""",
            vars(a),
        )
        with tempfile.TemporaryDirectory() as temp:
            wav = Path(temp) / "sound.wav"
            wav.write_bytes(base64.b64decode(info.pop("audio")))
            if a.audio:
                subprocess.run(
                    [
                        ff.get_ffmpeg_exe(),
                        "-loglevel",
                        "error",
                        "-y",
                        "-i",
                        str(wav),
                        "-b:a",
                        "96k",
                        a.destination,
                    ],
                    check=True,
                )
                return
            export(a, info, page, b, wav)


def export(a, info, page, b, audio):
    n = math.ceil(info["length"] * 30)
    cmd = [
        ff.get_ffmpeg_exe(),
        "-hide_banner",
        "-loglevel",
        "error",
        "-y",
        "-f",
        "image2pipe",
        "-vcodec",
        "mjpeg",
        "-framerate",
        "30",
        "-i",
        "-",
        "-i",
        str(audio),
        "-c:v",
        "libx264",
        "-threads",
        "4",
        "-preset",
        "fast",
        "-pix_fmt",
        "yuv420p",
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
        "-movflags",
        "+faststart",
        "-c:a",
        "aac",
        "-ar",
        "48000",
        "-b:a",
        "128k",
        "-ac",
        "2",
        "-metadata",
        "title=Castle AM | " + info["title"] + " | " + info["date"] + ", 2025",
        a.destination,
    ]
    print(info, n, "frames", flush=True)
    proc = subprocess.Popen(cmd, stdin=subprocess.PIPE)
    try:
        for j in range(0, n, 5):
            frames = page.evaluate("(f)=>renderBatch(f)", list(range(j, min(n, j + 5))))
            for encoded in frames:
                proc.stdin.write(base64.b64decode(encoded))
            if j % 150 == 0:
                print(j, flush=True)
    finally:
        proc.stdin.close()
        b.close()
    if proc.wait():
        raise RuntimeError("Encoding failed")
    print("Saved", a.destination)


if __name__ == "__main__":
    main()
