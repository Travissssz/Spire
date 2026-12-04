# Bug log

Every bug gets a regression test before its fix. Each entry names the test so
anyone can check that the bug stays fixed.

## 1. Mixer didn't notice when an app paused

- **Found** 2026-12-02, during the Phase 2 hands-on test.
- **Symptom** The refresh button seemed to do nothing. Pausing a video left the row looking the same until something else caused a rescan.
- **Root cause** The mixer listened for apps starting and quitting and for output device changes, but not for each process's play state (`kAudioProcessPropertyIsRunningOutput`). The refresh button was the only way to pick up a pause, and it gave no visible feedback.
- **Fix** `AudioSystemObserver.watchPlayback(of:)` adds a play-state listener to every audio process and removes listeners for processes that have gone. The refresh button was removed because the list now updates itself.
- **Tests** `Tests/AudioCoreTests/WatchSetTests.swift` covers which listeners get added and removed. The Core Audio listener itself needs a real device, so it's checked by hand. Pause a video and the row shows "paused".

## 2. App crashed when the notch island changed size

- **Found** 2026-12-02, on the first hands-on try of the notch island (Phase 5, Step 1).
- **Symptom** Spire quit soon after launch or when the island was hovered or clicked.
- **Root cause** Crash reports showed an uncaught AppKit exception raised from `NSHostingView.updateAnimatedWindowSize` during a window layout pass. By default a hosting view resizes its window to fit the SwiftUI content. The island controller also sets the window frame while the shape animates, and the hosting view's resize landed in the middle of layout, which AppKit refuses.
- **Fix** `IslandController.makeHostingView` sets `sizingOptions` to empty, so only the controller sizes the island window.
- **Tests** `Tests/SpireAppTests/IslandPanelTests.swift` checks that the island's hosting view never sizes its window. The crash itself needs a real screen, so it's also checked by hand. Hover and click the island several times and the app stays running.

## 3. Opening the island took two clicks

- **Found** 2026-12-02, during the hands-on test of the notch island.
- **Symptom** Hover worked, but the closed island usually needed a second click to open.
- **Root cause** The island window is a non-activating panel that isn't key while closed. AppKit spends the first click on an inactive window making it key, unless the view accepts first mouse. `NSHostingView` doesn't by default, so SwiftUI's tap gesture only saw the second click.
- **Fix** `FirstClickHostingView` overrides `acceptsFirstMouse` to return true, and `IslandController.makeHostingView` uses it.
- **Tests** `Tests/SpireAppTests/IslandPanelTests.swift` checks the island's hosting view accepts the first click. Also checked by hand. One click on the closed island opens it.

## 4. A quick hover and click didn't open the island

- **Found** 2026-12-02, right after the fix for bug 3.
- **Symptom** Moving onto the island and clicking straight away often did nothing. Waiting a moment before clicking worked.
- **Root cause** Hovering starts a short grow animation that resizes the island. SwiftUI's tap gesture needs mouse-down and mouse-up on a view that holds still, so a click during the animation was cancelled.
- **Fix** `IslandPanel.sendEvent` passes every left mouse-down to `onMouseDown`. `IslandController` opens the closed island right there and swallows the click. The SwiftUI tap gesture was removed. Clicks on the open island still go to its content.
- **Tests** `Tests/SpireAppTests/IslandPanelTests.swift` checks a mouse-down reaches the panel's handler. Also checked by hand. Hover and click at once and the island opens.

## 5. The island jumped when switching tabs

- **Found** 2026-12-02, from a screen recording of the Step 2 test.
- **Symptom** Switching tabs to a taller one made the whole island, tab row included, jump up and partly off the top of the screen before sliding back down. Opening the island flashed in a similar way.
- **Root cause** Each height change resized the window and started the height animation in the same moment. SwiftUI picked up the window's new size inside the animation, so the size change itself was animated and the content was pushed upward. The old and new tab content also stacked for a moment during the switch, which made the measured height jump.
- **Fix** While open, the window stays at the largest size the island can reach (`NotchGeometry.windowFrame`), so a tab switch only animates the shape. A click in the empty part of that window counts as a click outside. After any window resize the controller runs a layout pass at once, so SwiftUI takes in the new size before an animation starts. Tab content now cross-fades in place in a `ZStack`.
- **Tests** `Tests/IslandTests/IslandTests.swift` checks that the open window's size doesn't depend on content height, and that the closed window still fits the shape. The animation itself is checked by hand from a screen recording.

## 6. A quick click on a tab didn't select it

- **Found** 2026-12-03, right after adding drag-to-reorder for the tabs.
- **Symptom** Clicking a tab did nothing and the island stayed on Keep Awake.
- **Root cause** The reorder used SwiftUI's long-press gesture followed by a drag, given priority over the tab's tap. The long press reports "pressed" as soon as the button goes down, so the tab lifted at once. As the priority gesture it also blocked the tap, and a release before the hold time never ended the sequence, so nothing selected the tab.
- **Fix** Each tab now has one drag gesture. `PressToDrag` in the `Island` module decides what a press was. Released before 0.25 seconds and without moving more than 6 points, it's a tap and selects the tab. Held longer, or moved further, it's a drag. A short timer lifts the tab when it's held still.
- **Tests** `Tests/IslandTests/PressToDragTests.swift` covers a quick click, a hold, a hold then move, an early move, and a timer that fires after release. Also checked by hand. A quick click selects the tab.

