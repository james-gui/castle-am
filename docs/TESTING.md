# Verification

The [walkthrough](DEMO.md) uses Castle AM in an iPhone 14 simulator. The screen recording was edited for time and combined with narration and synchronized reel audio. The sample is the October 31, 2025 replay. Current prices, personal films, service tokens, private reference clips and provider credentials stay outside this repository.

## Hands-on checks

These checks involved operating controls in the running iOS app or system UI on iPhone 14 and iPhone 17e simulators. They describe observed behavior on those configurations.

| Area | What was exercised |
| --- | --- |
| First launch | Built a clean source archive using the Xcode-only preview on iPhone 14. Opened the eight-stock account and played an included sample with the companion disconnected. Reopened the paired app without resetting its data. |
| Portfolio | Switched time periods, inspected individual positions, changed sort order and hid balances. Checked the accessibility chart value in privacy mode. Tapped daily impact, switched contributors and jumped into a chapter. |
| Player | Paused, sought, resumed, muted, swiped between cuts, replayed, opened Details, followed the SEC link and jumped back to the cloud-profit chapter. Confirmed the displayed end time and numeric slider position. |
| Saving | Used the simulator share sheet to save a historical MP4 to Files and Photos. Reimported local files. Checked both Cancel and Continue on the personal-data prompt. No message was sent. |
| Import | Used Photos, Files, local stills and the system share extension. Submitted a public YouTube Short from Safari. Tried typed links, a malformed link and manual Instagram and TikTok styles. Reopened saved references and edited the mix. |
| Personalization | Imported [Pulse](assets/Pulse.mp4). The suggestion was Ticker tape, 0.95×, smooth motion and fades. Created a Quick cut, opened the ready banner and verified that its settings matched the import. The new cut still played after disconnecting and relaunching the app. |
| Rendering | Tried both voice samples, lengths and music controls. Rendered films from the replay and a Massive close. Cancelled a running job and checked for a partial film. Confirmed a completed edition with Astra camera direction. |
| Daily delivery | Used the six-second preview. Also set a temporary daily time and verified an actual scheduled render. Made a different manual reel afterward, restarted the companion and closed the app. Tapping the scheduled alert played its own film from the start. Restored the schedule to Off. |
| Shortcuts | Ran Play daily brief and New reel from the Shortcuts app. Tested the launch paths from a closed app and over an existing presentation. No personal automation was installed. |
| Recall pilot | Completed the headline and video practice paths, checked correct and deliberately wrong answers and verified that practice kept group totals empty. These are functional checks. They provide no evidence of a recall advantage. |

## Boundaries observed

- Gemini declined the live public Short request with HTTP 402. Castle preserved the link and allowed a manual selection and retry. Successful YouTube inference requires an eligible project with available credit. The demo uses local measurements.
- Instagram and TikTok URLs follow the manual path. Actual share payloads from those installed social apps were not exercised.
- The simulator offered Files and Photos. Delivery to a real Messages recipient, Siri voice recognition, a signed phone, TestFlight and an unattended production server were outside the verified setup.
- System recording did not provide speaker audio. The test checked playback visually, validated the original encoded audio and used the original reel tracks in the walkthrough.

## Reproduce the checks

From the repository root, follow [setup](../ios/RUN.md) first. The full local suite includes actual speech synthesis and a renderer check when the model files, Chrome and renderer packages are available.

```sh
.venv/bin/python -B -m unittest discover -s server -t .
.venv/bin/python -B -m unittest discover -s tests -p 'test_*.py'
node tests/engine.test.js
.venv/bin/python -I -B tests/native/check.py
tests/delivery/run.sh
xcrun swiftc ios/Shared/Inbox.swift ios/Share/Measure.swift tests/swift/main.swift -o /tmp/castle-reference-tests
/tmp/castle-reference-tests
cat ios/App/Comparison.swift tests/comparison/main.swift | xcrun swift -swift-version 5 -
```

The [macOS workflow](../.github/workflows/ios.yml) runs a smaller provider-independent suite. It builds both targets, checks the included assets, packages and unpacks the simulator app, boots a simulator, checks for a live process and captures the launch screen. It can be started manually. An unsigned simulator artifact requires a Mac with a compatible runtime.

The [native harness](../tests/native/README.md) checks that the eight-position ledger reconciles, narration timings match the films, disclosure links match the replay and Swift settings can be decoded by the companion. The [delivery tests](../tests/delivery/DeliveryTests.swift) use memory storage and a simulated transport for races, broken connections, missed trading days and restarts. The transport can hold a request until the app changes state. Checks cover returning before and after download completion, including a cancelled launch that finishes after the next foreground session starts.
