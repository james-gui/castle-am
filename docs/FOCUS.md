# Morning focus

Castle AM interrupts one habit. Open a selected site during your morning window and it asks you to watch the largest changes in your portfolio. Leave five seconds in and the next selected site offers to resume the same film. Finish once and all your choices are released for the day.

[Watch Instagram in Safari](Instagram-in-Safari.mp4?raw=true) · [Scene notes](Instagram-in-Safari.srt) · [Run the UI tests](../tests/iosui/README.md)

<img src="assets/instagram-gate.png" width="235" alt="A Safari tab asking the user to watch the brief"> <img src="assets/instagram-player.png" width="235" alt="Amazon added $512.64 to the simulated account"> <img src="assets/instagram-resume.png" width="235" alt="Safari offering to resume the unfinished reel">

## What you can show

| Starting point | What happens | Evidence |
| --- | --- | --- |
| Instagram Reels in Safari | Tap **Watch brief**, confirm the system prompt and watch in Castle. The Home button interrupts playback. Opening Safari again offers **Resume brief**. | The continuous recording shows the signed-out Instagram website. The reel resumes at 5.46 seconds. The film’s original narration was restored to the silent screen capture. Instagram controls its load time and sign-in screen. |
| Hacker News in Safari | Leave through **Finish later**, return to Safari and finish the same reel. Wait three seconds for the site to reopen. | The [Hacker News recording](Safari-to-Castle.mp4?raw=true) shows two iPhone 14 Simulator captures joined at Resume. The original film supplies the audio. A second continuous run also checked reload and same-day reopening. |
| A selected installed app | Apple Screen Time is meant to show a shield. Its primary button requests that iOS open Castle. The secondary button closes the app. | Implemented. Simulator authorized Screen Time and saved categories, but showed no app choices or shield. Native enforcement and the button handoff still need a signed iPhone test. |

The browser demo uses a Safari Web Extension. It has no Shortcuts dependency. No signed-in social account is required. The website rule applies to the selected host, including its non-video pages. The demo does not insert a reel into a social feed.

## Try it in Simulator

1. Install Xcode with an iPhone runtime running **iOS 26.5 or later**. Open [Preview Focus.command](../Preview%20Focus.command) for the included historical films, or [Run Focus.command](../Run%20Focus.command) for the [Mac renderer](../ios/RUN.md). Both use the **CastleFocus** scheme. The latter enables pairing on Simulator only.
2. On Portfolio, tap the sunrise. Under **Safari sites** pick **Hacker News** for a fast public page or **Instagram** for Reels. Select **All day** for a demo at any time. Leave **Return automatically** on and tap **Start focus** or **Save changes**. The first save turns it on.
3. On the simulated iPhone open **Settings → Apps → Safari → Extensions → Castle AM**. Enable **Allow Extension**. Tap the chosen domain, select **Allow** and go back. Leave other sites on Ask. If the in-app button opens the top of Settings, follow this path manually. The app can check whether the extension is enabled. A visit confirms individual site access.
4. In Safari open [Hacker News](https://news.ycombinator.com/) or [Instagram Reels](https://www.instagram.com/reels/). Give the site time to load. Reopen or reload existing tabs after changing extension permissions. Tap **Watch brief** and accept **Open** if Safari asks. This is a real switch between two apps.
5. Press Home or tap **… → Finish later** after a few seconds. Tap Safari in the Dock and choose **Resume brief**. The player has pause and mute. There is no seek bar, next video or ordinary skip button in this flow.
6. Let the reel finish. **Stay in Castle** cancels the three-second countdown. Otherwise iOS opens the selected site's home URL. Try a reload, a second selected site and a site outside the list. All should be accessible. A new watch is due on the next local day in the saved window.

**Rehearsing twice** works best on two disposable simulators. Shut down the first after setup and before watching, then use Xcode's simulator controls or `xcrun simctl clone` to make a copy for rehearsal. Clone only fixtures you own. A clone can carry saved media, credentials and app preferences. Check the extension permission on the copy. Reopening Castle, changing hours or reinstalling over an existing app should preserve a completed day.

## How the morning works

- **Morning** runs from 5 AM until noon in local time. **All day** resets at local midnight. A **Custom** window must be at least 15 minutes within a single day. A saved rule stays active while you edit. Closing the sheet discards the draft.
- Castle stores an interrupted film ID and playback position. A later edition cannot silently replace the story mid-watch. During an active window, the featured **Watch** card on Portfolio and **Morning focus → Watch brief** both count for today. The **Reels** library keeps its normal viewing controls.
- Both entry points use the same local-day record. During a visit, a page gets a short-lived request to open the player. A new request must still match the active window and selection. Castle saves completion before releasing its own shields or starting the return countdown.
- The owner can turn off Focus, revoke access, close a tab or leave Castle. Playback failures have an emergency exit. This measures a completed playback, with no attempt to measure attention.
- The rule and bundled replay work without an online generator. A web page needs connectivity. For fresh market data follow [morning delivery](MORNING.md#get-a-fresh-personal-reel-each-morning). The render schedule and focus window are independent.

## Check a native app on hardware

Apple documents [Family Controls provisioning](https://developer.apple.com/documentation/xcode/configuring-family-controls) and the iOS 26.5 [openParentalControlsApp response](https://developer.apple.com/documentation/managedsettings/shieldactionresponse/openparentalcontrolsapp). The primary button requests a foreground handoff. iOS controls it. Expect a user tap. The Simulator build does not supply signed device entitlements.

1. For a development test use a team with the needed [iOS capabilities](https://developer.apple.com/help/account/reference/supported-capabilities-ios/). Set a unique `CASTLE_ID` in [Config.xcconfig](../ios/Config.xcconfig). Keep `CASTLE_FOCUS_MODE` at its default on hardware.
2. Select the same team for CastleFocus and its five extensions. The shared App Group is `group.<CASTLE_ID>.focus`. The app, CastleMonitor, CastleShield and CastleShieldAction require Family Controls. CastleSafari and CastleFocusShare need the shared group. Distribution also requires Apple's Family Controls distribution approval for the relevant targets.
3. Build to a trusted iPhone. Use **Morning focus → Choose apps**. Approve Screen Time access as the device owner, select one nonessential app, choose a window covering the test and save. Choose a fixed **Return to** app if desired. Screen Time keeps individual tokens private, so Castle does not infer a native return address from the tap.
4. Tap the selected icon. Look for the system shield, choose **Watch brief** and confirm the player appears. Leave at five seconds. Verify the app is still shielded and **Resume brief** continues the same film. Finish, reopen the app and check that it stays open. Check an unselected app at each step.
5. On another day repeat at the window boundaries and after a reboot. Verify **Turn off focus**, Screen Time revocation, expired selections, a missing film and a failed return. Record the OS, model and outcome. Treat a missing shield as a failed device check.

## Data boundaries

Safari passes only the selected host and a check command to [the native handler](../ios/Focus/SafariHandler.swift). Its overlay pauses page media while covering the site. Castle never needs a social login, a browsing history export, a return URL from the website or the original post's query parameters. The return uses a fixed home address. An installed app or the default browser may handle that address according to iOS settings.

[The shared record](../ios/Focus/FocusLedger.swift) holds opaque Screen Time selections, permitted site identifiers, brief requests and watch state in the App Group. App rules use one named Managed Settings store. A failed native check leaves the website available. Safari permissions and Screen Time authorization are independent. Shared reference clips use a separate, user-initiated [import path](../server/INSPIRE.md).
