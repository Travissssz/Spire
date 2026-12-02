import Testing
@testable import Mixer

@Suite("OutputDeviceIcon")
struct OutputDeviceIconTests {
    @Test func airPodsModelsByName() {
        #expect(OutputDeviceIcon.systemName(name: "Alex's AirPods", transport: .bluetooth) == "airpods")
        #expect(OutputDeviceIcon.systemName(name: "Alex's AirPods Pro", transport: .bluetooth) == "airpodspro")
        #expect(OutputDeviceIcon.systemName(name: "AirPods Max", transport: .bluetooth) == "airpodsmax")
    }

    @Test func nameMatchIgnoresCase() {
        #expect(OutputDeviceIcon.systemName(name: "my airpods pro", transport: .bluetooth) == "airpodspro")
    }

    @Test func otherBluetoothIsHeadphones() {
        #expect(OutputDeviceIcon.systemName(name: "WH-1000XM5", transport: .bluetooth) == "headphones")
    }

    @Test func builtInDependsOnTheJack() {
        #expect(OutputDeviceIcon.systemName(name: "MacBook Air Speakers", transport: .builtIn) == "laptopcomputer")
        #expect(OutputDeviceIcon.systemName(name: "External Headphones", transport: .builtIn, headphonesPluggedIn: true) == "headphones")
    }

    @Test func displaysAndAirPlay() {
        #expect(OutputDeviceIcon.systemName(name: "LG UltraFine", transport: .displayPort) == "tv")
        #expect(OutputDeviceIcon.systemName(name: "Living Room TV", transport: .hdmi) == "tv")
        #expect(OutputDeviceIcon.systemName(name: "Kitchen", transport: .airPlay) == "airplayaudio")
    }

    @Test func unknownFallsBackToSpeaker() {
        #expect(OutputDeviceIcon.systemName(name: nil, transport: .other) == "hifispeaker.fill")
        #expect(OutputDeviceIcon.systemName(name: "Scarlett 2i2", transport: .usb) == "hifispeaker.fill")
    }
}
