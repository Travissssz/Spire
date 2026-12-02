import CoreAudio
import Foundation
import Mixer

/// Takes over one process's audio and plays it back with adjustable gains.
///
/// How it works
/// 1. A process tap captures the process's audio and mutes its normal output.
/// 2. A private aggregate device combines the tap (as input) with the current
///    output device (as output).
/// 3. An IO callback on the aggregate device copies tap audio to the output,
///    applying the gains from `control`.
///
/// Stopping, or releasing the session, tears all three down. The process's
/// normal output comes back once the tap is gone.
public final class ProcessTapSession {
    /// Core Audio process objects covered by this tap. One app can own several.
    public let processIDs: [AudioObjectID]
    /// Short name used for the tap and aggregate device, handy when debugging.
    public let label: String
    public let control: GainControl

    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var ioProcID: AudioDeviceIOProcID?
    private let ioQueue = DispatchQueue(label: "MyTab.tap-io", qos: .userInteractive)

    public init(processIDs: [AudioObjectID], label: String, control: GainControl = GainControl()) {
        self.processIDs = processIDs
        self.label = label
        self.control = control
    }

    deinit { stop() }

    public func start() throws {
        guard ioProcID == nil else { return }
        do {
            let tapUID = try createTap()
            try createAggregate(tapUID: tapUID)
            try startIO()
        } catch {
            stop()
            throw error
        }
    }

    public func stop() {
        if aggregateID != kAudioObjectUnknown, let proc = ioProcID {
            AudioDeviceStop(aggregateID, proc)
            AudioDeviceDestroyIOProcID(aggregateID, proc)
        }
        ioProcID = nil
        if aggregateID != kAudioObjectUnknown {
            AudioHardwareDestroyAggregateDevice(aggregateID)
            aggregateID = AudioObjectID(kAudioObjectUnknown)
        }
        if tapID != kAudioObjectUnknown {
            AudioHardwareDestroyProcessTap(tapID)
            tapID = AudioObjectID(kAudioObjectUnknown)
        }
    }

    private func createTap() throws -> String {
        let description = CATapDescription(stereoMixdownOfProcesses: processIDs)
        description.uuid = UUID()
        description.name = "MyTab tap \(label)"
        description.isPrivate = true
        description.muteBehavior = .mutedWhenTapped
        try check(AudioHardwareCreateProcessTap(description, &tapID), "Create process tap")

        let format = try readProperty(tapID, kAudioTapPropertyFormat, as: AudioStreamBasicDescription())
        guard format.mFormatID == kAudioFormatLinearPCM,
              format.mFormatFlags & kAudioFormatFlagIsFloat != 0,
              format.mBitsPerChannel == 32 else {
            throw TapSessionError.unsupportedFormat(format)
        }
        return description.uuid.uuidString
    }

    private func createAggregate(tapUID: String) throws {
        let outputID = try readProperty(
            AudioObjectID(kAudioObjectSystemObject),
            kAudioHardwarePropertyDefaultOutputDevice,
            as: AudioObjectID(kAudioObjectUnknown)
        )
        guard let outputUID = try readStringProperty(outputID, kAudioDevicePropertyDeviceUID) else {
            throw TapSessionError.noOutputDevice
        }
        let settings: [String: Any] = [
            kAudioAggregateDeviceNameKey: "MyTab \(label)",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: outputUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]],
            kAudioAggregateDeviceTapListKey: [[
                kAudioSubTapDriftCompensationKey: true,
                kAudioSubTapUIDKey: tapUID,
            ]],
        ]
        try check(AudioHardwareCreateAggregateDevice(settings as CFDictionary, &aggregateID), "Create aggregate device")
    }

    private func startIO() throws {
        let control = self.control
        let ramp = RampState()
        try check(AudioDeviceCreateIOProcIDWithBlock(&ioProcID, aggregateID, ioQueue) { _, input, _, output, _ in
            let target = control.current()
            GainProcessor.process(input: input, output: output, from: ramp.last, to: target)
            ramp.last = target
        }, "Create IO proc")
        try check(AudioDeviceStart(aggregateID, ioProcID), "Start aggregate device")
    }
}

public enum TapSessionError: Error, CustomStringConvertible {
    case unsupportedFormat(AudioStreamBasicDescription)
    case noOutputDevice

    public var description: String {
        switch self {
        case .unsupportedFormat(let f):
            return "Tap format isn't 32-bit float (format \(f.mFormatID), flags \(f.mFormatFlags), \(f.mBitsPerChannel) bits)"
        case .noOutputDevice:
            return "No default output device"
        }
    }
}

/// The last gains applied, so the next buffer can ramp from them.
/// Only the IO callback touches this, always on the same serial queue.
private final class RampState: @unchecked Sendable {
    var last = ChannelGains.unity
}
