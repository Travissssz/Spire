import AudioToolbox
import CoreAudio
import Mixer
import Observation

/// The system output volume and mute, as set by the volume keys and Control
/// Centre. Follows the default output device, so plugging in headphones or
/// connecting AirPods switches what it controls.
@MainActor
@Observable
public final class SystemVolume {
    /// 0 to 1. Nil when the device has no adjustable volume, such as some HDMI outputs.
    public private(set) var level: Float?
    public private(set) var isMuted = false
    public private(set) var canMute = false
    /// The output device's name, such as "MacBook Air Speakers".
    public private(set) var deviceName: String?

    /// SF Symbol for the device, such as AirPods Pro or the laptop.
    public private(set) var deviceIcon = "hifispeaker.fill"

    public var icon: VolumeIcon { VolumeIcon(level: level ?? 0, muted: isMuted) }

    @ObservationIgnored private var device = AudioObjectID(kAudioObjectUnknown)
    @ObservationIgnored private var defaultDeviceListener: PropertyListener?
    @ObservationIgnored private var deviceListeners: [PropertyListener] = []

    private static let volume = kAudioHardwareServiceDeviceProperty_VirtualMainVolume
    private static let output = kAudioDevicePropertyScopeOutput

    public init() {
        defaultDeviceListener = PropertyListener(AudioObjectID(kAudioObjectSystemObject),
                                                 kAudioHardwarePropertyDefaultOutputDevice) { [weak self] in
            self?.attachToDefaultDevice()
        }
        attachToDefaultDevice()
    }

    /// Sets the volume. Raising it above zero also unmutes, as the volume keys do.
    public func setLevel(_ newLevel: Float) {
        let clamped = VolumeIcon.clamp(newLevel)
        guard isSettable(device, Self.volume, scope: Self.output) else { return }
        try? writeProperty(device, Self.volume, scope: Self.output, Float32(clamped))
        level = clamped
        if isMuted, clamped > 0 { setMuted(false) }
    }

    public func setMuted(_ muted: Bool) {
        guard canMute else { return }
        try? writeProperty(device, kAudioDevicePropertyMute, scope: Self.output, UInt32(muted ? 1 : 0))
        isMuted = muted
    }

    private func attachToDefaultDevice() {
        device = (try? readProperty(AudioObjectID(kAudioObjectSystemObject),
                                    kAudioHardwarePropertyDefaultOutputDevice,
                                    as: AudioObjectID(kAudioObjectUnknown))) ?? AudioObjectID(kAudioObjectUnknown)
        deviceName = (try? readStringProperty(device, kAudioObjectPropertyName)) ?? nil
        canMute = isSettable(device, kAudioDevicePropertyMute, scope: Self.output)
        deviceListeners = [
            PropertyListener(device, Self.volume, scope: Self.output) { [weak self] in self?.readState() },
            PropertyListener(device, kAudioDevicePropertyMute, scope: Self.output) { [weak self] in self?.readState() },
            // Built-in output switches between speakers and the headphone jack.
            PropertyListener(device, kAudioDevicePropertyDataSource, scope: Self.output) { [weak self] in self?.readIcon() },
        ].compactMap { $0 }
        readState()
        readIcon()
    }

    private func readIcon() {
        let transport = (try? readProperty(device, kAudioDevicePropertyTransportType, as: UInt32(0))) ?? 0
        let source = try? readProperty(device, kAudioDevicePropertyDataSource, scope: Self.output, as: UInt32(0))
        let headphones: UInt32 = 0x6864_706E  // 'hdpn'
        deviceIcon = OutputDeviceIcon.systemName(name: deviceName, transport: Self.transport(transport),
                                                 headphonesPluggedIn: source == headphones)
    }

    private static func transport(_ raw: UInt32) -> OutputTransport {
        switch raw {
        case kAudioDeviceTransportTypeBuiltIn: .builtIn
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: .bluetooth
        case kAudioDeviceTransportTypeUSB: .usb
        case kAudioDeviceTransportTypeHDMI: .hdmi
        case kAudioDeviceTransportTypeDisplayPort: .displayPort
        case kAudioDeviceTransportTypeAirPlay: .airPlay
        default: .other
        }
    }

    private func readState() {
        level = (try? readProperty(device, Self.volume, scope: Self.output, as: Float32(0))).map(VolumeIcon.clamp)
        isMuted = canMute && ((try? readProperty(device, kAudioDevicePropertyMute, scope: Self.output, as: UInt32(0))) ?? 0) != 0
    }
}
