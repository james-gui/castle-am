# Morning setup and delivery

The [Morning focus guide](FOCUS.md) covers the Safari extension, the Screen Time implementation and the hardware checks. [Watch the Instagram web demo](Instagram-in-Safari.mp4?raw=true) for the actual iPhone Simulator switch. The current **CastleFocus** scheme does not use a shortcut or automation.

## Try it on the Mac first

1. Open [Preview Focus.command](../Preview%20Focus.command) for the historical replay, or [Run Focus.command](../Run%20Focus.command) to make a new film. Use an iOS 26.5 or later Simulator.
2. Tap the sunrise on Portfolio. Choose **Safari sites** and select Hacker News or Instagram. Try **All day** for a demo and tap **Start focus**. In the simulated iPhone’s **Settings → Apps → Safari → Extensions**, enable Castle AM and allow only the site you chose.
3. Visit the site in Safari. Tap **Watch brief** and confirm the system prompt. Leave after a few seconds. Opening Safari again should offer to resume. After completion the site opens for the rest of the day. Reload to verify.

## What counts as finished

- The Focus player saves progress when you pause, leave through Home or choose **Finish later**. Return through a selected site or the in-app resume card. A voluntary in-app watch stays in Castle.
- A completed film releases the current day before Castle attempts a return. **Stay in Castle** cancels the three-second countdown. Turn off **Return automatically** for manual control. VoiceOver uses a manual return.
- There is no fast-forward or routine skip. A failed delivery or decoder offers a way out. The owner can disable the rule. A new local day starts a new watch in the saved time window.

## Get a fresh personal reel each morning

The Mac makes the movie. The iPhone reads the finished movie and matching market snapshot in a single `.castlebrief` file. API keys stay on the Mac. A reminder is optional.

