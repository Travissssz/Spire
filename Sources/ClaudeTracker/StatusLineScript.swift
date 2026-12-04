import Foundation

/// The Claude Code status line script that feeds the usage limits card.
///
/// It's kept here as text and written to a fixed place on every launch, so
/// the `statusLine` setting is the same on every Mac and survives moving or
/// deleting the repo. A new Spire version updates it automatically.
public enum StatusLineScript {
    public static let defaultURL = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Spire/statusline.sh")

    /// What goes in `statusLine.command` in `~/.claude/settings.json`.
    /// Claude Code runs it through a shell, which fills in `$HOME`.
    public static let settingsCommand = #""$HOME/Library/Application Support/Spire/statusline.sh""#

    /// Writes the script if it's missing or out of date, and makes it
    /// executable. Returns true when it wrote the file.
    @discardableResult
    public static func install(at url: URL = defaultURL) throws -> Bool {
        let data = Data(source.utf8)
        let fm = FileManager.default
        if (try? Data(contentsOf: url)) == data, fm.isExecutableFile(atPath: url.path) { return false }
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return true
    }

    public static let source = #"""
#!/bin/sh
# Claude Code status line for Spire.
#
# Claude Code pipes a JSON blob to this script after each reply. Pro, Max and
# Ultra plans include the 5-hour and weekly usage limits in it. The script
# saves only that rate_limits part for Spire's Claude Code tab, then prints a
# short line for the terminal, such as "5h 23% · wk 41%".
#
# It sends nothing anywhere and makes no requests, so it uses no usage.
#
# Spire writes this file on every launch, so don't edit it here. Set it up
# once in ~/.claude/settings.json, the same line on every Mac:
#   "statusLine": { "type": "command", "command": "\"$HOME/Library/Application Support/Spire/statusline.sh\"" }

dir="$HOME/Library/Application Support/Spire"
file="$dir/limits.json"

# Blobs without limits (before the first reply, or an API key account) are
# skipped, so they never wipe the last good numbers.
limits=$(plutil -extract rate_limits json -o - - 2>/dev/null) || exit 0

mkdir -p "$dir"
# Write then rename, so Spire never reads a half-written file.
tmp="$file.$$"
printf '%s\n' "$limits" > "$tmp" && mv -f "$tmp" "$file"

percent() {
    value=$(plutil -extract "$1.used_percentage" raw -o - "$file" 2>/dev/null) || return
    # The C locale reads the dot decimal whatever the Mac's region is. The
    # shell's own printf ignores a one-off LC_ALL, so this uses the program.
    LC_ALL=C /usr/bin/printf '%.0f%%' "$value"
}

five=$(percent five_hour)
week=$(percent seven_day)
line=""
[ -n "$five" ] && line="5h $five"
[ -n "$week" ] && line="${line:+$line · }wk $week"
printf '%s\n' "$line"
"""#
}
