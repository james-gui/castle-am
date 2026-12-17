# Native replay checks

Run from the repository root on macOS 14 or newer with Swift 5.9+ and Python 3.11+. The check uses Apple's SDK and the Python standard library.

```sh
python3 -I -B tests/native/check.py
```

For macOS CI, run the same test after the build with `APP` set to the built CastleAM.app directory. This also checks the packaged replay, license, manifests, covers and films byte for byte.

```sh
python3 -I -B tests/native/check.py --bundle "$APP"
```

The harness stages the public replay in a temporary directory. It checks price arithmetic, disclosures, chapter timing, the Swift and Python data exchange, reference blending, colors and display labels. AVFoundation decodes every H.264 frame and AAC track. Stereo separation checks Castle’s music flag because the dry voice track is dual mono. Voice identity is checked in metadata only.

The renderer is stubbed. The checks use no simulator, personal cache, pairing token, network, API keys or downloaded models. The separate `tests/swift/main.swift` suite covers the share inbox and clip sampler.
