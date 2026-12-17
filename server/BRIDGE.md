# Castle AM Mac companion

The native app in iOS Simulator requests films from a process on the same Mac. Run the companion from the repository root after setting up the renderer and [voice models](AUDIO.md).

```sh
.venv/bin/python -m server.bridge
```

Keep the process running while creating a reel or expecting a morning render. Control-C stops it and asks the current render to cancel. The companion binds only to `127.0.0.1:58271`. A physical phone cannot reach this address on the Mac.

## Pairing and privacy

The first start creates a random 32-byte pairing secret in `~/Library/Application Support/CastleAM/token`. The file holds 64 lowercase hexadecimal characters with mode `0600`. The simulator runner copies it to the app’s private Application Support directory. Reuse it across restarts. To replace a lost or exposed secret, stop the companion, remove only the Mac’s token file and run the pairing flow again. Keep both copies out of source control and logs.

Provider keys stay on the Mac. Configure the Keychain entries in [Market](MARKET.md) and [Animation references](INSPIRE.md) for the features you use. Starting the companion reads the local cache. A due morning job, a manual render, a price refresh or an explicit YouTube analysis can initiate provider work. For an offline render, choose the historical replay and turn off Astra camera direction. The native app can schedule its own local notification. Enabling a render requires no notification permission.

## Requests

Send the pairing secret in the `Authorization` header using the `Bearer` scheme on every request, including downloads. Use the exact loopback host and port. The companion rejects browser origins and sends no CORS headers. POST bodies are UTF-8 JSON objects with `Content-Type: application/json` and a known length of at most 16 KiB. Errors return a non-2xx status and an object with a stable `code` and displayable `error`.

| Method and path | Request body | Result |
| --- | --- | --- |
| `GET /state` | — | Cached `personal` market or null, validated `settings`, newest-first `episodes`, latest `job`, `refreshing` and `issue` |
| `GET /job` | — | An object containing `job`, initially null |
| `POST /settings` | Preferences | Replaces saved preferences and returns `{"ok":true}` |
| `POST /refresh` | `{}` | Acknowledges a background refresh. An existing refresh continues if already running |
| `POST /youtube` | `{"url":"…"}` | A validated Gemini style profile, cached privately for 24 hours |
| `POST /generate` | Preferences | Starts one job and returns it directly. Another active render returns HTTP 409 |
| `POST /cancel` | `{"id":"job-id"}` | Requests cancellation at the next progress callback |
| `GET /file/<id>/cover.jpg` | — | Complete JPEG with a byte length |
| `GET /file/<id>/film.mp4` | — | Complete MP4 with a byte length |
| `POST /delete` | `{"id":"episode-id"}` | Removes the generated film folder after checking the manifest and files |

[Preferences](brief.py) include `edition`, `style`, `voice`, `music`, `length`, `direct`, `enabled` and `minute`. Omitted fields take their defaults. Generating a film uses a snapshot of the supplied preferences and leaves saved settings alone. YouTube analysis and new refreshes each have a six-request rolling minute limit. The market client also enforces its provider quota across restarts.

Poll `/job` while `status` is `running`. Each job includes `id`, `phase`, fractional `progress`, `trigger` (manual or morning), `episode` and `error`. A completed job is `ready`, `failed` or `cancelled`. Read `/state` again when it finishes. A running network request or voice pass may need to finish before cancellation takes effect. `/state.morningJob` also reports the latest scheduled job and its local `alertDate` (`YYYY-MM-DD`). The Mac saves this one result beside the schedule so a later manual job or restart cannot change the reel opened by an alert. An interruption or missing film produces a failure. Other jobs live in memory. Finished films and saved settings survive a normal restart.

## Morning delivery

**Prepare on Mac** sets `enabled` and `minute` from 0 to 1439 in Mac local time. The separate **Daily reminder** choice stays on the simulator. The process checks the clock about once a second and starts ten minutes before the chosen time, including across midnight. A target less than ten minutes away starts the render on the next check. A time that has already passed starts the schedule tomorrow.

If the Mac was asleep or another job was running, the companion catches up when available later that day. It saves the alert date in `settings.json` before starting. This prevents repeat attempts after a restart or repeated daylight-saving hour. A failed or cancelled morning job can be retried manually. The companion installs no background service and cannot wake the Mac. An alert can arrive before a late render finishes.

## Optional iPhone delivery

The [standalone phone](../docs/MORNING.md) uses Files. It needs no network exposure of the companion. [Prepare iPhone Brief](../tools/export_phone_brief.py) exports a single owner-readable file after reconciling the saved close, holdings, disclosure URLs, reel metadata and media. The packet has no extra encryption. Anyone who can read it can access the portfolio and film.

[Share iPhone Briefs](../tools/phone_folder.py) records explicit consent to one empty, private folder outside the repository. Successful personal renders can update `Latest.castlebrief`. The [publisher](phone_publication.py) rechecks folder identity, permissions, prior file ownership and freshness before committing. A failed delivery leaves the local render available. A sync provider can copy files to other devices. Use only an unshared folder you control.

```sh
./Share\ iPhone\ Briefs.command --status
./Share\ iPhone\ Briefs.command --disable
```

The first command reports the last publication and schedule. The second revokes future writes and style reads. It keeps prior files, signed-in services and scheduling intact.

A phone can save a small `MorningStyle.json` in the chosen folder. One scheduled personal render reads one validated preset. The style, narrator, length and music can change. The schedule, edition and Astra preference remain under Mac control. A missing or invalid preset, or an explicit reset, uses the Mac choices. Manual renders and replays never take their settings from the phone.

## Storage and tests

Generated episodes stay under `~/Library/Caches/CastleAM/films/<id>/` until removed or the system purges caches. **Remove old generated reels in the app to reclaim space.** There is no automatic retention limit. Each deletion is restricted to a matching manifest, cover and movie. The companion skips incomplete folders, rejects links and refuses to delete folders with additional entries. If a render was interrupted by a force quit, inspect leftover `.render-*` folders there while the server is stopped. Bundled replays live in the app separately.

Run the offline suite from the repository root.

```sh
.venv/bin/python3.12 -m unittest -v server.test_bridge
```

The tests use temporary directories, synthetic credentials, loopback ports chosen by the OS, a controlled clock and simulated providers. They exercise authorization, request parsing, storage failures, morning scheduling, cancellation, playback downloads and restricted deletion without using live keys.
