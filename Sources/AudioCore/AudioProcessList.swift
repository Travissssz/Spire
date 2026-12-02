import CoreAudio
import Foundation

/// A process that Core Audio knows about, such as Safari's audio helper or Zoom.
public struct AudioProcess: Identifiable, Hashable, Sendable {
    /// Core Audio's ID for the process object. This is what a tap targets.
    public let id: AudioObjectID
    public let pid: pid_t
    public let bundleID: String?
    /// True while the process is sending audio to an output device.
    public let isPlaying: Bool
}

public enum AudioProcessList {
    /// Lists every process Core Audio is tracking, playing or not.
    public static func all() throws -> [AudioProcess] {
        let ids = try readArrayProperty(
            AudioObjectID(kAudioObjectSystemObject),
            kAudioHardwarePropertyProcessObjectList,
            element: AudioObjectID(kAudioObjectUnknown)
        )
        return ids.compactMap { id in
            guard let pid = try? readProperty(id, kAudioProcessPropertyPID, as: pid_t(0)) else { return nil }
            let bundleID = try? readStringProperty(id, kAudioProcessPropertyBundleID)
            let running = (try? readProperty(id, kAudioProcessPropertyIsRunningOutput, as: UInt32(0))) ?? 0
            return AudioProcess(id: id, pid: pid, bundleID: bundleID ?? nil, isPlaying: running != 0)
        }
    }

    /// Lists only the processes currently playing audio, leaving out this app.
    public static func playing() throws -> [AudioProcess] {
        let own = ProcessInfo.processInfo.processIdentifier
        return try all().filter { $0.isPlaying && $0.pid != own }
    }
}
