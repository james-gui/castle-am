"""Run with .venv/bin/python -m unittest server.test_audio from the repository root."""

import json
import tempfile
import unittest
import wave
from pathlib import Path
from unittest.mock import patch

import numpy as np

from server import audio


class ReadingTests(unittest.TestCase):
    def test_financial_readings(self):
        cases = {
            "AMZN added $240.": "Amazon added two hundred forty dollars.",
            "NVDA lost $1,031.01.": "Nvidia lost one thousand thirty one dollars and one cent.",
            "+$0.50 and −$1.": "plus fifty cents and minus one dollar.",
            "$-5.34": "minus five dollars and thirty four cents",
            "GOOGL rose 0.07%.": "Alphabet rose zero point zero seven percent.",
            "MSFT’s sales grew 4.60%.": "Microsoft’s sales grew four point six percent.",
            "JPM added $1.00.": "J P Morgan Chase added one dollar.",
            "AWS reported $1.6B.": "Amazon Web Services reported one point six billion dollars.",
            "A $10,000 position.": "A ten thousand dollar position.",
            "A $2.4 billion deal.": "A two point four billion dollar deal.",
            "$0.9 million in sales.": "zero point nine million dollars in sales.",
            "The S&P 500.": "The S and P five hundred.",
        }
        for text, spoken in cases.items():
            with self.subTest(text=text):
                self.assertEqual(audio.spoken_text(text), spoken)

    def test_invalid_args_dont_touch_the_model(self):
        with patch.object(audio, "_take") as generate:
            for lines, settings in [
                ([], {}), (["  "], {}), (["!"], {}), (["x" * 481], {}),
                (["Okay."], {"pace": 2.1}), (["Okay."], {"voice": "unknown"}),
                (["Okay."], {"treatment": "unknown"}),
            ]:
                with self.assertRaises(ValueError):
                    audio.build_narration(lines, Path("unused.wav"), **settings)
            generate.assert_not_called()

    def test_multiple_spoken_words_for_a_single_display_word(self):
        data = np.zeros(audio.SR, np.float32)
        expected = audio._edges(["made", "one hundred dollars", "today."], data, (0, 3, 6, 9, 15))
        self.assertEqual(expected, [0, 3, 15, audio.SR])
        edges = audio._edges(["made", "one hundred dollars", "today."], data, ())
        self.assertTrue(all(a < b for a, b in zip(edges, edges[1:])))
        self.assertEqual(edges[-1], audio.SR)

    def test_continuous_timings_and_original_labels(self):
        phrases = ["Is AMZN really up 4.5%?", "A $2.4 billion deal led the headlines."]
        voice = np.sin(np.arange(audio.SR) / 28) * 0.14
        with tempfile.TemporaryDirectory() as directory, patch.object(
            audio, "_take", return_value=(voice, ())
        ):
            output = Path(directory) / "sound.wav"
            cues = audio.build_narration(phrases, output)
            json.dumps(cues)
            self.assertEqual(cues[0]["at"], 0)
            self.assertEqual(cues[0]["end"], cues[1]["at"])
            self.assertTrue(any("$2.4 billion" in p["text"] for p in cues[1]["phrases"]))
            for cue, original in zip(cues, phrases):
                self.assertEqual(" ".join(p["text"] for p in cue["phrases"]), original)
                self.assertEqual(cue["at"], cue["phrases"][0]["at"])
                self.assertEqual(cue["end"], cue["phrases"][-1]["end"])
                self.assertLess(cue["at"], cue["speechAt"])
                self.assertLess(cue["speechAt"], cue["speechEnd"])
                self.assertLess(cue["speechEnd"], cue["end"])
                for p, q in zip(cue["phrases"], cue["phrases"][1:]):
                    self.assertEqual(p["end"], q["at"])
                    self.assertGreater(p["duration"], 0)
            with wave.open(str(output), "rb") as f:
                self.assertEqual((f.getnchannels(), f.getsampwidth(), f.getframerate()), (2, 2, 48_000))
                self.assertEqual(f.getnframes() / f.getframerate(), cues[-1]["end"])

    def test_failure_preserves_earlier_file(self):
        with tempfile.TemporaryDirectory() as directory, patch.object(
            audio, "_take", side_effect=ValueError("no model")
        ):
            output = Path(directory) / "sound.wav"
            output.write_bytes(b"previous")
            with self.assertRaises(ValueError):
                audio.build_narration(["Ready."], output)
            self.assertEqual(output.read_bytes(), b"previous")


@unittest.skipUnless((audio.model_directory() / "kokoro-v1.0.onnx").is_file(), "Install Kokoro for real TTS")
class RealAudioTests(unittest.TestCase):
    def test_real_voices_and_original_scores(self):
        with tempfile.TemporaryDirectory() as directory:
            wav = Path(directory) / "mix.wav"
            lines = ["Your portfolio gained $154 on Friday.", "The biggest move was Amazon."]
            def render(**kwargs):
                cues = audio.build_narration(lines, wav, **kwargs)
                with wave.open(str(wav), "rb") as f:
                    length = f.getnframes()
                    self.assertEqual(length / f.getframerate(), cues[-1]["end"])
                    samples = np.frombuffer(f.readframes(length), "<i2").reshape(-1, 2) / 32768
                self.assertLess(np.max(np.abs(samples)), 0.85)
                self.assertGreater(audio._rms(samples), 0.085)
                return samples

            dry = render(music=False)
            self.assertTrue(np.array_equal(dry[:, 0], dry[:, 1]))
            scores = []
            for treatment in ("editorial", "pixel", "ink", "dimensional"):
                mix = render(treatment=treatment)
                self.assertEqual(mix.shape, dry.shape)
                self.assertFalse(np.array_equal(mix[:, 0], mix[:, 1]))
                self.assertTrue(all(not np.array_equal(mix, previous) for previous in scores))
                scores.append(mix)
            faster = render(voice="af_heart", pace=1.15, music=False)
            self.assertLess(len(faster), len(dry))
            alternate = render(voice="michael")
            self.assertFalse(np.array_equal(alternate, dry))


if __name__ == "__main__":
    unittest.main()
