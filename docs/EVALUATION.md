# Does video help people understand a portfolio update?

**No participant results are bundled.** This pilot tests whether someone remembers a holding’s dollar impact, a fact from an earnings report and the account’s overall result.

## Try it

Open **Settings → About → Test the format**. Leave **Include in group totals** off for practice. Turn on sound. After you start, a coin flip assigns video or headlines. You can move on to the questions at any time. The film advances automatically at the end.

For a group, clear previous totals and recruit people who haven’t seen the replay, portfolio screen or answers. Hand each person the welcome screen in private. Explain the shared totals before they decide whether to opt in. Tap **New participant** after each result. If someone leaves early, reopen the test for the next person. Never reroll an assignment or count a repeat.

**View group totals** shows counts and averages on this device. Anyone using it can see them. A very small group may reveal one person’s result. The test keeps running sums in memory with no names, identifiers or network requests. Closing the sheet discards individual answers. Clearing the totals or ending the app process erases the group counts.

## What stays the same

The [35-second film](../ios/Reels/morning/film.mp4) and [headlines](../ios/App/Comparison.swift) use eight simulated holdings at the October 31, 2025 close. The headlines follow the spoken facts in order with the same dollar rounding. The film adds narration, animation, captions and detailed figures. Both groups see the same questions and four choices per question, shuffled independently. The update disappears before the questions. Feedback follows the last answer.

| Recall check | Basis in the [replay](../server/replay.json) and [transcript](../ios/Reels/morning/episode.json) |
| --- | --- |
| Amazon’s dollar contribution | A gain of $21.36 on each of 24 shares added $512.64, about $513. |
| Amazon’s earnings | Cloud services contributed about 66% of operating profit and 18% of sales. The disclosure alone cannot establish why the stock moved. |
| Portfolio outcome | Amazon added $512.64 and Tesla added $197.52. The other six lost $269.27 together. The portfolio gained $440.89, about $441. |

## Read the comparison

**Primary measure** — What fraction of everyone assigned got all three right? The app shows the video rate minus the headline rate in percentage points. Early exits and failed playback remain in the denominator.

| Display | Calculation by format |
| --- | --- |
| Started | Number assigned after opting in |
| Finished | People who submitted all three answers divided by starts |
| All correct | People who got all three right divided by starts |
| Accuracy | Correct answers among finishers divided by three times the number of finishers |
| Brief time | Mean active seconds from start until questions open, among finishers |
| Total time | Mean active seconds from start through final submission, among finishers |

A dash means the denominator is zero. The clock includes startup, excludes pauses and stops when the app goes inactive. Audio interruptions pause playback until the person resumes. If audio cannot start, they can retry or leave. A failed film can restart with the same assignment.

Time on screen cannot verify attention. People can skim or guess. Read accuracy alongside completion because the two groups of finishers may differ. This compares the whole experience, including pacing. One replay and immediate multiple choice tell us little about lasting understanding.

## Before choosing a default

1. **Set a decision rule.** Agree on the smallest useful recall gain and acceptable costs in time and completion. Use baseline recall and that minimum gain to plan the sample size. Fix the analysis and stopping point in advance.
2. **Recruit fresh participants.** Randomly assign each person once. Balance investing experience, typical portfolio size and market day across groups. Sample both gains and losses. Match facts, invitation, screen and delivery time. Check sound and accessibility before assignment. Hide previous results.
3. **Test understanding.** Ask people to explain the net change and distinguish an earnings disclosure from a proven cause. Have reviewers score explanations against a fixed rubric without seeing the assigned format. For next-morning recall, use a separate group without immediate feedback or replay.
4. **Measure voluntary use over a week.** Compare opens, skips, opt-outs and time cost. Test reminders separately. Report counts, absolute differences, uncertainty and missing responses. Keep headlines available if the benefit is unclear or costs exceed the agreed limits.

Those follow-ups require a separate, consented study. The local pilot does not track people across sessions.

## Verify offline

From the repository root on macOS 14 or newer with Xcode installed, run

```sh
cat ios/App/Comparison.swift tests/comparison/main.swift | xcrun swift -swift-version 5 -
```

The checks use the bundled script and synthetic inputs to verify matched figures, consent, answer keys, timing, partial attempts, scoring and totals. They leave no participant data in the app.
