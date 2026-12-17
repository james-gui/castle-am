# Running the browser experiments

For the native iOS demo, see the [Mac and simulator guide](ios/RUN.md).

[Open the included player](index.html) in a modern desktop browser. It contains all fonts, logic, recorded speech and media code. The user interface runs from a local file and makes no remote requests during playback. Source links intentionally open external sites. Modern browsers with WebCodecs support can encode the current selection as MP4. The prebuilt clips in [media](media) work independently.

## Local build

The HTML build uses the Python standard library. The original development environment used Python 3.12 and Node 26. Run commands in this directory.

```sh
python3 build.py
python3 -m unittest discover -s tests
node tests/engine.test.js
```

Use `index.html#basket=1&day=week` for the 100-stock cut, `index.html#day=tue` for the earlier Amazon story or `index.html#length=quick` for the short version. The app stores no typed balances in the URL or browser storage.

## Phone preview

On a Mac with Python 3 installed, open **Try on iPhone.command** and press Return to start a temporary Wi-Fi demo. Alternatively, from the unpacked folder run the following command.

```sh
python3 tools/phone.py --host wifi --anytime
```

Use the same trusted Wi-Fi on both devices. Scan the temporary QR with Camera. The landing page offers the interactive studio, a swipeable four-video playlist, the individual videos, and a first-open test. Use Safari's share sheet to save an MP4 before attaching it manually. The standalone player starts muted where required. Tap **Sound on**.

The local preview uses HTTP and a random URL. The host serves a fixed list of demo files with no upload route. Keep these tests on a private network with fictional values. One claim is shared across the session each day. The optional `--anytime` flag removes the hour restriction for testing. Omit it for the 5 to 11 AM window on the host. Stop with Control-C to close the session and expire the links. Run with no arguments for loopback only.

