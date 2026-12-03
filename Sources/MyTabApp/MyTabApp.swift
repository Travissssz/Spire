import AppKit
import SwiftUI

@main
struct MyTabApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        // Kept on every Mac. It's the only way in on screens without a notch.
        MenuBarExtra {
            MenuContentView(model: delegate.model)
        } label: {
            // A different icon while the Mac is being kept awake.
            Image(systemName: delegate.model.keepAwake.isHolding ? "cup.and.heat.waves.fill" : "slider.horizontal.3")
        }
        .menuBarExtraStyle(.window)
    }
}

/// Creates the island once the app has launched, so there is exactly one panel.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()
    private var island: IslandController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        island = IslandController(model: model)
        model.startClipboard()
    }
}
