# Animation references

A reference adjusts illustration, motion, color, texture, typography, transition and speed. It cannot supply news or change financial figures. An imported style is a suggestion. Keep the selection editable.

## Paths through the inbox

- **YouTube.** Pass a public Short, watch URL, or youtu.be link to `inspire.analyze_youtube`. Run this blocking call on a worker. Only a normalized watch URL, fixed instructions and a response schema go to Gemini. No scraping, video download or local file upload is involved. The module requests the first 12 seconds at three samples per second. A profile is returned only after validating the structured response. Public access alone does not establish usage rights. Use references with permission.
- **Movie or still.** Call `inspire.style_from_features` with local measurements. Pass mean RGB frame change normalized to 0–1 as `change` and mean color differences `warm`, `cool`, `chroma` on 0–255 scales. Optional `dominant` is a hex color. Optional `edges` estimates high-contrast neighbor density from 0–1. For stills, pass `still: true` and omit change. A still cannot reveal timing, so timing uses defaults.
- **Manual choice.** Call `inspire.style_preset` with `editorial`, `dimensional`, `ink` or `pixel`. Preserve the source label when saving. A bookmark without analysis should offer a manual choice.

Results include `source`, `model`, `id`, `url`, `title`, `summary`, `treatment`, `motion`, `type`, `texture`, `cut`, `palette` (accent, background and text), `pace` (0.90–1.15) and `confidence`. Confidence is a heuristic, not a measured probability. Treat display labels as untrusted text. Only pass validated rendering controls to downstream animation code. Color correction keeps text contrast at least 4.5 to 1 and accent contrast at least 3 to 1.

## Configuration and troubleshooting

The Mac service retrieves the credential from the current user's Keychain item `com.jamesgui.castleam.gemini`. Allow the Keychain prompt on the Mac. The key is sent in a header to Google's HTTPS endpoint. It is never embedded in the app or appended to URLs. A caller may set `cache_dir` to a private directory outside Git. The cache keeps normalized profiles only and refreshes on access after 24 hours. Omit it to disable storage.

[Google's YouTube preview](https://ai.google.dev/gemini-api/docs/video-understanding#youtube) works with public clips. Provider access, availability and billing vary by project. The request uses [Gemini generateContent](https://ai.google.dev/api/generate-content) with Gemini 3.1 Flash-Lite. See [pricing](https://ai.google.dev/gemini-api/docs/pricing) and [error guidance](https://ai.google.dev/gemini-api/docs/troubleshooting). Account authorization for model discovery does not prove generation access.

Catch `InspireError`. The exception string is safe for the interface. For `billing` (HTTP 402), check the project in [AI Studio](https://aistudio.google.com/billing) or use an eligible free-tier project. For `credentials` or `keychain`, check the Mac configuration. For `quota` or `network`, offer a later retry. For `unavailable` or `analysis_failed`, choose a different public clip. Offer manual style selection and local video import for all of these cases. Do not claim a successful analysis when a provider declines a request.

## Checks

Run `python3 -m unittest server.test_inspire` from the repository root for offline tests. To check a link with the configured project, this command generates one request and may consume model quota.

```sh
python3 -c 'from server.inspire import analyze_youtube; print(analyze_youtube(input("Public YouTube URL? ")))'
```

Sample link formats verified through YouTube’s public oEmbed endpoint include [Shapes in Motion](https://www.youtube.com/shorts/iXMrCCMSr7A) and [Abstract glass](https://www.youtube.com/shorts/cnp2wajRBIU). Link availability can change. These checks confirm public metadata and a vertical player, independently of Gemini generation.
