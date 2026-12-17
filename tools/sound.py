"""Synthesize local voice takes, FX, a backing track and a duration map.
Run from project root. Keep model weights and temporary takes outside of the build.
"""

import base64
import hashlib
import json
import math
import os
import re
import subprocess
import sys
from pathlib import Path

import lameenc
import numpy as np
import onnxruntime as ort
from kokoro_onnx import Kokoro
from scipy import signal

MODEL = Path(os.getenv("KOKORO_DIR", "../sound"))
CACHE = MODEL / "takes"
CACHE.mkdir(exist_ok=True)
SR = 24000
config = ort.SessionOptions()
config.intra_op_num_threads = 4
ort.disable_telemetry_events()
model = Kokoro.from_session(
    ort.InferenceSession(
        str(MODEL / "kokoro-v1.0.onnx"), sess_options=config, providers=["CPUExecutionProvider"]
    ),
    str(MODEL / "voices-v1.0.bin"),
)


def secs(t):
    return round(t * SR)


def timeline(t):
    return np.arange(secs(t)) / SR


def level(x):
    return np.sqrt(np.mean(np.square(x)))


def voice(text, speaker, speed):
    p = CACHE / (hashlib.sha1(f"{speaker}/{speed}/{text}".encode()).hexdigest() + ".npy")
    if not p.exists():
        y, _ = model.create(
            text,
            speaker,
            speed,
            lang="en-gb" if speaker[0] == "b" else "en-us",
            sentence_pause=0.115,
            clause_pause=0.06,
        )
        np.save(p, y)
    y = np.load(p)
    voice = np.where(np.abs(y) > 0.007)[0]
    y = y[max(0, voice[0] - secs(0.048)) : voice[-1] + secs(0.07)].astype(float)
    y = signal.sosfilt(signal.butter(2, 72, btype="highpass", fs=SR, output="sos"), y)
    y = np.tanh(y / max(0.045, level(y)) * 0.28)
    y[:200] *= np.linspace(0, 1, 200)
    y[-450:] *= np.linspace(1, 0, 450)
    return y / level(y) * 0.178


def add(y, t, x, v=1):
    a = secs(t)
    if a < 0:
        x = x[-a:]
        a = 0
    n = min(len(x), len(y) - a)
    if n > 0:
        y[a : a + n] += v * x[:n]


def noise(t):
    return rng.standard_normal(len(t))


def osc(f):
    return np.sin(2 * np.pi * np.cumsum(f) / SR)


def ring(hz, dur=0.4, decay=8, brite=0.18, fm=0):
    t = timeline(dur)
    p = t * hz * 2 * np.pi
    y = (
        np.sin(p + fm * np.sin(2 * p) * np.exp(-11 * t))
        + brite * np.sin(2 * p)
        + brite * 0.31 * np.sin(3 * p)
    )
    return y * np.exp(-decay * t) * np.minimum(t * 280, 1) * np.minimum((dur - t) * 36, 1)


def chord(root):
    return 440 * 2 ** ((root - 69) / 12.0)


