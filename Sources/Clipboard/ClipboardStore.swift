import AppKit
import Observation

/// Watches the system clipboard and keeps the history. Checks for a new copy
/// every 0.3 seconds, which is how macOS expects apps to do it (there is no
/// change notification).
@MainActor
@Observable
public final class ClipboardStore {
    public static let pollInterval: TimeInterval = 0.3
    private static let emptyCaptureRetries = 3

    // Password managers mark their copies with these, so they are never stored.
    private static let concealedType = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")
    private static let transientType = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")

    public private(set) var history = ClipHistory()

    @ObservationIgnored private let pasteboard = NSPasteboard.general
    @ObservationIgnored private var lastChangeCount: Int
    @ObservationIgnored private var ignoreNextChange = false
    @ObservationIgnored private var retriesLeft = 0
    @ObservationIgnored private var timer: Timer?

    public init() {
        lastChangeCount = pasteboard.changeCount
    }

    public var items: [ClipItem] { history.items }

    public func item(id: UUID) -> ClipItem? {
        history.items.first { $0.id == id }
    }

    // MARK: Polling

    public func start() {
        guard timer == nil else { return }
        // Common run loop mode, so it keeps working while a menu is open.
        let timer = Timer(timeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func poll() {
        let count = pasteboard.changeCount
        guard count != lastChangeCount else {
            // Some apps (browsers) announce a copy before the data is ready, so look again a few times.
            if retriesLeft > 0 {
                retriesLeft -= 1
                if capture() { retriesLeft = 0 }
            }
            return
        }
        lastChangeCount = count
        retriesLeft = 0
        if ignoreNextChange {
            ignoreNextChange = false
            return
        }
        if !capture() { retriesLeft = Self.emptyCaptureRetries }
    }

    /// Returns false only when the pasteboard had nothing we can store yet.
    /// Skips and repeats count as handled.
    @discardableResult
    private func capture() -> Bool {
        let types = pasteboard.types ?? []
        if types.contains(Self.concealedType) || types.contains(Self.transientType) { return true }
        let item: ClipItem
        // Finder puts the file name on the clipboard as text too, so files have to be checked before text.
        if let urls = fileURLs(), let fileItem = ClipItem(fileURLs: urls) {
            item = fileItem
        } else if let text = pasteboard.string(forType: .string), !text.isEmpty {
            item = ClipItem(text: text, rtf: pasteboard.data(forType: .rtf))
        } else if let png = imagePNGData(), let imageItem = ClipItem(pngData: png) {
            item = imageItem
        } else {
            return false
        }
        history.add(item)
        return true
    }

    private func fileURLs() -> [URL]? {
        // One file per pasteboard item. readObjects(forClasses: [NSURL]) only returned the first of several.
        let urls = (pasteboard.pasteboardItems ?? []).compactMap { item in
            item.string(forType: .fileURL).flatMap(URL.init(string:)).flatMap { $0.isFileURL ? $0 : nil }
        }
        return urls.isEmpty ? nil : urls
    }

    /// Copies with text are stored as text. Only copies with no text but an image are stored as images.
    private func imagePNGData() -> Data? {
        if let png = pasteboard.data(forType: .png) { return png }
        guard
            let tiff = pasteboard.data(forType: .tiff),
            ClipItem.acceptableImageSize(tiff) != nil,
            let rep = NSBitmapImageRep(data: tiff)
        else { return nil }
        return rep.representation(using: .png, properties: [:])
    }

    /// Run all of our own pasteboard writes through here so the poller never records them.
    public func performOwnWrite(_ body: (NSPasteboard) -> Void) {
        ignoreNextChange = true
        body(pasteboard)
        lastChangeCount = pasteboard.changeCount
        ignoreNextChange = false
    }

    // MARK: Ticks and collect mode

    public func toggleTick(_ id: UUID) { history.toggleTick(id) }
    public func toggleCollectMode() { history.toggleCollectMode() }
    public func restoreTicks(_ ids: Set<UUID>) { history.restoreTicks(ids) }
    public func takeTicked() -> [ClipItem] { history.takeTicked() }
    public func clear() { history.clear() }
}
