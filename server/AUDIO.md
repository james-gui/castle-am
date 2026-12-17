# Castle audio

Synthesize each line as a whole take, with a natural pause before the next scene. The source script is the caption text. A separate pronunciation pass expands tickers, dollar amounts and percentage changes. Speech never leaves the Mac.

## Install

Run these commands from the repository root. Reuse the app’s Python 3.12 environment if it already exists.

```sh
test -x .venv/bin/python || uv venv --python 3.12 .venv
uv pip install --python .venv/bin/python -r server/audio-requirements.txt
.venv/bin/python -m server.audio --install-models
```

The installer fetches [Kokoro’s timing-aware ONNX release](https://github.com/thewh1teagle/kokoro-onnx/releases/tag/model-files-v1.1) and checks both SHA-256 digests. The English files are named `kokoro-v1.0.onnx` and `voices-v1.0.bin` even on the v1.1 release. Allow about 354 MB. They live in `../sound/timed`, outside the repository. To move them, set `KOKORO_DIR` for installation and for the server. Normal rendering never initiates a download.

## Audition

```sh
.venv/bin/python -m server.audio --preview /tmp/castle.wav --voice heart
afplay /tmp/castle.wav
.venv/bin/python -m server.audio --preview /tmp/castle-dry.wav --voice michael --dry
.venv/bin/python -m unittest -v server.test_audio
```

The preview prints all timing records. The real synthesis test runs when the weights are installed.

## Renderer contract

```python
from pathlib import Path
from server.audio import build_narration

cues = build_narration(
    ["Your portfolio gained $154 on Friday.", "Amazon alone added $240."],
    Path("briefing.wav"),
    voice="heart", pace=1.0, music=True, treatment="editorial",
)
seconds = cues[-1]["end"]
```

- `heart` and `michael` select Kokoro’s `af_heart` and `am_michael`. The model synthesizes at the chosen pace between 0.85 and 1.2. Play the resulting file at 1×.
- Every input line becomes a scene. Prefer short sentences with unambiguous dollar amounts, percentage signs and company names. For example, AMZN and $0.25 become “Amazon” and “twenty five cents” in speech. Call `spoken_text(line)` to check unusual spellings.
- Each scene has `text`, `at`, `duration`, `end`, `speechAt`, `speechEnd` and `phrases`. Phrase records have `text`, `at`, `duration` and `end`. All timestamps are absolute seconds in the same 48 kHz stereo PCM WAV. Use the interval from `at` inclusive to `end` exclusive for the visual clock. Never sum rounded frame durations.
- Captions generally hold two to five printed words. The timing-aware model provides phoneme onsets. When the phonemizer joins words or an older model lacks timings, syllabic weight and nearby speech energy provide approximate boundaries.
- The original instrumental track adjusts its tempo and voicing to the selected treatment. Choose `editorial`, `ink`, `pixel` or `dimensional`. Set `music=False` for narration alone. Music and transitions never change the scene timings.
- The output WAV is atomically replaced on success. Temporary sentence takes live in a bounded process cache. Never put private live audio or model files in Git.

The voice assets come from [Kokoro-82M](https://huggingface.co/hexgrad/Kokoro-82M) via [kokoro-onnx](https://github.com/thewh1teagle/kokoro-onnx). The score and transitions are generated locally from oscillators, filtered noise and envelopes.
