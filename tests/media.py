"""Decode the four included files and check video, audio, timing and signal."""

import subprocess, re
from pathlib import Path

import imageio_ffmpeg as ff

root = Path(__file__).resolve().parents[1]
for stem, expected in [("amazon", 29.56), ("broad", 39.16), ("quick", 18.27), ("tuesday", 28.99)]:
    path = root / "media" / (stem + ".mp4")
    p = subprocess.run(
        [
            ff.get_ffmpeg_exe(),
            "-hide_banner",
            "-xerror",
            "-nostats",
            "-i",
            str(path),
            "-map",
            "0:v:0",
            "-map",
            "0:a:0",
            "-vf",
            "blackdetect=d=0.25:pix_th=0.05",
            "-af",
            "volumedetect",
            "-f",
            "null",
            "-",
        ],
        capture_output=True,
        text=True,
        check=True,
    )
    info = p.stderr
    assert "1080x1920" in info and "Video: h264" in info and "30 fps" in info
    assert "Audio: aac" in info and "48000 Hz" in info
    assert "black_start:" not in info
    duration = float(re.search(r"Duration: 00:00:(\d+\.\d+)", info)[1])
    mean = float(re.search(r"mean_volume: (-?[\d.]+)", info)[1])
    assert abs(duration - expected) < 0.12
    assert -24 < mean < -9
    print(path.name, duration, "seconds,", mean, "dB mean, portrait H.264 and AAC OK")
