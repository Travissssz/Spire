# Architecture

MyTab is a macOS menu bar app built as one Swift package. All logic lives in library modules so it can be tested with `swift test`. The app target only wires modules to SwiftUI views.

## Modules

| Module | What it does | Tested by |
|---|---|---|
| `Mixer` | Pure audio maths. Volume and balance to channel gains, the realtime gain processor, saved settings, and the planner that decides which apps need a tap. | `MixerTests` |
| `AudioCore` | Core Audio wrappers. Lists audio processes, works out which app owns each one, runs process taps and listens for audio system changes. | `AudioCoreTests` (pure parts), manual checks for real audio |
| `ClaudeTracker` | Finds running Claude Code sessions and reads their transcripts for tokens, context use and activity. | `ClaudeTrackerTests` |
| `MyTabApp` | Menu bar UI. No logic. | Manual |
| `mytab-debug` | Terminal tool for developers. `swift run mytab-debug claude` prints what the tracker sees. | Manual |

## How the mixer works

1. `AudioProcessList` asks Core Audio for every process with audio.
2. `AppResolver` maps each process to the app that owns it. Chrome and Teams play audio from helper processes, and Safari plays from a shared WebKit process. It asks macOS for the responsible process (a private call, looked up at runtime) and falls back to the outermost `.app` folder in the process path.
3. `SessionPlanner` compares saved settings with running taps. Only apps the user has adjusted get a tap, so other apps keep their normal audio path.
4. `ProcessTapSession` creates a process tap that mutes the app's normal output, adds it to a private aggregate device along with the current output device, and copies the audio across in an IO callback with the user's gains.
5. `AudioSystemObserver` triggers a rescan when apps start or quit, when an app plays or pauses, or when the output device changes. A device change rebuilds every tap.

Taps need macOS 14.2 or later and the System Audio Recording permission. The package targets macOS 15.

## How the Claude Code tracker works

- Running sessions come from `~/.claude/sessions/<pid>.json`. A session counts only while its pid is alive. The `.key` files in that folder are never read.
- Each session's transcript is found by session ID under `~/.claude/projects/`. `TranscriptReader` reads only the bytes added since the last read.
- `TranscriptStats` counts each assistant message ID once, because Claude Code repeats a message's usage on several lines. Subagent lines are skipped. Context in use is the latest message's input plus cache tokens, shown against a 400k window (1M for `[1m]` models or once context passes 400k).
- `DirectoryWatcher` uses FSEvents to refresh when those folders change.

These file formats aren't documented by Anthropic and can change in any Claude Code update. All parsing lives in `TranscriptStats` and `SessionRegistry`, and the tests use synthetic lines in the same shape, so a format change shows up as failing tests.

## Building

- `scripts/test.sh` runs all unit tests.
- `scripts/build-app.sh` builds `build/MyTab.app`. Set `MYTAB_SIGN_IDENTITY` to sign with your own certificate, which stops macOS asking for audio permission after every rebuild.
