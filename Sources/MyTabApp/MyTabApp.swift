import SwiftUI

@main
struct MyTabApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        MenuBarExtra {
            MenuContentView(model: model)
        } label: {
            // A different icon while the Mac is being kept awake.
            Image(systemName: model.keepAwake.isHolding ? "cup.and.heat.waves.fill" : "slider.horizontal.3")
        }
        .menuBarExtraStyle(.window)
    }
}
