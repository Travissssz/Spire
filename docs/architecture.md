# Architecture

Spire is a macOS menu bar and notch app built as one Swift package. All logic lives in library modules so it can be tested with `swift test`. The app target only wires modules to SwiftUI views.

## Modules

| Module | What it does | Tested by |
|---|---|---|
| `Mixer` | Pure audio maths. Volume and balance to channel gains, the realtime gain processor, saved settings, and the planner that decides which apps need a tap. | `MixerTests` |
| `AudioCore` | Core Audio wrappers. Lists audio processes, works out which app owns each one, runs process taps and listens for audio system changes. | `AudioCoreTests` (pure parts), manual checks for real audio |
| `ClaudeTracker` | Finds running Claude Code sessions and reads their transcripts for tokens, context use and activity. | `ClaudeTrackerTests` |
| `KeepAwake` | Holds an IOKit power assertion on demand, for a set time, or while Claude Code is working. | `KeepAwakeTests` |
| `Island` | Geometry and open or closed state for the notch island. Pure, no AppKit. | `IslandTests` |
| `Clipboard` | Clipboard history (last 10 copies), global shortcuts and paste. Ported from ClipStack. | `ClipboardTests`, manual |
| `SpireApp` | Menu bar and notch UI. `AppModel` owns the features and links Claude Code activity to Keep Awake. `IslandController` connects the island state to a real window. No other logic. | `SpireAppTests` (window setup), manual |
| `spire-debug` | Terminal tool for developers. `swift run spire-debug claude` prints what the tracker sees. | Manual |

## How the mixer works

1. `AudioProcessList` asks Core Audio for every process with audio.
2. `AppResolver` maps each process to the app that owns it. Chrome and Teams play audio from helper processes, and Safari plays from a shared WebKit process. It asks macOS for the responsible process (a private call, looked up at runtime) and falls back to the outermost `.app` folder in the process path.
3. `SessionPlanner` compares saved settings with running taps. Only apps the user has adjusted get a tap, so other apps keep their normal audio path.
4. `ProcessTapSession` creates a process tap that mutes the app's normal output, adds it to a private aggregate device along with the current output device, and copies the audio across in an IO callback with the user's gains.
5. `AudioSystemObserver` triggers a rescan when apps start or quit, when an app plays or pauses, or when the output device changes. A device change rebuilds every tap.

`SystemVolume` reads and sets the default output device's main volume and mute, the same values the volume keys change. It listens for changes to both, and for a new default device. Some outputs, such as certain HDMI displays, have no adjustable volume, and the Output card says so.

Taps need macOS 14.2 or later and the System Audio Recording permission. The package targets macOS 15.

## How the Claude Code tracker works

- Running sessions come from `~/.claude/sessions/<pid>.json`. A session counts only while its pid is alive. The `.key` files in that folder are never read.
- Each session's transcript is found by session ID under `~/.claude/projects/`. `TranscriptReader` reads only the bytes added since the last read.
- `TranscriptStats` counts each assistant message ID once, because Claude Code repeats a message's usage on several lines. Subagent lines are skipped. Context in use is the latest message's input plus cache tokens, shown against a 400k window (1M for `[1m]` models or once context passes 400k).
- Subagents have their own transcripts in `<session id>/subagents/agent-<id>.jsonl`, with a `.meta.json` file giving the agent type, description, model and whether it has finished. Running subagents are listed under their session with their own context bar. Session token totals include subagents.
- The task timer starts at the user's latest prompt and stops at Claude's final reply (`stop_reason` of `end_turn`) or an Esc interrupt. Tool results and local slash commands like `/context` don't restart it.
- `DirectoryWatcher` uses FSEvents to refresh when those folders change.

- The activity grid reads every transcript under `~/.claude/projects/`, subagents included. `DailyTokenCounter` adds up tokens per local day with the same rules as `TranscriptStats`. `UsageHistoryScanner` keeps the per-file totals in `~/Library/Application Support/Spire/usage-history.json` and re-reads only files whose size or date changed. Entries for deleted transcripts are kept, because Claude Code removes old transcripts after 30 days by default. `ActivityHistory` runs the scan in the background, at most once a minute, when the Claude Code tab opens. `swift run spire-debug history` prints the daily totals.

These file formats aren't documented by Anthropic and can change in any Claude Code update. All parsing lives in `TranscriptStats` and `SessionRegistry`, and the tests use synthetic lines in the same shape, so a format change shows up as failing tests.

