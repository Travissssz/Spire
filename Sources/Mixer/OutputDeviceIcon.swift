/// How an output device is connected, as Core Audio reports it.
public enum OutputTransport: Equatable, Sendable {
    case builtIn, bluetooth, usb, hdmi, displayPort, airPlay, other
}

/// Picks an SF Symbol for the output device, such as AirPods Pro or the laptop's speakers.
public enum OutputDeviceIcon {
    /// - Parameters:
    ///   - name: The device name, such as "Alex's AirPods Pro".
    ///   - headphonesPluggedIn: For built-in output, whether wired headphones are in the jack.
    public static func systemName(name: String?, transport: OutputTransport, headphonesPluggedIn: Bool = false) -> String {
        let name = name?.lowercased() ?? ""
        // Most specific first, since "AirPods Pro" also contains "AirPods".
        if name.contains("airpods max") { return "airpodsmax" }
        if name.contains("airpods pro") { return "airpodspro" }
        if name.contains("airpods") { return "airpods" }
        if name.contains("beats") { return "beats.headphones" }

        switch transport {
        case .builtIn: return headphonesPluggedIn ? "headphones" : "laptopcomputer"
        case .bluetooth: return "headphones"
        case .hdmi, .displayPort: return "tv"
        case .airPlay: return "airplayaudio"
        case .usb, .other: return "hifispeaker.fill"
        }
    }
}
