import Testing
@testable import Mixer

@Suite("VolumeIcon")
struct VolumeIconTests {
    @Test func mutedWinsAtAnyLevel() {
        #expect(VolumeIcon(level: 1, muted: true) == .muted)
    }

    @Test func zeroLooksMuted() {
        #expect(VolumeIcon(level: 0, muted: false) == .muted)
    }

    @Test func levelsPickWaves() {
        #expect(VolumeIcon(level: 0.1, muted: false) == .low)
        #expect(VolumeIcon(level: 0.5, muted: false) == .medium)
        #expect(VolumeIcon(level: 0.9, muted: false) == .high)
        #expect(VolumeIcon(level: 1, muted: false) == .high)
    }

    @Test func boundariesGoToTheHigherIcon() {
        #expect(VolumeIcon(level: 1.0 / 3, muted: false) == .medium)
        #expect(VolumeIcon(level: 2.0 / 3, muted: false) == .high)
    }

    @Test func clampKeepsLevelsInRange() {
        #expect(VolumeIcon.clamp(-0.5) == 0)
        #expect(VolumeIcon.clamp(1.5) == 1)
        #expect(VolumeIcon.clamp(.nan) == 0)
        #expect(VolumeIcon.clamp(0.25) == 0.25)
    }

    @Test func outOfRangeLevelsStillPickAnIcon() {
        #expect(VolumeIcon(level: 3, muted: false) == .high)
        #expect(VolumeIcon(level: -1, muted: false) == .muted)
    }

    @Test func percentRounds() {
        #expect(VolumeIcon.percent(0.456) == 46)
        #expect(VolumeIcon.percent(0.004) == 0)
        #expect(VolumeIcon.percent(2) == 100)
    }

    @Test func symbolNames() {
        #expect(VolumeIcon.muted.systemName == "speaker.slash.fill")
        #expect(VolumeIcon.high.systemName == "speaker.wave.3.fill")
    }
}
