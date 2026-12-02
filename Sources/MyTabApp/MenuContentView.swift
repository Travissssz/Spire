import AudioCore
import ClaudeTracker
import SwiftUI

/// Top level of the menu. One section per feature, picked with a segmented control.
struct MenuContentView: View {
    enum Section: String, CaseIterable, Identifiable {
        case mixer = "Mixer"
        case claude = "Claude Code"
        var id: String { rawValue }
    }

    let mixer: AppMixer
    let tracker: ClaudeTracker
    @AppStorage("menuSection") private var section = Section.mixer

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Section", selection: $section) {
                ForEach(Section.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            switch section {
            case .mixer: MixerView(mixer: mixer)
            case .claude: ClaudeSessionsView(tracker: tracker)
            }

            Divider()
            HStack {
                if section == .mixer {
                    Button("Restore all") { mixer.stopAll() }
                        .help("Stop adjusting every app until you move a slider again")
                }
                Spacer()
                Button("Quit MyTab") {
                    mixer.stopAll()
                    NSApplication.shared.terminate(nil)
                }
            }
        }
        .padding()
        .frame(width: 340)
    }
}
