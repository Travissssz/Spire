import AppKit
import Island
import Observation
import SwiftUI

/// A borderless window that floats over the menu bar around the notch.
/// It can take key status so Escape works, without bringing MyTab to the front.
final class IslandPanel: NSPanel {
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        acceptsMouseMovedEvents = true
        // Above the menu bar, so the island draws over it.
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// Called on every left or right mouse-down. Return true to swallow the click.
    var onMouseDown: ((NSEvent) -> Bool)?

    /// Opening on mouse-down instead of a SwiftUI tap means a quick hover and
    /// click still works while the hover animation is resizing the island,
    /// which used to cancel the tap (bug 4 in docs/bugs.md).
    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown || event.type == .rightMouseDown, onMouseDown?(event) == true { return }
        super.sendEvent(event)
    }
}

/// Hands the very first click to SwiftUI. Without this, macOS spends the first
/// click on the inactive island making its window key, so opening it took two
/// clicks (bug 3 in docs/bugs.md).
final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Connects the island state from the `Island` module to a real window.
/// Picks the notch screen, sizes the window for each state and listens for
/// clicks outside and the Escape key.
@MainActor
@Observable
final class IslandController {
    private(set) var state = IslandState()
    private(set) var geometry: NotchGeometry?
    /// Height of the open island's content, measured by the view.
    private(set) var contentHeight: CGFloat = 300
    /// The window's frame. The view uses it to place the shape, which isn't
    /// always centred now that the closed island extends to the left.
    private(set) var panelFrame: CGRect = .zero
    /// Room beside the notch when closed. The left side opens up for the Claude
    /// star while a session is working. The right side opens up for the cup
    /// while Keep Awake holds. With neither, the closed island is just the notch.
    private(set) var sides = NotchGeometry.Sides.none
    private static let sideWidth: CGFloat = 32

    var phase: IslandState.Phase { state.phase }

    /// Where the island shape is, in screen coordinates.
    var shapeFrame: CGRect {
        geometry?.frame(for: phase, sides: sides, contentHeight: contentHeight) ?? .zero
    }

    /// The shape's left edge measured from the window's left edge.
    var shapeOffsetX: CGFloat { shapeFrame.minX - panelFrame.minX }

    /// Width of the shape to the left of the notch, where the status icon sits.
    var leftOfNotch: CGFloat { max((geometry?.notch.minX ?? 0) - shapeFrame.minX, 0) }

    /// Width of the shape to the right of the notch. Holds the cup when closed and settings when open.
    var rightOfNotch: CGFloat { max(shapeFrame.maxX - (geometry?.notch.maxX ?? 0), 0) }

    var notchHeight: CGFloat { geometry?.notch.height ?? 0 }

    @ObservationIgnored private let panel = IslandPanel()
    @ObservationIgnored private var mouseMonitors: [Any] = []
    @ObservationIgnored private var keyMonitor: Any?
    @ObservationIgnored private var screenObserver: NSObjectProtocol?
    /// Bumped on every resize, so a delayed shrink from an older change is skipped.
    @ObservationIgnored private var resizeGeneration = 0

    /// Opening and closing.
    private static let animation = Animation.spring(duration: 0.35, bounce: 0.15)
    /// Height changes while open, such as switching tabs. No bounce, so it flows.
    private static let heightAnimation = Animation.smooth(duration: 0.3)

