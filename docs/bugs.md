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
- **Symptom** MyTab quit soon after launch or when the island was hovered or clicked.
- **Root cause** Crash reports showed an uncaught AppKit exception raised from `NSHostingView.updateAnimatedWindowSize` during a window layout pass. By default a hosting view resizes its window to fit the SwiftUI content. The island controller also sets the window frame while the shape animates, and the hosting view's resize landed in the middle of layout, which AppKit refuses.
- **Fix** `IslandController.makeHostingView` sets `sizingOptions` to empty, so only the controller sizes the island window.
- **Tests** `Tests/MyTabAppTests/IslandPanelTests.swift` checks that the island's hosting view never sizes its window. The crash itself needs a real screen, so it's also checked by hand. Hover and click the island several times and the app stays running.

## 3. Opening the island took two clicks

- **Found** 2026-12-02, during the hands-on test of the notch island.
- **Symptom** Hover worked, but the closed island usually needed a second click to open.
- **Root cause** The island window is a non-activating panel that isn't key while closed. AppKit spends the first click on an inactive window making it key, unless the view accepts first mouse. `NSHostingView` doesn't by default, so SwiftUI's tap gesture only saw the second click.
- **Fix** `FirstClickHostingView` overrides `acceptsFirstMouse` to return true, and `IslandController.makeHostingView` uses it.
- **Tests** `Tests/MyTabAppTests/IslandPanelTests.swift` checks the island's hosting view accepts the first click. Also checked by hand. One click on the closed island opens it.

## 4. A quick hover and click didn't open the island

- **Found** 2026-12-02, right after the fix for bug 3.
- **Symptom** Moving onto the island and clicking straight away often did nothing. Waiting a moment before clicking worked.
- **Root cause** Hovering starts a short grow animation that resizes the island. SwiftUI's tap gesture needs mouse-down and mouse-up on a view that holds still, so a click during the animation was cancelled.
- **Fix** `IslandPanel.sendEvent` passes every left mouse-down to `onMouseDown`. `IslandController` opens the closed island right there and swallows the click. The SwiftUI tap gesture was removed. Clicks on the open island still go to its content.
- **Tests** `Tests/MyTabAppTests/IslandPanelTests.swift` checks a mouse-down reaches the panel's handler. Also checked by hand. Hover and click at once and the island opens.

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
- **Root cause** Measured by logging when each transcript line lands. Claude Code writes prompt and tool lines within about 0.1 seconds, so the delay was in MyTab. The tracker's file watcher batched changes for 1 second before refreshing, then the island's opening animation added about 0.35 seconds.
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
