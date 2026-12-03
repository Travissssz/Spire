import AppKit

/// Puts items on the clipboard and presses Cmd+V for you in the app you were
/// typing in. Pressing keys for another app needs Accessibility permission.
/// Without it the item still lands on the clipboard, so Cmd+V by hand works.
@MainActor
public enum Paster {
    static let pasteDelay: Duration = .milliseconds(80)
    private static let releaseTimeout: TimeInterval = 1.5
    private static let watchedModifiers: NSEvent.ModifierFlags = [.control, .option, .shift, .command]
    private static let vKeyCode: CGKeyCode = 9
    /// Time the target app gets to read the clipboard before the next part of a multi-paste replaces it.
    private static let betweenPastes: Duration = .milliseconds(300)
    /// One paste at a time. A paste started during another waits its turn.
    private static let queue = PasteQueue()

    /// One clipboard write followed by one Cmd+V.
    enum Chunk: Equatable {
        case text([String])
        case image(Data)
        case files([URL])
    }

    public static func paste(_ item: ClipItem, using store: ClipboardStore) {
        run([chunk(for: item)], rtf: item.rtf, using: store)
    }

    /// Items must already be oldest first.
    public static func pasteAll(_ items: [ClipItem], using store: ClipboardStore) {
        if items.count == 1 {
            paste(items[0], using: store)
        } else {
            run(chunks(for: items), using: store)
        }
    }

    private static func chunk(for item: ClipItem) -> Chunk {
        switch item.content {
        case .text(let text, _): .text([text])
        case .image(let png): .image(png)
        case .files(let urls): .files(urls)
        }
    }

    /// Runs of text join into one paste, runs of files too, and every image is
    /// its own paste.
    static func chunks(for items: [ClipItem]) -> [Chunk] {
        var chunks: [Chunk] = []
        for item in items {
            switch (chunk(for: item), chunks.last) {
            case let (.text(new), .text(lines)?): chunks[chunks.count - 1] = .text(lines + new)
            case let (.files(new), .files(urls)?): chunks[chunks.count - 1] = .files(urls + new)
            case let (next, _): chunks.append(next)
            }
        }
        return chunks
    }

    /// `rtf` is the styling of a single text paste. Joined texts are plain.
    private static func run(_ chunks: [Chunk], rtf: Data? = nil, using store: ClipboardStore) {
        // The paste goes to the app in front now. If that changes while we
        // wait, the rest is skipped so nothing lands somewhere unexpected.
        let target = NSWorkspace.shared.frontmostApplication?.processIdentifier
        queue.enqueue {
            for (index, chunk) in chunks.enumerated() {
                if index > 0 { try? await Task.sleep(for: betweenPastes) }
                write(chunk, rtf: rtf, using: store)
                guard await pressCommandV(for: target) else { return }
            }
        }
    }

    private static func write(_ chunk: Chunk, rtf: Data?, using store: ClipboardStore) {
        store.performOwnWrite { pasteboard in
            pasteboard.clearContents()
            switch chunk {
            case .text(let lines):
                pasteboard.setString(TextCombiner.combine(lines), forType: .string)
                if let rtf { pasteboard.setData(rtf, forType: .rtf) }
            // PNG only. Adding TIFF meant re-encoding the whole image, which was slow for screenshots.
            case .image(let png):
                pasteboard.setData(png, forType: .png)
            // One pasteboard item per file, like Finder. writeObjects with several URLs kept only the first.
            case .files(let urls):
                pasteboard.writeObjects(urls.map { url in
                    let item = NSPasteboardItem()
                    item.setString(url.absoluteString, forType: .fileURL)
                    return item
                })
            }
        }
    }

    /// Waits for the shortcut keys to come up, otherwise Cmd+V would arrive as
    /// Ctrl+Option+Cmd+V. Returns false when the paste was skipped.
    private static func pressCommandV(for target: pid_t?) async -> Bool {
        try? await Task.sleep(for: pasteDelay)
        let deadline = Date().addingTimeInterval(releaseTimeout)
        while !NSEvent.modifierFlags.intersection(watchedModifiers).isEmpty, Date() < deadline {
            try? await Task.sleep(for: .milliseconds(20))
        }
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        // Never paste into MyTab itself, such as from the menu bar dropdown.
        // The item is on the clipboard either way.
        guard front == target, front != ProcessInfo.processInfo.processIdentifier else { return false }
        return postCommandV()
    }

    private static func postCommandV() -> Bool {
        guard AXIsProcessTrusted() else {
            _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
            return false
        }
        let source = CGEventSource(stateID: .combinedSessionState)
        guard
            let down = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: true),
            let up = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: false)
        else { return false }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
        return true
    }
}
