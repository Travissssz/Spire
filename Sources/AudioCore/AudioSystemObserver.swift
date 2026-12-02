import CoreAudio
import Foundation

/// Calls back on the main queue when audio state changes.
///
/// - `processes` when an app starts or stops being known to Core Audio.
/// - `outputDevice` when the default output changes, for example AirPods connecting.
/// - `playback` when a watched process starts or stops playing, such as a paused video.
public final class AudioSystemObserver {
    public enum Change: Sendable { case processes, outputDevice, playback }

    private let handler: @MainActor (Change) -> Void
    private var systemListeners: [(AudioObjectPropertyAddress, AudioObjectPropertyListenerBlock)] = []
    private var processListeners: [AudioObjectID: AudioObjectPropertyListenerBlock] = [:]

    public init(handler: @escaping @MainActor (Change) -> Void) {
        self.handler = handler
        for (selector, change) in [(kAudioHardwarePropertyProcessObjectList, Change.processes),
                                   (kAudioHardwarePropertyDefaultOutputDevice, Change.outputDevice)] {
            var addr = address(selector)
            let block = makeBlock(change)
            if AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &addr, .main, block) == noErr {
                systemListeners.append((addr, block))
            }
        }
    }

    deinit {
        for (addr, block) in systemListeners {
            var addr = addr
            AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &addr, .main, block)
        }
        watchPlayback(of: [])
    }

    /// Listens for play and pause on exactly these process objects. Listeners
    /// for processes no longer in the set are removed.
    public func watchPlayback(of processes: Set<AudioObjectID>) {
        let diff = WatchSet.diff(watching: Set(processListeners.keys), want: processes)
        var addr = address(kAudioProcessPropertyIsRunningOutput)
        for id in diff.remove {
            if let block = processListeners.removeValue(forKey: id) {
                // Fails harmlessly if the process has already gone.
                AudioObjectRemovePropertyListenerBlock(id, &addr, .main, block)
            }
        }
        for id in diff.add {
            let block = makeBlock(.playback)
            if AudioObjectAddPropertyListenerBlock(id, &addr, .main, block) == noErr {
                processListeners[id] = block
            }
        }
    }

    private func makeBlock(_ change: Change) -> AudioObjectPropertyListenerBlock {
        let handler = self.handler
        return { _, _ in MainActor.assumeIsolated { handler(change) } }
    }
}