## 7. The Claude star appeared late after a new prompt

- **Found** 2026-12-03, after the star became the only sign of a working session.
- **Symptom** The star showed up a noticeable moment after Claude started working.
- **Root cause** Measured by logging when each transcript line lands. Claude Code writes prompt and tool lines within about 0.1 seconds, so the delay was in Spire. The tracker's file watcher batched changes for 1 second before refreshing, then the island's opening animation added about 0.35 seconds.
- **Fix** The watcher now batches for 0.2 seconds (`ClaudeTracker.watchLatency`).
- **Tests** `watcherRefreshesQuickly` in `Tests/ClaudeTrackerTests/ReaderAndRegistryTests.swift` keeps the window at 0.25 seconds or less. Also checked by hand.

## 8. A dragged tab didn't follow the pointer and the others jumped

- **Found** 2026-12-03, from a screen recording of reordering the tabs.
- **Symptom** The dragged tab lagged up to about 100 points behind the pointer, sometimes covered a neighbour, and the other tabs jumped instead of sliding.
- **Root cause** Two faults. The drag distance was measured in the tab's own space, which moves every time the tab is offset or reordered, so each reading started from a moving point. And `TabReorder.settle` kept reading neighbour widths in the old order after a swap, so with the wide selected tab it could measure the dragged tab as its own neighbour and swap straight back.
- **Fix** The drag is measured in screen space. `TabDrag` in the `Island` module keeps the tab under the pointer and owns the order during a drag. `settle` swaps the widths along with the tab.
- **Tests** `tabStaysUnderThePointer` in `Tests/IslandTests/TabDragTests.swift` drags a tab across the strip and back, checking it's under the pointer at every step. `doesNotSwapBackAfterPassingAWideTab` in `TabReorderTests.swift` covers the width fault.

## 9. The Claude star only appeared after hovering the notch

- **Found** 2026-12-03, by Travis.
- **Symptom** When a Claude Code session started working, the star beside the notch stayed hidden until the pointer moved over the notch.
- **Root cause** Measured by logging the window frame and the shape the view drew. The closed island's shape grew to make room for the star, but the window around it stayed notch-sized, so the star was drawn outside the window and clipped. `changePhase` sized the window from the side widths before the change, because the closure that sets the new widths hadn't run yet. A hover resized the window again with the new widths, which is why the star then showed.
- **Fix** The window size now comes from `NotchGeometry.windowPlan`, which takes the side widths being moved to. `changePhase` must be given them.
- **Tests** `widerSidesGrowTheWindowRightAway` in `Tests/IslandTests/WindowPlanTests.swift`, plus two more for shrinking and opening. Checked in the real app by logging the window frame as the star appeared.

## 10. A Claude Code session could stay "working" for good

- **Found** 2026-12-03, by a code review. Checked against 41 local transcripts.
- **Symptom** The Claude star stayed on, and Keep Awake in "While Claude Code works" mode kept the Mac awake, after Claude had stopped.
- **Root cause** There were three gaps. A session that crashed or was killed changed no file, so the file watcher never refreshed the tracker and the dead session stayed listed. Only `end_turn` ended a task, but an API error ends with `stop_sequence` on a `<synthetic>` message. And the summary a manual `/compact` writes is a plain user message, so it counted as a new prompt that no reply ever answered.
- **Fix** The tracker also refreshes every 10 seconds (`ClaudeTracker.pollInterval`). Any stop except `tool_use` and `pause_turn` ends the task. Claude Code sometimes carries on after an API error with a fallback model, so a `tool_use` straight after an early stop reopens the task from the original prompt. Lines with `isCompactSummary` are skipped, which also keeps the task start through an auto-compact. An interrupt is now checked before a tool result in the same message, though that pairing never showed up in real transcripts.
- **Tests** `deadSessionDropsOutOnRefresh` and `pollsOftenEnoughToDropDeadSessions` in `Tests/ClaudeTrackerTests/ReaderAndRegistryTests.swift`. In `TranscriptStatsTests.swift` there's `apiErrorEndsTheTask`, `workAfterAnApiErrorReopensTheTask`, `compactSummaryDoesNotStartATask`, `autoCompactKeepsTheTaskStart` and four more.

## 11. The clipboard cycle could paste the wrong item

- **Found** 2026-12-03, by a code review.
- **Symptom** If something was copied while Ctrl+Option+V was held, releasing the keys pasted a different item from the one highlighted.
- **Root cause** The highlight was an index into the history. The clipboard is still watched during a cycle, and a new copy goes in at the top, so every item moved down one place and the index pointed at its neighbour.
- **Fix** `CycleSelection` holds the highlighted item's ID and works out its place in the list when needed. If the item drops off the end of the history, nothing is pasted.
- **Tests** `newCopyMidCycleKeepsTheHighlightedItem`, `stepsWrapByItem` and `highlightedItemThatDroppedOffPastesNothing` in `Tests/ClipboardTests/ClipHistoryTests.swift`.

