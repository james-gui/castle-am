"""Castle AM's local narration, synchronized phrase track and original instrumental bed.

The renderer uses one absolute clock. All cue/phrase times in the public API are
seconds from the beginning of the WAV, including pauses in the narration.
"""

from __future__ import annotations

import calendar
import datetime as dt
import functools
import hashlib
import math
import os
import re
import tempfile
import threading
import wave
from pathlib import Path

import numpy as np
from scipy import signal

SR = 24_000
OUTPUT_SR = 48_000
VOICES = {"heart": "af_heart", "michael": "am_michael"}
TEMPOS = {"editorial": 100, "ink": 90, "pixel": 113, "dimensional": 94}
_MODELS = Path(__file__).resolve().parents[2] / "sound" / "timed"
_MODEL_LOCK = threading.Lock()
_RELEASE = "https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.1/"
_DIGESTS = {
    "kokoro-v1.0.onnx": "beb0d1848dee9a49da392cc3df26958d46cfa35d321edf434f52949153f0df3a",
    "voices-v1.0.bin": "bca610b8308e8d99f32e6fe4197e7ec01679264efed0cac9140fe9c29f1fbf7d",
}

# Keep the token on the screen verbatim while giving the voice an unambiguous read.
_NAMES = {
    "AMZN": "Amazon", "GOOG": "Alphabet", "GOOGL": "Alphabet", "MSFT": "Microsoft",
    "META": "Meta", "AAPL": "Apple", "NVDA": "Nvidia", "TSLA": "Tesla",
    "JPM": "J P Morgan Chase", "JPMorgan": "J P Morgan", "J.P.": "J P",
    "V": "Visa", "CMG": "Chipotle", "SBUX": "Starbucks", "XOM": "Exxon Mobil",
    "CVX": "Chevron", "AWS": "Amazon Web Services", "ETF": "E T F",
    "ETFs": "E T F's", "EPS": "earnings per share", "P/E": "price to earnings",
    "S&P": "S and P", "Nasdaq": "Nasdaq", "U.S.": "United States", "bps": "basis points",
    "YoY": "year over year", "QoQ": "quarter over quarter",
    **{f"Q{i}": text + " quarter" for i, text in enumerate(
        ["first", "second", "third", "fourth"], start=1
    )},
}
_SMALL = ("zero one two three four five six seven eight nine ten eleven twelve thirteen "
          "fourteen fifteen sixteen seventeen eighteen nineteen").split()
_TENS = "zero ten twenty thirty forty fifty sixty seventy eighty ninety".split()
_SCALES = {"K": "thousand", "M": "million", "B": "billion", "T": "trillion"}
_AMOUNT = re.compile(
    r"(?P<sign>[+−-]?)(?P<currency>\$?)(?P<more>[+−-]?)"
    r"(?P<amount>(?:\d{1,3}(?:,\d{3})+|\d+)(?:\.\d+)?|\.\d+)"
    r"(?P<suffix>[%kmbtKMBT]?)"
)
_DATE = re.compile(r"\d{4}-\d{2}-\d{2}")
_TOKEN = re.compile(r'^([“"‘(]*)(.*?)([,.!?;:’”")…]*)$')
_FINAL = frozenset("a an as at by for from in into its of our per than the to with your".split())
_ADJECTIVAL = frozenset("account balance bet boost charge deal drop fee gain investment loss move portfolio position purchase rally rise stock swing trade".split())


def model_directory() -> Path:
    return Path(os.environ.get("KOKORO_DIR", str(_MODELS))).expanduser().resolve()


