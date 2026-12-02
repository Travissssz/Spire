import AudioCore
import ClaudeTracker
import SwiftUI

@main
struct MyTabApp: App {
    @State private var mixer = AppMixer()
    @State private var tracker = ClaudeTracker()

    var body: some Scene {
        MenuBarExtra("MyTab", systemImage: "slider.horizontal.3") {
            MenuContentView(mixer: mixer, tracker: tracker)
        }
        .menuBarExtraStyle(.window)
    }
}
