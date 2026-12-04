import SwiftUI

/// The menu bar dropdown. The only way in on screens without a notch, so it
/// shows the same tabs and cards as the island.
struct MenuContentView: View {
    let model: AppModel
    @AppStorage("selectedTab") private var tab = FeatureTab.mixer

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                TabStrip(selection: $tab)
                Spacer()
                SettingsMenu(model: model)
            }
            FeatureContentView(model: model, tab: tab)
        }
        .padding(Theme.padding)
        .frame(width: 560)
        .background(Theme.island)
        .environment(\.colorScheme, .dark)
    }
}
