# Spire

Spire is a small macOS app that lives in the notch and the menu bar. It has a volume mixer for each app, a live view of your Claude Code sessions, a keep-awake switch and a clipboard history.

On a Mac with a notch, hover over the notch to see the island and click it to open. On other screens, use the menu bar icon.

## Features

### Mixer

- Set the volume and left/right balance of each app on its own
- Change the system volume and mute from the same card

Spire only taps apps you've adjusted. The rest keep their normal audio path.

While an app is tapped, macOS shows a purple Spire pill in the menu bar. That's its system audio recording indicator. Spire has to capture an app's audio to change its volume, and macOS treats that the same as recording. The audio goes straight back out to your speakers. Spire never saves it or sends it anywhere. To clear the pill, press Restore all. Every app goes back to the system volume and the taps stop.

<img src=".github/images/mixer.png" alt="Mixer tab with per-app volume for Chrome, Safari and Zoom" width="560">

### Claude Code

- See each running session with its tokens, context use and a task timer
- Running subagents show up under the session that started them
- An activity grid shows tokens per day. It keeps days whose transcripts Claude Code has already deleted.
- A limits card shows your 5-hour and weekly usage (Pro, Max and Ultra plans, needs the status line set up)

<img src=".github/images/claude-code.png" alt="Claude Code tab with usage limits, a live session and the activity grid" width="560">

### Keep Awake

Keep the Mac awake on demand, for a set time, or only while Claude Code is working. You choose whether the display can sleep. The menu bar icon turns into a cup while it's on.

### Clipboard

- Keeps your last 10 copies in memory
- Ctrl+Option+V cycles through them and pastes when you let go. Add Shift to go back.
- Ctrl+Option+C turns on collect mode, and Ctrl+Option+A pastes the copies you ticked
- Spire skips copies from password managers

<img src=".github/images/clipboard.png" alt="Clipboard tab with recent images and text" width="560">

You can drag the tabs to reorder them.

## Requirements

- macOS 15 or later
- A Mac with a notch for the island. Without one, everything works from the menu bar.
- Xcode 16 or the Swift 6 toolchain, to build from source

## Download

Get `Spire-x.y.z.zip` from the [latest release](https://github.com/Travissssz/Spire/releases/latest), unzip it and move Spire.app to Applications. The download is for Apple Silicon Macs. On an Intel Mac, build from source.

Spire isn't signed with an Apple Developer ID, so macOS blocks it the first time. To open it anyway, do this once.

1. Open Spire.app. macOS says it can't verify the app. Click Done.
2. Go to System Settings > Privacy & Security, scroll down and click Open Anyway next to the Spire message.
3. Confirm with your password or Touch ID.

If you prefer Terminal, this does the same thing.

```sh
xattr -dr com.apple.quarantine /Applications/Spire.app
```

macOS asks for audio permission again after each update, because every build has a new ad hoc signature.

## Build and run

```sh
git clone https://github.com/Travissssz/Spire.git
cd Spire
scripts/build-app.sh release
open build/Spire.app
```

The app is signed ad hoc by default, so macOS asks for audio permission again after every rebuild. Signing with your own certificate stops that.

```sh
SPIRE_SIGN_IDENTITY="Apple Development: Your Name" scripts/build-app.sh release
```

Run the tests with `scripts/test.sh`.

## Permissions

| Permission | Why |
|---|---|
| System Audio Recording | The mixer taps each app's audio to change its volume. Spire asks the first time you adjust an app. |
| Accessibility | The clipboard shortcuts paste by sending Cmd+V to the app in front. Only needed for pasting. |

The shortcuts themselves need no permission.

## Claude Code usage limits

Claude Code doesn't save your usage limits to disk. It only passes them to a status line command. Spire installs a small script for this at `~/Library/Application Support/Spire/statusline.sh` and keeps it up to date on every launch.

Add this to `~/.claude/settings.json` to turn it on.

```json
"statusLine": {
  "type": "command",
  "command": "\"$HOME/Library/Application Support/Spire/statusline.sh\""
}
```

The script saves only the limit numbers and prints a short line such as `5h 32% · wk 29%` in Claude Code. It makes no network requests and doesn't use any of your usage. The numbers update each time Claude replies.

## Privacy

Spire runs on your Mac and makes no network requests. Clipboard history stays in memory and never touches the disk.

Spire reads Claude Code's files in `~/.claude` but never changes them, and it never opens the session `.key` files. The only files it writes are its own, in `~/Library/Application Support/Spire`.

## A note on Claude Code support

Spire reads Claude Code's local session and transcript files. Anthropic doesn't document these formats, so a Claude Code update can break the Claude Code tab until Spire catches up.

## How it's built

Spire is one Swift package. Each feature is a library module with its own tests, and the app target only wires them to SwiftUI views. See [docs/architecture.md](docs/architecture.md) for how each part works.

## License

[MIT](LICENSE)