def install_models() -> None:
    """Explicit opt-in only. SHA-256 pins are from the upstream GitHub release."""
    import shutil
    import urllib.request

    root = model_directory()
    root.mkdir(mode=0o700, parents=True, exist_ok=True)
    for name, expected in _DIGESTS.items():
        path = root / name
        if path.exists():
            with path.open("rb") as f:
                if hashlib.file_digest(f, "sha256").hexdigest() != expected:
                    raise ValueError(f"Different Kokoro weights already in {root}. Choose another KOKORO_DIR.")
            continue
        with tempfile.NamedTemporaryFile(dir=root, delete=False) as tmp:
            stage = Path(tmp.name)
            try:
                with urllib.request.urlopen(_RELEASE + name, timeout=90) as source:
                    shutil.copyfileobj(source, tmp)
                tmp.flush()
                with stage.open("rb") as f:
                    if hashlib.file_digest(f, "sha256").hexdigest() != expected:
                        raise ValueError(f"Incomplete or unexpected Kokoro model file for {name}")
                stage.replace(path)
            finally:
                stage.unlink(missing_ok=True)


def _integer(n: int) -> str:
    if n < 20:
        return _SMALL[n]
    for scale, unit in ((10**12, "trillion"), (10**9, "billion"), (10**6, "million"),
                        (1_000, "thousand"), (100, "hundred"), (10, "")):
        if n >= scale:
            whole, rest = divmod(n, scale)
            name = _integer(whole) + " " + unit if unit else _TENS[whole]
            return name + (" " + _integer(rest) if rest else "")
    raise ValueError("Number out of range")


def _decimal(amount: str) -> str:
    whole, _, tail = amount.partition(".")
    tail = tail.rstrip("0")
    text = _integer(int(whole or "0"))
    if tail:
        text += " point " + " ".join(_SMALL[int(n)] for n in tail)
    return text


def _dollars(amount: str) -> str:
    whole, _, tail = amount.partition(".")
    if len(tail) > 2:
        return _decimal(amount) + " dollars"
    dollars = int(whole or "0")
    cents = int(tail.ljust(2, "0"))
    parts = []
    if dollars or not cents:
        parts.append(_integer(dollars) + (" dollar" if dollars == 1 else " dollars"))
    if cents:
        parts.append(_integer(cents) + (" cent" if cents == 1 else " cents"))
    return " and ".join(parts)


def _speak_word(word: str, next_word: str) -> tuple[str, bool]:
    """Return spoken form and whether a following expanded unit needs 'dollars'."""
    match = _TOKEN.fullmatch(word)
    if not match:
        return word, False
    prefix, token, suffix = match.groups()
    needs_dollars = False
    if amount := _AMOUNT.fullmatch(token):
        digits = amount["amount"].replace(",", "")
        sign = amount["sign"] or amount["more"]
        unit = amount["suffix"].upper()
        dollars = bool(amount["currency"])
        next_name = next_word.lower().strip(".,;:!?")
        if unit in _SCALES:
            currency = " dollar" if next_name in _ADJECTIVAL else " dollars"
            phrase = _decimal(digits) + " " + _SCALES[unit] + (currency if dollars else "")
        elif unit == "%":
            phrase = _decimal(digits) + " percent"
        elif dollars and next_name in _SCALES.values():
            phrase, needs_dollars = _decimal(digits), True
        elif dollars:
            phrase = _dollars(digits)
            if next_name in _ADJECTIVAL:
                phrase = phrase.removesuffix("s")
        elif re.fullmatch(r"20[1-9]\d", token):
            phrase = "twenty " + _integer(int(token[2:]))
        else:
            phrase = _decimal(digits)
        token = ("plus " if sign == "+" else "minus " if sign else "") + phrase
    elif _DATE.fullmatch(token):
        try:
            stamp = dt.date.fromisoformat(token)
            ending = "th" if stamp.day in (11, 12, 13) else {1: "st", 2: "nd", 3: "rd"}.get(stamp.day % 10, "th")
            token = f"{calendar.month_name[stamp.month]} {stamp.day}{ending}, {stamp.year}"
        except ValueError:
            pass
    else:
        name = token.removeprefix("$")
        stem = name.removesuffix("’s").removesuffix("'s")
        if stem in _NAMES:
            token = _NAMES[stem] + name[len(stem):]
        elif token + "." in _NAMES and suffix.startswith("."):
            token = _NAMES[token + "."]
            suffix = suffix[1:] if next_word else suffix
    return prefix + token + suffix, needs_dollars


