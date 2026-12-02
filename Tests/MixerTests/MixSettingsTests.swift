import Testing
@testable import Mixer

@Suite("MixSettings")
struct MixSettingsTests {
    @Test func defaultsLeaveAudioUnchanged() {
        #expect(MixSettings.unchanged.gains == .unity)
    }

    @Test func volumeUsesSquaredCurve() {
        let gains = MixSettings(volume: 0.5).gains
        #expect(gains == ChannelGains(left: 0.25, right: 0.25))
    }

    @Test func zeroVolumeIsSilent() {
        #expect(MixSettings(volume: 0, balance: 0.3).gains == .silent)
    }

    @Test func fullLeftSilencesRight() {
        #expect(MixSettings(balance: -1).gains == ChannelGains(left: 1, right: 0))
    }

    @Test func fullRightSilencesLeft() {
        #expect(MixSettings(balance: 1).gains == ChannelGains(left: 0, right: 1))
    }

    @Test func partialBalanceOnlyLowersTheOtherSide() {
        #expect(MixSettings(balance: 0.5).gains == ChannelGains(left: 0.5, right: 1))
        #expect(MixSettings(balance: -0.25).gains == ChannelGains(left: 1, right: 0.75))
    }

    @Test func volumeAndBalanceCombine() {
        #expect(MixSettings(volume: 0.5, balance: 0.5).gains == ChannelGains(left: 0.125, right: 0.25))
    }

    @Test(arguments: [(-0.5, 0), (1.5, 1)] as [(Float, Float)])
    func volumeIsClamped(input: Float, expected: Float) {
        #expect(MixSettings(volume: input).volume == expected)
    }

    @Test(arguments: [(-3, -1), (2, 1)] as [(Float, Float)])
    func balanceIsClamped(input: Float, expected: Float) {
        #expect(MixSettings(balance: input).balance == expected)
    }
}

@Suite("GainControl")
struct GainControlTests {
    @Test func startsAtGivenGains() {
        #expect(GainControl(ChannelGains(left: 0.2, right: 0.7)).current() == ChannelGains(left: 0.2, right: 0.7))
    }

    @Test func setIsVisibleToCurrent() {
        let control = GainControl()
        control.set(ChannelGains(left: 0.1, right: 0.9))
        #expect(control.current() == ChannelGains(left: 0.1, right: 0.9))
    }
}
