import AppKit
import SwiftUI
import Testing
@testable import MyTabApp

@Suite("IslandPanel")
@MainActor
struct IslandPanelTests {
    // Bug 2. The hosting view resized the island window during layout and AppKit
    // threw an exception. Only IslandController may set the window frame.
    @Test func hostingViewNeverSizesTheWindow() {
        let view = IslandController.makeHostingView(Color.black.frame(width: 200, height: 32))
        #expect(view.sizingOptions.isEmpty)
    }

    // Bug 3. The first click on the closed island only made its window key,
    // so it took two clicks to open.
    @Test func firstClickReachesTheIsland() {
        let view = IslandController.makeHostingView(Color.black.frame(width: 200, height: 32))
        #expect(view.acceptsFirstMouse(for: nil))
    }

    // Bug 4. A quick hover then click failed because the hover animation
    // cancelled SwiftUI's tap. The panel now handles mouse-down itself.
    @Test func mouseDownReachesThePanelHandler() throws {
        let panel = IslandPanel()
        var downs = 0
        panel.onMouseDown = { _ in
            downs += 1
            return true
        }
        let event = try #require(NSEvent.mouseEvent(
            with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
        panel.sendEvent(event)
        #expect(downs == 1)
    }
}
