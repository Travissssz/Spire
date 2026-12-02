import SwiftUI

/// Top level of the menu. One section per feature, picked with a segmented control.
struct MenuContentView: View {
    enum Section: String, CaseIterable, Identifiable {
        case mixer = "Mixer"
        case claude = "Claude Code"
        case keepAwake = "Keep Awake"
        var id: String { rawValue }
    }

    let model: AppModel
    @AppStorage("menuSection") private var section = Section.mixer

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Section", selection: $section) {
                ForEach(Section.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            switch section {
            case .mixer: MixerView(mixer: model.mixer)
            case .claude: ClaudeSessionsView(tracker: model.tracker)
            case .keepAwake: KeepAwakeView(controller: model.keepAwake, claudeWorking: model.tracker.anyWorking)
            }

            Divider()
            HStack {
                if section == .mixer {
                    Button("Restore all") { model.mixer.stopAll() }
                        .help("Stop adjusting every app until you move a slider again")
                }
                Spacer()
                Button("Quit MyTab") {
                    model.mixer.stopAll()
                    model.keepAwake.setMode(.off)
                    NSApplication.shared.terminate(nil)
                }
            }
        }
        .padding()
        .frame(width: 340)
    }
}