def _readings(words: list[str]) -> list[str]:
    readings, append_unit = [], False
    for i, word in enumerate(words):
        spoken, add_unit = _speak_word(word, words[i + 1] if i + 1 < len(words) else "")
        if append_unit:
            unit = "dollar" if i + 1 < len(words) and words[i + 1].lower().strip(".,!?") in _ADJECTIVAL else "dollars"
            spoken = re.sub(r"^([a-zA-Z]+)", rf"\1 {unit}", spoken)
        readings.append(spoken)
        append_unit = add_unit
    return readings


def spoken_text(text: str) -> str:
    """Preview exactly what goes into the voice synthesizer."""
    return " ".join(_readings(text.split()))


@functools.lru_cache(maxsize=1)
def _engine(directory: str):
    import onnxruntime as ort
    from kokoro_onnx import Kokoro

    model = Path(directory) / "kokoro-v1.0.onnx"
    voices = Path(directory) / "voices-v1.0.bin"
    if not model.is_file() or not voices.is_file():
        raise FileNotFoundError(f"Kokoro model or voices missing in {directory}. See server/AUDIO.md.")
    ort.disable_telemetry_events()
    options = ort.SessionOptions()
    options.intra_op_num_threads = 4
    options.inter_op_num_threads = 1
    session = ort.InferenceSession(str(model), sess_options=options, providers=["CPUExecutionProvider"])
    return Kokoro.from_session(session, str(voices))


def _rms(data: np.ndarray) -> float:
    return float(np.sqrt(np.mean(data * data)))