The optional setup notes in the phone preview describe a user-configured [Shortcuts app trigger](https://support.apple.com/en-euro/guide/shortcuts/apde31e9638b/9.0/ios/26). The owner controls it. It detects an app opening or coming to the foreground. It cannot detect a specific tab inside Instagram. This prototype does not install a shortcut, post to a feed or send a message.

## How the edition is built

| File | Responsibility |
| --- | --- |
| [src/engine.js](src/engine.js) | Parses starting amounts, calculates returns, combines issuer exposures and orders stories |
| [src/presets.json](src/presets.json) | Six illustrative accounts, including all 100 distinct tickers |
| [assets/quotes.json](assets/quotes.json) | Six USD closing prices per symbol, display names, source links and input hash |
| [tools/quotes.py](tools/quotes.py) | Reduces an archived OHLCV file to the six closes used in the replay |
| [src/ledger.json](src/ledger.json) and [tools/gather.py](tools/gather.py) | Historical announcement matching, source links, two numerical checks per report and publication sessions |
| [src/narration.js](src/narration.js) | Chooses long and short lines, composes spoken dollar values and times the final edit |
| [src/film.js](src/film.js) | Original vector animation, charts, captions and cover art |
| [tools/lines.js](tools/lines.js), [tools/sound.py](tools/sound.py) and [src/mix.js](src/mix.js) | Enumerates required phrases, renders the voice and score, then mixes the selected clips |
| [src/app.js](src/app.js) and [src/app.css](src/app.css) | Playback, editing, transcript, source drawer, recall demo and delivery previews |
| [src/export.js](src/export.js) and [tools/export_video.py](tools/export_video.py) | Browser and command-line encoders using the same frames and sound |
| [tools/phone.py](tools/phone.py) | Optional temporary phone session, one-use morning claim and media routes |

### Price math and news checks

`python3 tools/gather.py` replays the included evidence excerpts. It extracts 26 figures, checks them against the reviewed ledger and stops on a mismatch. Some explanatory sentences and additional figures, including unusual costs and the count of new stores, were checked manually. Runtime playback uses the built snapshot.

For a new comparison against the same published documents, set `SOURCE_USER_AGENT` to a descriptive name and your own contact email and run `python3 tools/gather.py --refresh`. This optional network check does not discover new news or edit the archive. Rate limits, changed markup or unavailable releases can prevent a match. Review failures before changing an approved script or illustration. No portfolio is sent to a filing site.

The six closes represent October 24, 27, 28, 29, 30 and 31, 2025. For the weekly cut, the initial value is measured at the October 24 close. The price factor is final close divided by initial close, minus one. Cash has a zero change. A stock with no replay prices is rejected, with the existing account kept intact. The price library is a research snapshot. It does not include every historical US listing.

To recreate the small quote file from the source CSVs, supply the [price archive](https://huggingface.co/datasets/mospira/sp500-daily-candles-2025/tree/main) and [company labels](https://github.com/datasets/s-and-p-500-companies/blob/main/data/constituents.csv) to `python3 tools/quotes.py path/to/prices.csv path/to/constituents.csv`. The labels are a separate source that can change. Recheck the results and regenerate speech and videos after any data change.

### New story or portfolio

A portfolio requires no code. Paste two columns into the editor or use the command-line exporter's JSON option below. For a new company event, add its reviewed release and evidence, recording both its publication date and first tradable session. Add fact lines, an event-specific illustration and its labeled statistics, then regenerate the voice bank, build and test. A more general feed would require entity matching, validation and templates beyond the sample.

For custom changes below $10,000 in absolute value, the voice can compose whole-dollar phrases from small recorded units. Sub-dollar moves can be spoken as less than a dollar. For larger amounts, generic phrases keep the spoken direction accurate and the frame shows the measured result. Exact, pre-recorded sentences take priority. To add complete narration for another basket, pass a JSON file with a ticker-to-dollar object as the argument to `tools/sound.py`.

## Optional video tools

The following commands assume a Python virtual environment. Skip these dependencies when using the supplied HTML or MP4 files.

```sh
python -m pip install playwright imageio-ffmpeg
python -m playwright install chromium webkit
python tools/export_video.py daily.mp4 --hd
python tools/export_video.py quick-example.mp4 --hd --quick
python tools/export_video.py week.mp4 --preset 1 --hd
python tools/export_video.py earlier.mp4 --period tue --hd
python tools/export_video.py edited.mp4 --portfolio '{"AMZN":1300,"MSFT":500,"GOOGL":300}' --period fri
```

Use `--voice-only` for no music and `--audio` with an MP3 destination to inspect narration. The command-line renderer uses 30 frames per second and takes its audio from the same browser mix. The prebuilt MP4s are 1080 × 1920. Default exports use 720 × 1280.

### Additional tests

```sh
python tests/browser.py chromium
python tests/browser.py webkit
python tests/phone.py
python tests/media.py
```

Set `CHROMIUM` or `WEBKIT` to an existing compatible Playwright executable if needed. Set `SAVE_VIDEO` to a local MP4 path to exercise the actual browser export in the browser tests. `AUDIT` can point to an existing folder for screenshots. The phone test binds to 127.0.0.1 and does not follow external links.

The engine test checks the known examples, every priced ticker individually, the full quote universe, duplicate symbols, price-only cases, 900 seeded portfolios, voice coverage for whole dollars from 1 through 9,999 and all six presets in both modes across five periods. The media test decodes each shipped video and checks the frame dimensions, clock, audio and long black frames. Browser tests exercise interactions offline. They cannot verify real carrier delivery, physical-device behavior or user comprehension.

## Optional voice rebuild

The release includes the generated voice bank. Regeneration needs Node, Python 3.12, [Kokoro v1.0 model files](https://github.com/thewh1teagle/kokoro-onnx/releases/tag/model-files-v1.0) and the packages below. Put `kokoro-v1.0.onnx` and `voices-v1.0.bin` in a local `models` folder. Model weights and cached takes are excluded from this kit.

```sh
python -m pip install kokoro-onnx==0.6.1 numpy scipy lameenc
export KOKORO_DIR="$PWD/models"
python tools/sound.py
python build.py
node tests/engine.test.js
```

## Credits

- The price data and adapted company labels carry [separate notices](assets/market-data.LICENSE). Names were derived from Wikipedia contributors' [List of S&P 500 companies](https://en.wikipedia.org/wiki/List_of_S%26P_500_companies) via DataHub and shared under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).
- DM Sans, Archivo Black, Bricolage Grotesque and IBM Plex Mono came from Fontsource. See the included notices in [assets/fonts](assets/fonts).
- Lucide icons include their [license](assets/lucide.LICENSE). The animated props, score, foley and Castle AM mark are original prototype assets. Company identifiers belong to their respective owners.
- Synthetic voice generated with [Kokoro](https://huggingface.co/hexgrad/Kokoro-82M) and the af_heart voice, via [kokoro-onnx](https://github.com/thewh1teagle/kokoro-onnx).
- [Mediabunny 1.66.8 source](https://registry.npmjs.org/mediabunny/-/mediabunny-1.66.8.tgz) under [MPL 2.0](assets/mediabunny.LICENSE). The bundled library imports symbols from the unmodified upstream package through [tools/vendor.js](tools/vendor.js). To recreate it, install mediabunny@1.66.8 and esbuild@0.27.0 and run `npx esbuild tools/vendor.js --bundle --global-name=Codec --platform=browser --minify --outfile=assets/codec.min.js`.
- Segno 1.6.6 with its license is under [tools/vendor/segno](tools/vendor/segno). QR codes are generated locally.