## Support folder

Spire keeps its files in `~/Library/Application Support/Spire`. The app was called MyTab before, so on launch `SupportFolder.migrate()` moves anything left in the old `MyTab` folder across, before any feature touches the folder. A file already in `Spire` is never overwritten, and the old folder is removed once it's empty.

## Usage limits

Claude Code keeps no record of the 5-hour and weekly limits on disk. It does pass them to a status line command after each reply, in the `rate_limits` part of its input (Pro, Max and Ultra plans only).

- The status line script lives in `StatusLineScript` as text. Spire writes it to `~/Library/Application Support/Spire/statusline.sh` on every launch, so the setting is the same on every Mac and survives moving the repo. Set it once in `~/.claude/settings.json` as `"statusLine": { "type": "command", "command": "\"$HOME/Library/Application Support/Spire/statusline.sh\"" }`.
- The script saves only `rate_limits` to `~/Library/Application Support/Spire/limits.json`, using the built-in `plutil`, and prints a short line such as `5h 32% · wk 29%`. Input without limits is skipped, so it never wipes good numbers. It makes no requests and uses no usage.
- `RateLimitsMonitor` in `ClaudeTracker` watches that file. `RateLimits` parses it and is fully tested, as is the script itself.
- The numbers only change while a session replies. A window whose reset time has passed shows 0%, and the card says when the numbers were last updated.

## How Keep Awake works

- `KeepAwakePolicy` decides from the mode, the time and Claude Code activity whether to hold. It's pure and fully tested.
- `KeepAwakeController` applies that decision through `PowerAssertion`, an IOKit wrapper. System mode lets the display sleep. Display mode keeps it on.
- In "while Claude Code works" mode, `AppModel` passes `ClaudeTracker.anyWorking` to the controller whenever sessions change, even when the menu is closed.
- Limits. A closed laptop lid on battery still sleeps, because macOS doesn't allow apps to stop it. A session waiting on a permission prompt still counts as working, because the transcript looks the same as a running tool.

## How the clipboard works

- `ClipboardStore` checks the system clipboard every 0.3 seconds and keeps the last 10 copies in memory, never on disk. Copies marked as concealed or transient (password managers) are skipped. Files are checked before text, because Finder puts the file name on the clipboard too.
- `ClipHistory` holds the list rules (cap, repeats, ticks, collect mode). It's pure and fully tested. `PreviewText` cuts tile text to 140 characters.
- `GlobalHotKey` wraps Carbon `RegisterEventHotKey`. It needs no permission and swallows the keypress. The shortcuts are Ctrl+Option with V (cycle, add Shift to go back), C (collect mode) and A (paste ticked).
- `CycleSession` runs the cycle. Each V press moves the highlight, and releasing Ctrl or Option pastes. Return and Esc shortcuts are registered only while cycling. The island opens on the Clipboard tab without taking keyboard focus.
- `Paster` writes to the clipboard, waits for the shortcut keys to come up, then posts Cmd+V. That needs Accessibility permission. It skips the paste if the front app changed, or if Spire itself is in front. The item stays on the clipboard either way.
- Before a paste the island hands keyboard focus back, otherwise Cmd+V would go to the island.

## How the notch island works

- `NotchGeometry` finds the notch from the screen's `auxiliaryTopLeftArea` and `auxiliaryTopRightArea` and works out the island's frame when closed, hovered and open. The closed island can extend a set width on either side of the notch for live content.
- `IslandState` decides the phase. Hover grows it slightly, a click opens it, and a click outside or Escape closes it.
- `IslandPanel` is a borderless, non-activating panel above the menu bar that shows on every space. It opens on mouse-down, so a click during the hover animation still counts.
- `IslandController` grows the window before an animation and shrinks it to fit afterwards, so empty space never blocks menu bar clicks while closed. While open the window stays at the largest open size, so tab switches only animate the shape. A click in the empty part of the open window counts as a click outside. Its SwiftUI host never sizes the window itself, which used to crash the app.
- Only the screen with a notch gets the island. On other screens the menu bar icon is the way in.

## Building

- `scripts/test.sh` runs all unit tests.
- `scripts/build-app.sh` builds `build/Spire.app`. Set `SPIRE_SIGN_IDENTITY` to sign with your own certificate, which stops macOS asking for audio permission after every rebuild.
