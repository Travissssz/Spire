import CoreServices
import Foundation

/// Watches folders (and everything inside them) with FSEvents and calls back
/// on the main queue. Bursts of changes are coalesced by `latency` seconds.
public final class DirectoryWatcher {
    private var stream: FSEventStreamRef?
    private let box: CallbackBox

    // Only ever touched on the main queue, where the stream delivers events.
    private final class CallbackBox: @unchecked Sendable {
        let handler: @MainActor () -> Void
        init(_ handler: @escaping @MainActor () -> Void) { self.handler = handler }
    }

    public init(paths: [String], latency: TimeInterval = 1, handler: @escaping @MainActor () -> Void) {
        box = CallbackBox(handler)
        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(box).toOpaque(),
            retain: nil, release: nil, copyDescription: nil
        )
        let callback: FSEventStreamCallback = { _, info, _, _, _, _ in
            guard let info else { return }
            let box = Unmanaged<CallbackBox>.fromOpaque(info).takeUnretainedValue()
            MainActor.assumeIsolated { box.handler() }
        }
        stream = FSEventStreamCreate(
            nil, callback, &context, paths as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow), latency,
            FSEventStreamCreateFlags(kFSEventStreamCreateFlagNoDefer)
        )
        if let stream {
            FSEventStreamSetDispatchQueue(stream, .main)
            FSEventStreamStart(stream)
        }
    }

    deinit {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }
}
