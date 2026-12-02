import AudioCore
import Mixer
import SwiftUI

struct MixerView: View {
    let mixer: AppMixer

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if mixer.rows.isEmpty {
                Text("No apps are playing audio.")
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
                ForEach(mixer.rows) { row in
                    AppRowView(row: row, mixer: mixer)
                    if row.id != mixer.rows.last?.id { Divider() }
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
            HStack {
                Text(row.name).lineLimit(1)
                if !row.isPlaying {
                    Text("paused").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if row.settings != .unchanged {
                    Button {
                        mixer.reset(row.id)
                    } label: {
                        Image(systemName: "arrow.uturn.backward")
                    }
                    .buttonStyle(.borderless)
                    .help("Reset to normal volume and centre balance")
                }
            }

            HStack {
                Image(systemName: "speaker.fill").foregroundStyle(.secondary)
                Slider(
                    value: Binding(get: { row.settings.volume }, set: { mixer.setVolume($0, for: row.id) }),
                    in: 0...1
                )
                Text("\(Int((row.settings.volume * 100).rounded()))%")
                    .monospacedDigit()
                    .frame(width: 40, alignment: .trailing)
            }

            HStack {
                Text("L").font(.caption).foregroundStyle(.secondary)
                BalanceSlider(value: Binding(get: { row.settings.balance }, set: { mixer.setBalance($0, for: row.id) }))
                    .help("Double-click to centre")
                Text("R").font(.caption).foregroundStyle(.secondary)
            }

            if let error = row.error {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