    init(model: AppModel) {
        panel.contentView = Self.makeHostingView(IslandView(controller: self, model: model))
        panel.onMouseDown = { [weak self] event in
            guard let self else { return false }
            if phase != .expanded {
                // A left click on the closed island opens it.
                guard event.type == .leftMouseDown else { return false }
                send(.clicked)
                return true
            }
            // While open the window is larger than the shape. A click in the
            // empty part counts as a click outside.
            if !shapeFrame.contains(NSEvent.mouseLocation) {
                send(.clickedOutside)
                return true
            }
            return false
        }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.placeOnNotchScreen() }
        }
        placeOnNotchScreen()
        followLiveState(model)
        model.showClipboard = { [weak self] in self?.show(.clipboard) }
        model.hideIsland = { [weak self] in self?.close() }
        model.prepareForPaste = { [weak self] in self?.closeForPaste() }
    }

    /// Opens on a tab for a global shortcut. Doesn't take keyboard focus, so
    /// the app you're typing in keeps it.
    func show(_ tab: FeatureTab) {
        UserDefaults.standard.set(tab.rawValue, forKey: "selectedTab")
        guard phase != .expanded else { return }
        send(.toggle, takeFocus: false)
    }

    func close() {
        guard phase == .expanded else { return }
        send(.escape)
    }

    /// Closes the island and gives keyboard focus back before a paste. While
    /// the island is key, a pasted Cmd+V would go to it instead of the app
    /// underneath. Ordering a non-activating panel out hands focus back to the
    /// app in front, and ordering it straight back in doesn't take it again.
    func closeForPaste() {
        close()
        guard panel.isKeyWindow else { return }
        panel.orderOut(nil)
        panel.orderFrontRegardless()
    }

    /// Widens the left side while Claude Code works and the right side while
    /// the Mac is kept awake, and narrows each again after. Observation
    /// tracking fires once per change, so it re-registers each time.
    private func followLiveState(_ model: AppModel) {
        let (working, holding) = withObservationTracking {
            (model.tracker.status == .working, model.keepAwake.isHolding)
        } onChange: { [weak self] in
            Task { @MainActor in self?.followLiveState(model) }
        }
        let wanted = NotchGeometry.Sides(left: working ? Self.sideWidth : 0, right: holding ? Self.sideWidth : 0)
        guard wanted != sides else { return }
        changePhase(to: phase, sides: wanted) { sides = wanted }
    }

    /// The controller alone sets the window frame. By default a hosting view
    /// also resizes its window to fit the SwiftUI content, and doing that in
    /// the middle of a layout pass crashed the app (bug 2 in docs/bugs.md).
    static func makeHostingView<Content: View>(_ root: Content) -> NSHostingView<Content> {
        let view = FirstClickHostingView(rootView: root)
        view.sizingOptions = []
        return view
    }

    /// `takeFocus` makes the island key when it opens, so Escape closes it.
    func send(_ event: IslandState.Event, takeFocus: Bool = true) {
        var next = state
        guard next.handle(event) else {
            state = next  // Keeps pointerInside up to date.
            return
        }
        changePhase(to: next.phase, sides: sides) { state = next }
        if phase == .expanded {
            if takeFocus { panel.makeKey() }
            startMonitoring()
        } else {
            stopMonitoring()
        }
    }

    /// Called by the view while it lays out, so the change waits for the next
    /// turn of the run loop instead of happening mid-layout. The window is
    /// already at its largest open size, so only the shape animates.
    func setContentHeight(_ height: CGFloat) {
        Task { @MainActor [weak self] in
            guard let self, abs(height - contentHeight) > 0.5 else { return }
            if phase == .expanded {
                withAnimation(Self.heightAnimation) { contentHeight = height }
            } else {
                contentHeight = height
            }
        }
    }

    /// Grows the window first, without animation, so the shape has room.
    /// Then animates the shape. Once the animation ends the window shrinks to
    /// fit, so empty space stops catching clicks meant for the menu bar.
    /// `newSides` must be the side widths after `change`, not the current ones (bug 9).
    private func changePhase(to newPhase: IslandState.Phase, sides newSides: NotchGeometry.Sides,
                             _ change: () -> Void) {
        guard let plan = geometry?.windowPlan(from: panelFrame, to: newPhase, sides: newSides) else {
            change()
            return
        }
        if let grown = plan.growNow { setPanelFrame(grown) }
        withAnimation(Self.animation, change)
        // Cancels any shrink still pending from an earlier change, such as
        // closing and reopening within the animation time.
        resizeGeneration += 1
        let window = plan.settle
        guard window != panelFrame else { return }
        let generation = resizeGeneration
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard let self, generation == resizeGeneration else { return }
            setPanelFrame(window)
        }
    }

    /// Moves the window and the view's copy of its frame together, never animated,
    /// so the shape stays still on screen while the window around it changes.
    /// The layout pass straight after makes SwiftUI take in the new size before
    /// any animation starts, so the size change itself is never animated (bug 5).
    private func setPanelFrame(_ frame: CGRect) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { panelFrame = frame }
        panel.setFrame(frame, display: true)
        panel.contentView?.layoutSubtreeIfNeeded()
    }

    /// Finds the screen with a notch and moves the island there. Hides it when
    /// there is none, such as with the lid closed on an external display.
    private func placeOnNotchScreen() {
        geometry = NSScreen.screens.lazy.compactMap { screen in
            NotchGeometry(screenFrame: screen.frame,
                          leftArea: screen.auxiliaryTopLeftArea,
                          rightArea: screen.auxiliaryTopRightArea)
        }.first
        guard let target = geometry?.windowFrame(for: phase, sides: sides) else {
            if phase == .expanded { send(.clickedOutside) }
            state.hasNotchScreen = false
            panel.orderOut(nil)
            return
        }
        state.hasNotchScreen = true
        setPanelFrame(target)
        panel.orderFrontRegardless()
    }

    private func startMonitoring() {
        guard mouseMonitors.isEmpty else { return }
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown]
        // Clicks in other apps.
        if let global = NSEvent.addGlobalMonitorForEvents(matching: clicks, handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.send(.clickedOutside) }
        }) {
            mouseMonitors.append(global)
        }
        // Clicks in MyTab's other windows, such as the menu bar dropdown.
        if let local = NSEvent.addLocalMonitorForEvents(matching: clicks, handler: { [weak self] event in
            MainActor.assumeIsolated {
                if let self, event.window !== self.panel { self.send(.clickedOutside) }
            }
            return event
        }) {
            mouseMonitors.append(local)
        }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let escape: UInt16 = 53
            guard event.keyCode == escape else { return event }
            MainActor.assumeIsolated { self?.send(.escape) }
            return nil
        }
    }

    private func stopMonitoring() {
        mouseMonitors.forEach(NSEvent.removeMonitor)
        mouseMonitors.removeAll()
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
    }
}
