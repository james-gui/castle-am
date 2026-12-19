# Castle AM walkthrough

Open [Watch.html](Watch.html) from the extracted source. Choose **Safari switch**, **Portfolio** or **Reel only**, then press **Play** or select a chapter. The player runs offline. The optional links to Hacker News and Amazon’s earnings release need internet access.

## Watch Safari pause and reopen a site

[Watch the 62-second switch](Safari-to-Castle.mp4?raw=true) · [Download the timed scene notes](Safari-to-Castle.srt)

| Time | What to watch |
| --- | --- |
| 0:00 | Open Safari. Castle’s extension pauses Hacker News. |
| 0:05 | Tap **Watch brief** and confirm **Open** in Safari. |
| 0:13 | Choose **Finish later** while the portfolio reel is playing. |
| 0:19 | Reopen Hacker News. The site still asks for the brief. |
| 0:21 | Tap **Resume brief** and confirm the switch again. |
| 0:24 | The same reel resumes 5.36 seconds into the story. |
| 0:54 | The reel ends and a three-second countdown starts. |
| 0:57 | Castle returns to Safari automatically. |
| 0:59 | Reload Hacker News. The site stays open. |

The film joins two real iOS Simulator recordings at **Resume brief**. The edit restores the original reel narration. The portfolio uses eight simulated positions and historical prices from October 31, 2025.

**Native app limits remain unverified on an iPhone.** Apple’s Screen Time prompt accepted authorization on the simulator. The picker showed categories but no individual apps. With all 13 categories selected and the rule active all day, Files, Safari, Photos and Calendar still opened without a shield. The recording demonstrates the separate Safari extension.

## Repeat the switch on a Mac

Use Xcode and an iPhone simulator running iOS 26.5 or later. The standalone preview includes the narrated replay and needs no market data credentials. The live website needs a network connection.

1. In the source folder open **Preview Focus.command**. On the Portfolio screen, tap the sunrise to open **Morning focus**.
2. Select **Safari sites → Hacker News**. Choose **All day** to test outside the morning window. Leave **Return automatically** on and tap **Start focus** or **Save changes**.
3. On the simulated iPhone, open **Settings → Apps → Safari → Extensions → Castle AM**. Turn on the extension and allow access to `news.ycombinator.com`.
4. In Safari visit [Hacker News](https://news.ycombinator.com/). Tap **Watch brief** and confirm **Open**. While the reel plays, tap **… → Finish later**.
5. Return to the site, tap **Resume brief** and confirm **Open**. Finish the reel and let the countdown run. Reload the page to verify it stays accessible.
6. In **Morning focus**, tap **Turn off focus** when you’re done testing. Completion lasts for the local day. If today’s brief is already complete, use the recording for a repeat demonstration.

The review page lets you jump between scenes. The in-app morning player has no forward controls. You can leave early, close the website or turn off focus at any time.

## Check a native app on a physical iPhone

Use iOS 26.5 or later. The **CastleFocus** target and its extensions need signing with the required Family Controls and App Group capabilities. Open **Morning focus → Choose apps**, grant Screen Time access, choose one nonessential app and set a window that includes the current time. Start focus and tap that app’s Home Screen icon.

The expected Screen Time shield has a **Watch brief** button. Tapping the button asks iOS to open Castle through `openParentalControlsApp`. Check that leaving early keeps the shield in place, **Resume brief** restores playback and finishing releases the selected app. Turn off focus afterward.

## Explore the portfolio and reel styles

[Watch the 90-second portfolio walkthrough](Castle-AM-demo.mp4?raw=true) · [English captions](Castle-AM-demo.srt) · [Play the 35-second Amazon reel](../ios/Reels/morning/film.mp4?raw=true)

This earlier iPhone 14 Simulator recording combines presenter narration with audio from the exported reels. It shortens setup and rendering waits. The reminder near the end is optional.

| Time | What to watch |
| --- | --- |
| 0:00 | Explore the portfolio and daily contributions. |
| 0:12 | Watch the full Amazon replay. |
| 0:46 | Check the transcript and earnings release. |
| 0:53 | Import a clip from Photos and choose a shorter cut. |
| 1:09 | See the first nine seconds of the personalized reel. |
| 1:18 | Open the brief from a test reminder. |
| 1:22 | Try the recall test. |

Amazon added $512.64. Tesla added $197.52. The other six holdings lost $269.27 together. The portfolio gained $440.89 and closed at $44,278.65. Tap the daily gain on Portfolio to inspect each holding, or open **Details → Sources** in the reel to check Amazon’s filing.

### Try a reference clip

1. Drag [Pulse](assets/Pulse.mp4), an original seven-second motion study, onto the simulator to add it to Photos.
2. In the standalone preview, open **Reels → Morning style → Add a reference**. Choose the clip in Photos or Files. Alternatively, open the clip in Photos, tap **Share → Castle AM → Save to inbox**, then open Castle.
3. Review the measured palette, movement and pace. Tap **Use in my mix** for an in-app import. Relaunch Castle to check the reference persists. **Play sample** plays a built-in example of the nearest style.
4. To render a new video, launch **Run Focus.command** to pair the simulator with the Mac renderer. Go to **Reels → New reel**, add or select the reference, choose **Quick** under **Voice & length** and tap **Create reel**. Keep the companion running while the Mac renders.
5. For scheduled renders in the standalone app, connect a private daily folder in **Morning style** and tap **Save for mornings**. Castle writes the style, narrator, music and length to `MorningStyle.json`. Reference videos and links stay out of that file.

In the recorded example, Pulse suggested Ticker tape at 0.95× with a mint accent and fades. A Quick render with Heart lasted 25.32 seconds. It grouped seven holdings into a $71.75 loss and kept the same closing balance. Sampling and timing can vary.

<img src="assets/reference.png" width="245" alt="Pulse selected in the New reel sheet"> <img src="assets/remix.png" width="245" alt="The resulting Ticker tape reel explaining Amazon’s contribution">

## Prepare a reviewer copy

From the source root, run `python3 -m tools.walkthrough ~/Desktop/Castle-AM-Walkthrough.zip` with a new filename. Extract the archive and open **Castle AM/Start Here.html**. Keep the extracted folder intact.

The ten files include the viewer with design notes, the two historical walkthroughs and their timed text, the original Amazon reel, three screenshots and the data license. The package excludes personal exports, API credentials and user reference clips. The [study plan](EVALUATION.md) describes the proposed recall test.