## 12. Two pastes close together got mixed up

- **Found** 2026-12-03, by a code review.
- **Symptom** Clicking a tile while a multi-paste was running could paste the tile twice and skip part of the multi-paste.
- **Root cause** Each paste ran as its own task, writing to the clipboard and pressing Cmd+V with waits in between. Two at once took turns at each wait, so one could replace the clipboard just before the other pressed Cmd+V.
- **Fix** `PasteQueue` runs pastes one at a time in the order they start. A paste started during another waits for it to finish.
- **Tests** `Tests/ClipboardTests/PasteQueueTests.swift` checks that a second job waits for the first and that jobs run in order. The Cmd+V part needs Accessibility and a real app, so it's checked by hand.

## 13. The 1 hour and 3 hours pills never showed as selected

- **Found** 2026-12-03, by a code review.
- **Symptom** After tapping 1 hour or 3 hours, the headline counted down but no pill on the Keep Awake card looked selected.
- **Root cause** Both pills were given `selected: false`. The controller only kept the end time, so the card couldn't tell which duration had been picked.
- **Fix** `KeepAwakeController.timedDuration` keeps the duration picked. It's cleared when the mode changes or the timer runs out. The pills compare it with `KeepAwakeController.oneHour` and `threeHours`.
- **Tests** `remembersTheChosenDurationUntilTheModeChanges` and `forgetsTheDurationWhenTheTimerRunsOut` in `Tests/KeepAwakeTests/KeepAwakeTests.swift`.

## 14. The status line showed 0% on Macs set to a comma decimal

- **Found** 2026-12-03, by a code review. Reproduced with `LC_ALL=de_DE.UTF-8`.
- **Symptom** With a region such as Germany, the terminal status line read "5h 0%" whatever the real usage was.
- **Root cause** The script rounds with `printf '%.0f%%'`, which reads numbers in the current locale. Claude Code sends "23.5", which a comma-decimal locale rejects as an invalid number. A one-off `LC_ALL=C` in front of the shell's own `printf` makes no difference, because the builtin doesn't read the locale again.
- **Fix** The script calls `/usr/bin/printf` with `LC_ALL=C`. Spire rewrites the installed script when its text changes, so the fix reaches existing installs at the next launch.
- **Tests** `printsPercentagesUnderACommaDecimalLocale` in `Tests/ClaudeTrackerTests/RateLimitsTests.swift` runs the script under a German locale.

## 15. Activity days drifted after a time zone change

- **Found** 2026-12-03, by a code review.
- **Symptom** After travelling, usage from near midnight could sit on the wrong day in the activity grid, which could break or stretch the streak.
- **Root cause** The usage cache stores daily totals worked out in the time zone of the scan. Files that hadn't changed were never read again, so old days stayed in the old zone while new files used the new one.
- **Fix** The cache records its time zone. When it differs from the current one, every transcript that still exists is read again. Transcripts Claude Code has already deleted can't be re-read, so their days stay as they were.
- **Tests** `rescansFilesWhenTheTimeZoneChanges` in `Tests/ClaudeTrackerTests/ActivityHistoryTests.swift`.

## 16. Without a notch screen the clipboard shortcut opened a hidden island

- **Found** 2026-12-03, by a code review.
- **Symptom** With the lid closed on an external display, Ctrl+Option+V showed nothing, but Spire treated the island as open and watched every click until the next one.
- **Root cause** The island's window is hidden when no screen has a notch, but `IslandState` didn't know that. The shortcut still moved it to open, and opening starts the click monitors.
- **Fix** `IslandState.hasNotchScreen` is kept up to date by `IslandController`. While it's false the island can't open, and setting it to false closes an open one. The cycle itself still works without the list, so a quick Ctrl+Option+V still pastes the previous item.
- **Tests** `cannotOpenWithoutANotchScreen` and `losingTheScreenClosesTheIsland` in `Tests/IslandTests/IslandTests.swift`.

## 17. Restore all didn't stay restored

- **Found** 2026-12-04, by Travis. The purple audio capture pill went away after Restore all, and the code showed it would come back.
- **Symptom** After Restore all, an app's custom volume or balance came back, along with the macOS capture indicator, the next time the app played sound or the output device changed.
- **Root cause** The button called `AppMixer.stopAll()`, which stops the taps but keeps the saved settings. The next refresh saw the settings and started the taps again.
- **Fix** The button now calls `AppMixer.restoreAll()`, which clears every saved setting through `SettingsStore.removeAll()` and then brings the taps in line. Quitting still uses `stopAll()`, so settings survive a relaunch.
- **Tests** `removeAllClearsEverySavedAppAcrossARelaunch` in `Tests/MixerTests/SettingsStoreTests.swift`. `resetToUnchangedStopsTap` in `SessionPlannerTests` already covers taps stopping once settings are empty. The live taps need real audio, so that part is checked by hand.
