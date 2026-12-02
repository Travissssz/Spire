# Bug log

Every bug gets a regression test before its fix. Each entry names the test so
anyone can check that the bug stays fixed.

## 1. Mixer didn't notice when an app paused

- **Found** 2026-12-02, during the Phase 2 hands-on test.
- **Symptom** The refresh button seemed to do nothing. Pausing a video left the row looking the same until something else caused a rescan.
- **Root cause** The mixer listened for apps starting and quitting and for output device changes, but not for each process's play state (`kAudioProcessPropertyIsRunningOutput`). The refresh button was the only way to pick up a pause, and it gave no visible feedback.
- **Fix** `AudioSystemObserver.watchPlayback(of:)` adds a play-state listener to every audio process and removes listeners for processes that have gone. The refresh button was removed because the list now updates itself.
- **Tests** `Tests/AudioCoreTests/WatchSetTests.swift` covers which listeners get added and removed. The Core Audio listener itself needs a real device, so it's checked by hand. Pause a video and the row shows "paused".