def english(n):
    if n < 20:
        return [
            "zero",
            "one",
            "two",
            "three",
            "four",
            "five",
            "six",
            "seven",
            "eight",
            "nine",
            "ten",
            "eleven",
            "twelve",
            "thirteen",
            "fourteen",
            "fifteen",
            "sixteen",
            "seventeen",
            "eighteen",
            "nineteen",
        ][n]
    if n < 100:
        return [
            "zero",
            "ten",
            "twenty",
            "thirty",
            "forty",
            "fifty",
            "sixty",
            "seventy",
            "eighty",
            "ninety",
        ][n // 10] + (" " + english(n % 10) if n % 10 else "")
    for divisor, label in [
        (1000000000, "billion"),
        (1000000, "million"),
        (1000, "thousand"),
        (100, "hundred"),
    ]:
        if n >= divisor:
            left = n % divisor
            return english(n // divisor) + " " + label + (" " + english(left) if left else "")


def pronounce(s):
    def words(m):
        amount = m.group(2).replace(",", "").split(".")
        n = int(amount[0])
        word = english(n) + (
            " point " + " ".join(english(int(k)) for k in amount[1]) if len(amount) > 1 else ""
        )
        if m.group(1):
            word += (" billion" if m.group(3) else "") + (
                " dollar" if n == 1 and not m.group(3) else " dollars"
            )
        if m.group(4):
            word += " percent"
        return word

    s = (
        s.replace("’", "'")
        .replace("U.S.,", "U S,")
        .replace("Azure", "Azhure")
        .replace("OpenAI", "Open A I")
        .replace(" AI ", " A I ")
        .replace("Nvidia", "Envidia")
    )
    s = s.replace("alone add $479?", "alone add four hundred and seventy nine?")
    return re.sub(r"(\$?)(\d+(?:,\d{3})*(?:\.\d+)?)( billion)?(%)?", words, s)


def pack(y, bit=80):
    enc = lameenc.Encoder()
    enc.set_bit_rate(bit)
    enc.set_in_sample_rate(SR)
    enc.set_channels(1)
    enc.set_quality(2)
    pcm = (np.clip(y, -0.996, 0.996) * 32767).astype("<i2").tobytes()
    return {
        "length": round(len(y) / SR, 6),
        "offset": 1104 / SR,
        "data": base64.b64encode(enc.encode(pcm) + enc.flush()).decode(),
    }


rng = np.random.default_rng(381)


def bed():
    # A quiet lo-fi backing with four recurring voicings. No vocal samples.
    y = np.zeros(secs(45))
    beat = 60 / 98
    t = timeline(0.32)
    thump = osc(49 + 89 * np.exp(-33 * t)) * np.exp(-11 * t)
    t = timeline(0.2)
    brush = signal.sosfilt(
        signal.butter(1, [680, 6500], btype="bandpass", fs=SR, output="sos"), noise(t)
    ) * np.exp(-24 * t)
    t = timeline(0.098)
    hat = np.diff(noise(t), prepend=0) * np.exp(-60 * t)
    for i in range(math.ceil(45 / beat)):
        pos = i * beat
        root, colors = [
            (40, [0, 3, 7, 10, 14]),
            (38, [0, 4, 7, 11, 14]),
            (36, [0, 4, 7, 11, 14]),
            (35, [0, 5, 7, 10, 14]),
        ][(i // 4) % 4]
        if i % 4 in [0, 2]:
            add(y, pos, thump, 0.118)
            add(y, pos, ring(chord(root), 0.75, 4, 0.21), 0.116)
        else:
            add(y, pos, brush, 0.054)
        add(y, pos + 0.52 * beat, hat, 0.023)
        if i % 4 in [0, 3]:
            for j, degree in enumerate(colors):
                add(
                    y,
                    pos + 0.02 * j + (0.52 * beat if i % 4 == 3 else 0),
                    ring(chord(root + 12 + degree), 1.6, 3.3, 0.16, 0.28),
                    0.025,
                )
        if i % 8 in (0, 3, 5, 6):
            add(
                y,
                pos + beat * 0.05,
                ring(chord([76, 0, 0, 78, 0, 76, 73, 0][i % 8]), 0.58, 6, 0.22, 0.48),
                0.017,
            )
    return y / level(y) * 0.0132


def sounds():
    data = {"~bed": pack(bed(), 80)}
    for k, notes in {
        "tap": [67],
        "lift": [60, 67, 76],
        "stamp": [52, 64],
        "tick": [81],
        "finish": [64, 71, 74, 79],
    }.items():
        y = np.zeros(secs(1.2))
        for i, n in enumerate(notes):
            add(y, i * 0.085, ring(chord(n), 0.6, 6.5, 0.19, 0.58), 0.043)
        t = timeline(0.16)
        add(y, 0, osc(218 * np.exp(-18 * t) + 90) * np.exp(-23 * t), 0.072)
        data["~" + k] = pack(y)
    return data


def main():
    lines = json.loads(subprocess.check_output(["node", "tools/lines.js", *sys.argv[1:]]))
    bank = {}
    for i, line in enumerate(lines):
        spoken = pronounce(line)
        take = voice(spoken, "af_heart", 1.03)
        bank[line] = pack(take)
        if i % 10 == 0:
            print(i, "/", len(lines), spoken, flush=True)
    amounts = {f"@{n}d": english(n) + (" dollar." if n == 1 else " dollars.") for n in range(1, 100)}
    for n in range(1, 10):
        for tag, scale in [("h", " hundred"), ("k", " thousand")]:
            amounts[f"@{n}{tag},"] = english(n) + scale + ","
            amounts[f"@{n}{tag}."] = english(n) + scale + " dollars."
    for i, (key, phrase) in enumerate(amounts.items()):
        if i % 20 == 0:
            print("Amount", i, "/", len(amounts), phrase, flush=True)
        bank[key] = pack(voice(phrase, "af_heart", 1.03))
    bank.update(sounds())
    dest = Path("assets/voice.json")
    dest.write_text(json.dumps(bank, ensure_ascii=False, separators=(",", ":")))
    print(
        len(bank),
        "takes",
        round(sum(v["length"] for v in bank.values()), 1),
        "seconds",
        dest.stat().st_size,
        "bytes",
    )


if __name__ == "__main__":
    main()
