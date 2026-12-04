import AppKit
import AudioCore
import Mixer
import SwiftUI

/// The system output volume, with the device name and a mute button.
struct OutputCard: View {
    let volume: SystemVolume

    var body: some View {
        Card(title: volume.deviceName ?? "Output", systemImage: volume.deviceIcon, tint: Theme.mixer) {
            if let level = volume.level {
                Text("\(VolumeIcon.percent(level))%")
                    .font(Theme.number(13))
                    .foregroundStyle(volume.isMuted ? Theme.secondaryText : Theme.text)
            }
        } content: {
            if let level = volume.level {
                HStack(spacing: 10) {
                    Button {
                        volume.setMuted(!volume.isMuted)
                    } label: {
                        Image(systemName: volume.icon.systemName)
                            .font(.system(size: 13))
                            .foregroundStyle(volume.isMuted ? Theme.secondaryText : Theme.text)
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!volume.canMute)
                    .help(volume.isMuted ? "Unmute" : "Mute")

                    PillSlider(
                        value: Binding(get: { level }, set: { volume.setLevel($0) }),
                        tint: volume.isMuted ? Theme.secondaryText : Theme.mixer,
                        label: "Output volume"
                    )
                }
            } else {
                Text("This output's volume is set on the device itself.")
                    .font(Theme.body)
                    .foregroundStyle(Theme.secondaryText)
            }
        }
    }
}

/// One row per app that is playing or that you've adjusted.
struct MixerView: View {
    let mixer: AppMixer

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if mixer.rows.isEmpty {
                Text("Apps appear here while they play sound.")
                    .font(Theme.body)
                    .foregroundStyle(Theme.secondaryText)
            } else {
                ForEach(mixer.rows) { row in
                    AppRowView(row: row, mixer: mixer)
                }
            }
        }
        .onAppear { mixer.refresh() }
    }
}

private struct AppRowView: View {
    let row: AppMixer.Row
    let mixer: AppMixer

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Image(nsImage: AppIcons.icon(for: row.id))
                    .resizable()
                    .frame(width: 24, height: 24)
                    .opacity(row.isPlaying ? 1 : 0.5)

                VStack(alignment: .leading, spacing: 1) {
                    Text(row.name)
                        .font(Theme.body.weight(.medium))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                    if !row.isPlaying {
                        Text("Paused")
                            .font(Theme.caption)
                            .foregroundStyle(Theme.secondaryText)
                    }
                }
                .frame(width: 120, alignment: .leading)

                PillSlider(
                    value: Binding(get: { row.settings.volume }, set: { mixer.setVolume($0, for: row.id) }),
                    label: "\(row.name) volume"
                )

                Text("\(VolumeIcon.percent(row.settings.volume))%")
                    .font(Theme.number(12, weight: .medium))
                    .foregroundStyle(Theme.secondaryText)
                    .frame(width: 36, alignment: .trailing)

                BalanceSlider(value: Binding(get: { row.settings.balance }, set: { mixer.setBalance($0, for: row.id) }))
                    .frame(width: 80)
                    .help("Balance. Double-click to centre")

                Button {
                    mixer.reset(row.id)
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.secondaryText)
                        .frame(width: 18, height: 18)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .opacity(row.settings == .unchanged ? 0 : 1)
                .disabled(row.settings == .unchanged)
                .help("Reset to match the system volume and centre balance")
            }

            if let error = row.error {
                Text(error)
                    .font(Theme.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// App icons by mixer key, which is usually the app's bundle ID.
@MainActor
enum AppIcons {
    private static var cache: [String: NSImage] = [:]

    static func icon(for key: String) -> NSImage {
        if let cached = cache[key] { return cached }
        let icon = NSWorkspace.shared.urlForApplication(withBundleIdentifier: key)
            .map { NSWorkspace.shared.icon(forFile: $0.path) }
            ?? NSWorkspace.shared.icon(for: .application)
        cache[key] = icon
        return icon
    }
}