@functools.lru_cache(maxsize=80)
def _take(directory: str, text: str, speaker: str, speed: float):
    # Render the whole sentence together so names, quantities and inflection agree.
    engine = _engine(directory)
    data, sample_rate, phonemes = engine.create_timed(
        text, voice=speaker, speed=speed, lang="en-us",
        sentence_pause=0.16, clause_pause=0.06,
    )
    if sample_rate != SR or not np.all(np.isfinite(data)):
        raise RuntimeError("Invalid speech data from Kokoro")
    audible = np.flatnonzero(np.abs(data) > 0.004)
    if not audible.size:
        raise RuntimeError("Silent speech output from Kokoro")
    start = max(0, int(audible[0]) - round(0.025 * SR))
    stop = min(len(data), int(audible[-1]) + round(0.060 * SR))
    voice = signal.sosfilt(signal.butter(2, 74, "highpass", fs=SR, output="sos"), data[start:stop])
    # Gentle saturation levels peaks between a whisper and a stressed numeral.
    voice = np.tanh(voice * 0.245 / max(0.035, _rms(voice)))
    voice *= 0.152 / max(0.01, _rms(voice))
    taper = min(round(0.012 * SR), len(voice) // 2)
    fade = np.linspace(0, 1, taper)
    voice[:taper] *= fade
    voice[-taper:] *= fade[::-1]
    # The timing-aware graph reports one timestamp for each phoneme. Whitespace
    # boundaries remain intact for most words, including spoken-out amounts.
    onsets = []
    at_word = True
    for p in phonemes:
        if p.phoneme.isspace():
            at_word = True
        elif p.phoneme.isalnum() or p.phoneme in "ˈˌ":
            if at_word:
                onsets.append(max(0, round(p.start * SR) - start))
            at_word = False
    return voice.astype(np.float32), tuple(onsets)


def _edges(readings: list[str], voice: np.ndarray, onsets: tuple[int, ...]) -> list[int]:
    """Locate each *printed* word in the original sentence's spoken timeline."""
    counts = [len(item.split()) for item in readings]
    if len(onsets) == sum(counts):
        limits = list(np.cumsum(counts)[:-1])
        return [0, *(onsets[i] for i in limits), len(voice)]
    # eSpeak may elide adjacent prepositions. For that case, and older models
    # with no durations, estimate syllabic weight and favor nearby quiet frames.
    weights = [sum(len(w.strip(".,!?")) ** 0.65 + 1 for w in r.split()) for r in readings]
    approx = np.cumsum(weights)[:-1] / sum(weights) * len(voice)
    frame = round(SR * 0.01)
    envelope = np.sqrt(np.mean(voice[:len(voice)//frame*frame].reshape(-1, frame) ** 2, axis=1))
    edges = [0]
    for i, center in enumerate(approx):
        radius = min(SR * 0.16, (center - edges[-1]) * 0.48)
        if i + 1 < len(approx):
            radius = min(radius, (approx[i + 1] - center) * 0.48)
        candidates = [n for n in onsets if abs(center - n) <= radius]
        if candidates:
            edge = min(candidates, key=lambda n: abs(n - center))
        else:
            low = max(0, math.ceil((center - radius) / frame))
            high = min(len(envelope), math.ceil((center + radius) / frame))
            if low < high:
                penalty = 0.09 * ((np.arange(low, high) * frame - center) / max(1, radius)) ** 2
                edge = (low + int(np.argmin(envelope[low:high] + penalty))) * frame
            else:
                edge = int(center)
        edges.append(int(edge))
    return [*edges, len(voice)]


def _groups(words: list[str], edges: list[int]) -> list[tuple[int, int]]:
    """Choose 2–5 word beats, preferring clauses over mechanical line breaks."""
    n = len(words)
    cost, ends = [0.0] * (n + 1), [n] * n
    for i in reversed(range(n)):
        candidates = []
        for j in range(i + 1, min(n, i + 5) + 1):
            part = " ".join(words[i:j])
            length = (edges[j] - edges[i]) / SR
            score = 0.22 * (j - i - 3.5) ** 2 + 0.8 * (length - 1.1) ** 2
            score += max(0, len(part) - 23) ** 2 * 0.13
            if j == i + 1 and n > 1:
                score += 1.6
            if j < n:
                if words[j - 1].lower() in _FINAL:
                    score += 2
                if words[j - 1][-1] in ",.?!;:":
                    score -= 1.65
                if words[j].strip(".,!?").lower() in _SCALES.values() and re.search(r"\d", words[j - 1]):
                    score += 20
            if any(w[-1] in "?!;:" for w in words[i:j - 1]):
                score += 3
            candidates.append((cost[j] + score, j))
        cost[i], ends[i] = min(candidates)
    ranges = []
    i = 0
    while i < n:
        ranges.append((i, ends[i]))
        i = ends[i]
    return ranges


def _interval(text: str, start: int, stop: int) -> dict:
    return {"text": text, "at": start / SR, "duration": (stop - start) / SR, "end": stop / SR}


def _cue(text, start, voice_at, end, voice, onsets):
    words = text.split()
    edges = _edges(_readings(words), voice, onsets)
    cue = _interval(text, start, end)
    cue.update(speechAt=voice_at / SR, speechEnd=(voice_at + len(voice)) / SR, phrases=[])
    for i, j in _groups(words, edges):
        a = start if i == 0 else voice_at + edges[i]
        b = end if j == len(words) else voice_at + edges[j]
        cue["phrases"].append(_interval(" ".join(words[i:j]), a, b))
    return cue


def _underscore(voice: np.ndarray, cues: list[dict], pace: float, treatment: str) -> np.ndarray:
    """Quiet, original stereo score. No external recordings, loops or network."""
    beat = 60 / (TEMPOS[treatment] * pace)
    mix = np.zeros((len(voice), 2), np.float32)
    rng = np.random.default_rng(612)

    def add(seconds: float, x: np.ndarray, pan: float = 0):
        i = round(seconds * SR)
        n = min(len(x), len(mix) - i)
        if n <= 0 or i < 0:
            return
        mix[i:i+n, 0] += x[:n] * (1 - pan)
        mix[i:i+n, 1] += x[:n] * (1 + pan)

    def time(seconds):
        return np.arange(round(seconds * SR)) / SR

    def note(midi: int, length: float, attack: float = 0.042):
        t = time(length)
        phi = 2 * math.pi * 440 * 2 ** ((midi - 69) / 12) * t
        env = (1 - np.exp(-t / attack)) * np.exp(-2.2 * t / length)
        tail = np.clip((length - t) / (0.22 * length), 0, 1)
        tone = np.sin(phi)
        if treatment == "pixel":
            # Round off the square-wave colour to keep the top end soft.
            tone += 0.23 * np.sin(3 * phi) + 0.09 * np.sin(5 * phi)
            env *= np.exp(-2.1 * t / length)
        elif treatment == "ink":
            tone += 0.31 * np.sin(2 * phi) * np.exp(-6 * t)
            env *= 1 + 0.055 * np.sin(2 * math.pi * 4.4 * t)
        elif treatment == "dimensional":
            tone = 0.6 * np.sin(phi + 0.22 * np.sin(2.01 * phi)) + 0.4 * np.sin(1.004 * phi)
        else:
            tone += 0.15 * np.sin(2.004 * phi) + 0.05 * np.sin(3.01 * phi)
        return env * tail * tone

    # Soft electric keys, a muted pulse and tiny, off-centre brushed accents.
    progression = [(42, 52, 57, 61, 64), (38, 54, 57, 61, 64),
                   (45, 52, 56, 59, 61), (40, 54, 56, 59, 64)]
    t = time(0.32)
    kick = np.sin(2 * math.pi * (59 * t + 1.4 * (1 - np.exp(-36 * t)))) * np.exp(-19 * t)
    for bar in range(math.ceil(len(voice) / SR / (4 * beat))):
        bass, *chord = progression[bar % 4]
        now = bar * 4 * beat
        add(now, note(bass, beat * 3.3) * 0.86)
        for k, midi in enumerate(chord):
            add(now + k * 0.018, note(midi, beat * 4.4) * 0.42, (k - 1.5) * 0.22)
        if treatment == "pixel":
            for step, key in enumerate(chord):
                add(now + (step + 4) * beat / 2, note(key, 0.46 * beat, 0.008) * 0.37, 0.3)
        else:
            add(now + 2.75 * beat, note(chord[-1], 1.3 * beat, 0.012) * 0.20, 0.33)
        add(now, kick * 0.7)
        add(now + 2 * beat, kick * 0.54)
        for pulse in (0.52, 1.52, 2.52, 3.52):
            t = time(0.11)
            hiss = np.diff(rng.standard_normal(len(t) + 1)) * np.exp(-51 * t)
            swing = 0.11 if treatment == "ink" else 0.0
            add(now + beat * (pulse + swing), hiss * 0.044, 0.32 if pulse < 2 else -0.32)

    # A light page-turn accent across some edits, never over every word.
    for i in range(1, len(cues), 2):
        t = time(0.24)
        noise = signal.sosfilt(signal.butter(2, [460, 3400], fs=SR, btype="bandpass", output="sos"),
                               rng.standard_normal(len(t)))
        swoosh = np.sin(math.pi * t / 0.24) ** 3 * noise
        add(cues[i]["at"] - 0.13, 0.084 * swoosh, (-1) ** (i // 2) * 0.36)

    # Duck under consonants. Keep the bed below the spoken program on phone speakers.
    env_filter = signal.butter(2, 4.5, fs=SR, btype="lowpass", output="sos")
    voiced = np.clip(signal.sosfiltfilt(env_filter, np.abs(voice)) / 0.07, 0, 1)
    mix *= (1 - 0.32 * voiced[:, None]).astype(np.float32)
    mix *= 0.016 / max(0.01, _rms(mix))
    return mix


def _write_wav(out: Path, stereo: np.ndarray) -> None:
    out.parent.mkdir(parents=True, exist_ok=True)
    # Publish atomically so a failed synth never replaces the last good take.
    with tempfile.NamedTemporaryFile(dir=out.parent, suffix=".wav", delete=False) as temp:
        path = Path(temp.name)
        try:
            with wave.open(temp, "wb") as wav:
                wav.setparams((2, 2, OUTPUT_SR, 0, "NONE", "not compressed"))
                wav.writeframes(np.rint(stereo * 32767).astype("<i2").tobytes())
            temp.flush()
            path.replace(out)
        finally:
            path.unlink(missing_ok=True)


def build_narration(
    lines: list[str],
    destination: Path,
    *,
    voice: str = "heart",
    pace: float = 1.0,
    music: bool = True,
    treatment: str = "editorial",
) -> list[dict]:
    """Generate a 48 kHz stereo WAV and aligned scene and caption timing records.

    Each input string is narrated in one take. Use short sentences and pass
    financial symbols directly, e.g. "AMZN added $25.60." The returned text
    preserves original display forms. Playback rate should stay at 1.0.
    """
    if not isinstance(lines, (list, tuple)) or not 1 <= len(lines) <= 40:
        raise ValueError("Provide 1–40 short narration lines")
    if not all(isinstance(s, str) and s.strip() and len(s) <= 480 and re.search(r"\w", s) for s in lines):
        raise ValueError("Each narration line needs 1–480 characters of readable text")
    if not 0.85 <= pace <= 1.2:
        raise ValueError("Choose pace from 0.85 to 1.20")
    if treatment not in TEMPOS:
        raise ValueError("Choose editorial, ink, pixel or dimensional")
    speaker = VOICES.get(voice, voice)
    if speaker not in VOICES.values():
        raise ValueError("Choose heart or michael")
    directory = str(model_directory())
    speed = round((1.04 if speaker == "af_heart" else 1.02) * pace, 4)
    lines = [" ".join(s.split()) for s in lines]
    cues, takes = [], []
    cursor = 0
    for idx, text in enumerate(lines):
        # ONNX and phonemizer state are shared by concurrent local requests.
        with _MODEL_LOCK:
            samples, onsets = _take(directory, spoken_text(text), speaker, speed)
        at = cursor + round(SR * (0.18 if idx == 0 else 0.042) / pace)
        last = idx == len(lines) - 1
        hold = 0.25 if text.endswith("?") else 0.17
        end = at + len(samples) + round(SR * (0.51 if last else hold) / pace)
        cues.append(_cue(text, cursor, at, end, samples, onsets))
        takes.append((at, samples))
        cursor = end
        if cursor > SR * 150:
            raise ValueError("Narration exceeds the 150 second reel limit")

    narration = np.zeros(cursor, np.float32)
    for at, samples in takes:
        narration[at:at+len(samples)] = samples
    if music:
        mix = _underscore(narration, cues, pace, treatment)
        mix += narration[:, None]
    else:
        mix = np.column_stack([narration, narration])
    mix[:round(0.095 * SR)] *= np.linspace(0, 1, round(0.095 * SR))[:, None]
    tail = min(len(mix), round(0.40 * SR))
    mix[-tail:] *= np.linspace(1, 0, tail)[:, None]
    stereo = signal.resample_poly(mix, OUTPUT_SR // SR, 1, axis=0)
    peak = float(np.max(np.abs(stereo)))
    if not np.isfinite(peak) or peak == 0:
        raise RuntimeError("No playable audio was generated")
    # Leave headroom for the AAC encoder and phone playback.
    stereo *= min(1, 0.82 / peak)
    _write_wav(Path(destination), stereo)
    return cues


if __name__ == "__main__":
    import argparse
    import json

    cli = argparse.ArgumentParser(description="Install voice assets or audition a local Castle narration.")
    cli.add_argument("--install-models", action="store_true", help="Fetch and verify the two speech assets")
    cli.add_argument("--preview", type=Path, help="Destination for a short stereo WAV")
    cli.add_argument("--voice", choices=VOICES, default="heart")
    cli.add_argument("--pace", type=float, default=1)
    cli.add_argument("--treatment", choices=TEMPOS, default="editorial")
    cli.add_argument("--dry", action="store_true", help="Omit the instrumental track")
    args = cli.parse_args()
    if not args.install_models and not args.preview:
        cli.error("Choose --install-models, --preview PATH, or both")
    if args.install_models:
        install_models()
        print(f"Verified Kokoro speech assets in {model_directory()}.")
    if args.preview:
        timings = build_narration(
            ["Your portfolio gained $154 on Friday.",
             "So how did Amazon alone add $240?",
             "The other seven stocks cost you $86."],
            args.preview, voice=args.voice, pace=args.pace, music=not args.dry, treatment=args.treatment,
        )
        print(json.dumps(timings, indent=2))