1. **Prepare the Mac.** Follow [Create a new reel](../ios/RUN.md#create-a-new-reel) and open [Run Focus.command](../Run%20Focus.command). On the paired simulator use **Settings → Market data → Refresh prices & news** and choose **Latest close**. Check the date before recording a demo. The share counts are simulated.
2. **Choose a delivery folder.** Create an empty, private folder in iCloud Drive or another Files provider you control. Run [Share iPhone Briefs.command](../Share%20iPhone%20Briefs.command), type `CHOOSE`, pick that folder and confirm with `SHARE`. Do this before making the next personal reel. Use the dedicated folder only for Castle.
3. **Make one now.** In the paired simulator choose **Reels → New reel → Create reel**. Wait until it finishes. The Mac publishes `Latest.castlebrief` for a verified personal close. Replay renders leave this file alone.
4. **Connect the phone.** In the standalone app use **Settings → Daily folder → Choose folder** and select that same folder in Files. Check the saved close date and play a few seconds. When available, use **Keep Downloaded** in Files. A folder under **On My iPhone** does not sync to your Mac.
5. **Prepare before wake-up.** In the paired simulator open **Settings → Morning brief**, turn on **Prepare on Mac**, leave **Daily reminder** off for quiet delivery, select a time before your usual first scroll, then **Save schedule**. For a 7 AM wake-up, choose 6:45 AM. Castle starts at 6:35 AM, leaving time for rendering and sync. Keep the Mac awake with the companion running. Check for a pending-sync warning after saving.
6. **Check and stop.** Rerun the sharing launcher to see its status. Type `DISABLE` to stop future writes. Turn off **Prepare on Mac** and save to stop scheduled generation. **Disconnect folder** on the phone stops its reads. These controls are independent. Existing copies remain until you remove them.

A fresh watch allows three seconds for Files to respond. A slow provider leaves the last valid close playable with its date and a warning. Use **Check for updates** for a longer read. A newer edition cannot overwrite the position in an unfinished reel. If there is no first delivery, Castle shows a repair screen. The Mac cannot wake itself or guarantee that the provider has synced.

**Keep this folder private.** A brief includes the film, portfolio figures, holdings, reporting and cover. It has no separate file-level encryption. Anyone with access to the folder may read it. Use the licensed historical replay for a demo you plan to share.

### Prefer a one-time transfer

Make a personal reel, then run [Prepare iPhone Brief.command](../Prepare%20iPhone%20Brief.command). It creates a new dated file in Downloads and refuses to overwrite an existing export. Use [Finder file sharing](https://support.apple.com/en-us/119585) to copy the file to Castle AM or save it privately in Files. Choose **Settings → Import brief**. A USB transfer works without a cloud provider.

### Personalize the animation

On the standalone phone, open **Reels → Morning style → Add a reference**. Attach a permitted local clip to measure its motion, color and timing. A YouTube Short, Instagram Reel or TikTok link can be paired with a local clip or a manually chosen look. Tap **Use in my mix**, choose voice and length, then **Save for mornings** with a connected daily folder.

Only the style settings, narration choice, duration preset and music choice go into `MorningStyle.json`. The next scheduled personal render reads that file. It contains no video, link, account data or key. **Use Mac settings** restores the Mac choices for future mornings. The standalone phone never downloads a third-party video to analyze it. Optional [Gemini link analysis](../server/INSPIRE.md) for public YouTube videos runs through the paired build and needs available provider credit.

## Earlier iOS 17 builds

<details>
<summary>Show the original CastleAMPhone instructions and Shortcuts experiment</summary>

These instructions apply only to **CastleAM** and **CastleAMPhone**. The Personal Team build supports file import. It has no Safari, Screen Time or share extension.

[Watch the 59-second iPhone 14 Simulator demo](Before-the-scroll.mp4?raw=true) · [English captions](Before-the-scroll.srt) · [What was tested](TESTING.md)

Choose the apps you tend to open in the morning. When you open one, Apple Shortcuts checks whether you still have a brief to finish. Castle plays one narrated reel with the date, the portfolio change and the holdings that mattered most. Finish it and the check stays quiet for the rest of your local day.

<img src="assets/morning-switch.png" width="232" alt="Five to noon, Instagram selected, skipping off"> <img src="assets/morning-playing.png" width="232" alt="Amazon cloud revenue in the linear player, with 21 seconds left"> <img src="assets/morning-resume.png" width="232" alt="Portfolio card offering to resume with 28 seconds left">

**The switch is voluntary.** iOS still lets you leave, turn off the trigger or pause Castle. The app records playback progress and has no way to verify attention. It never needs an Instagram password, feed access or a list of installed apps.

### Try it on the Mac first

1. Open [Preview Castle.command](../Preview%20Castle.command) with Xcode installed. On a fresh simulator the brief is a 35-second historical Amazon replay. If you see a different close, choose **Portfolio → date → Amazon earnings**.
2. Tap the **sunrise** on Portfolio or open **Settings → Morning redirect**. **Preview reel** is repeatable. It leaves the real watch state alone.
3. To try the actual watch check, enable **Watch before scrolling**. Choose **All day** for a demo outside the morning window. Set **Return to → Shortcuts** and keep **Allow skipping** off.
4. Open **Set up in Shortcuts → Open Shortcuts**. In Shortcuts, create a regular shortcut with the single Castle AM action **Check morning brief**. Leave **App name** blank and **Open When Run** on if shown. Tap the play button.
5. Partway through, tap **… → Finish later**. Note the remaining time on Portfolio. Run the same check again. Finish the reel, let the three-second countdown end, then run the check a third time. It should stay in Shortcuts.

This is the manual test shown in the recording. A completed day stays complete even if you change the time window. Use Preview for another walkthrough, or a fresh simulator to test a first launch. [Simulator selection](../ios/RUN.md#choose-a-simulator-or-run-from-terminal)

### Put it on your own iPhone

Use the **CastleAMPhone** scheme. It works with a free Apple Account and requires neither a share extension nor an App Group. It plays the bundled replays and can receive personal briefs from Files. The target supports iOS 17 or later. Use Xcode with device support for the iOS version on your phone.

1. Connect and unlock the iPhone, trust your Mac and let Xcode pair with it. Add your Apple Account to Xcode under **Settings → Accounts**. Enable [Developer Mode](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device) under **Settings → Privacy & Security** on the phone if requested. Follow the restart and confirmation prompts.
2. Open [ios/CastleAM.xcodeproj](../ios/CastleAM.xcodeproj) with the repository intact. In [Config.xcconfig](../ios/Config.xcconfig), set `CASTLE_ID` to a unique reverse-domain identifier for your account. Xcode adds `.phone` to that base automatically.
3. Select the **CastleAMPhone** target. In **Signing & Capabilities**, choose automatic signing and your **Personal Team**. Select the **CastleAMPhone** scheme and the connected iPhone, then run with **⌘R**. If the device reports an untrusted developer, confirm your own signing identity under **Settings → General → VPN & Device Management**.
4. Open Castle once. Confirm the replay plays. For personal data, import a brief or connect the daily folder below. Install only one Castle scheme on this device to keep the Shortcuts actions unambiguous.

Apple’s [Personal Team provisions](https://developer.apple.com/help/account/basics/about-your-developer-account/) expire after seven days. Run the same target again using the same team and ID to refresh the install. This path does not require TestFlight.

### Connect Instagram or several apps

This one-time step happens on the iPhone. App choices live in Apple Shortcuts. Castle cannot make those selections for you.

1. In Castle, enable **Morning redirect → Watch before scrolling**. The default **Morning** window runs from 5 AM up to noon in local time. Use **Custom** for your actual routine. For one app set **Return to → Instagram** or your chosen destination.
2. In **Apple Shortcuts → Automation → +**, choose **App**. Select Instagram, YouTube, TikTok or other apps you want to interrupt. Leave Castle AM off the list. Choose **Is Opened**, **Run Immediately**, then **Next**. Apple’s [app trigger](https://support.apple.com/guide/shortcuts/setting-triggers-apde31e9638b/9.0/ios/26) also fires when you switch back to a selected app.
3. Create a blank action sequence. Add **Castle AM → Check morning brief**. Keep **Open When Run** on if the action exposes it. For one app, leave **App name** blank. Save. Avoid adding a separate **Open App** action because that would open Castle on every check. **Play daily brief** is the separate on-demand player.
4. For several apps on [iOS 18.2 or later](https://support.apple.com/en-us/121131), put **Get Current App** first. In the Castle action, set **App name** to the **Current App** variable and select its **Name** property. This lets the return button follow the app you actually opened. Earlier iOS versions may ask to continue in the foreground. Use a fixed destination or **App switcher** there.
5. Try opening one selected app, leave the reel, then open another selected app. The original watch should resume. Finish and check that the return does not send you back into Castle. Confirm any first-run prompts you want to allow. Apple documents [how to disable a personal trigger](https://support.apple.com/guide/shortcuts/enable-or-disable-a-personal-automation-apd602971e63/9.0/ios/26).

The check can run for any app you select. Direct return uses known routes for Instagram, TikTok, YouTube, Reddit, X, Maps and Shortcuts. An unknown name uses the app switcher. If a destination is unavailable, Castle offers a manual return. A return may reopen the destination’s home view. The position of a third-party feed is outside Castle’s control.

### What counts as finished

- **Watching** uses a single film with captions, mute, pause and a read-only progress bar. There is no scrubber, next story or chapter jump. If audio is interrupted or headphones disconnect, tap Play to resume.
- **Leaving** saves the same film, playback position and mute choice. **Finish later** opens Portfolio. Opening a selected app again during the window brings the reel back. The Portfolio and Reels cards can also resume it deliberately. Finishing from inside Castle keeps you there.
- **Finishing** saves the day before opening a return link. **Stay in Castle** cancels the three-second switch. Turn off **Return automatically** to wait for a tap. VoiceOver users get a manual return.
- **Allow skipping** defaults to off. If enabled, **… → Skip today** requires a five-second wait. An unavailable or unplayable reel always has a way out. **Retry** and **Choose daily folder** preserve an unfinished watch.
- **Missed launch** can happen if iOS cancels a switch. Check **Open When Run**, then use **Watch today’s reel** or **Continue morning reel** under Morning redirect. A later app open can retry after two minutes. The next local date gets a new check.

</details>
