import CoreAudio
import Testing
@testable import Mixer

/// Owns an AudioBufferList of Float32 samples for tests.
/// `layout` gives the channel count of each buffer, for example [2] for one
/// interleaved stereo buffer or [1, 1] for two non-interleaved buffers.
final class TestBuffers {
    let list: UnsafeMutableAudioBufferListPointer
    let frames: Int

    init(layout: [Int], frames: Int, fill: Float = 0) {
        self.frames = frames
        list = AudioBufferList.allocate(maximumBuffers: layout.count)
        for (i, channels) in layout.enumerated() {
            let data = UnsafeMutablePointer<Float>.allocate(capacity: channels * frames)
            data.initialize(repeating: fill, count: channels * frames)
            list[i] = AudioBuffer(
                mNumberChannels: UInt32(channels),
                mDataByteSize: UInt32(channels * frames * MemoryLayout<Float>.size),
                mData: data
            )
        }
    }

    deinit {
        for buffer in list { buffer.mData?.assumingMemoryBound(to: Float.self).deallocate() }
        list.unsafeMutablePointer.deallocate()
    }

    /// All samples for one channel, counted across buffers.
    func samples(channel: Int) -> [Float] {
        guard let view = GainProcessor.channel(list, channel) else { return [] }
        return (0..<view.frames).map { view.data[$0 * view.stride] }
    }

    func set(channel: Int, _ values: [Float]) {
        guard let view = GainProcessor.channel(list, channel) else { return }
        for (i, v) in values.enumerated() { view.data[i * view.stride] = v }
    }

    var pointer: UnsafeMutablePointer<AudioBufferList> { list.unsafeMutablePointer }
}

@Suite("GainProcessor")
struct GainProcessorTests {
    let half = ChannelGains(left: 0.5, right: 0.25)

    @Test func appliesSteadyGainsToInterleavedStereo() {
        let input = TestBuffers(layout: [2], frames: 4, fill: 1)
        let output = TestBuffers(layout: [2], frames: 4)
        GainProcessor.process(input: input.pointer, output: output.pointer, from: half, to: half)
        #expect(output.samples(channel: 0) == [0.5, 0.5, 0.5, 0.5])
        #expect(output.samples(channel: 1) == [0.25, 0.25, 0.25, 0.25])
    }

    @Test func handlesNonInterleavedBuffers() {
        let input = TestBuffers(layout: [1, 1], frames: 3, fill: 1)
        let output = TestBuffers(layout: [1, 1], frames: 3)
        GainProcessor.process(input: input.pointer, output: output.pointer, from: half, to: half)
        #expect(output.samples(channel: 0) == [0.5, 0.5, 0.5])
        #expect(output.samples(channel: 1) == [0.25, 0.25, 0.25])
    }

    @Test func interleavedInputToNonInterleavedOutput() {
        let input = TestBuffers(layout: [2], frames: 2)
        input.set(channel: 0, [1, 2])
        input.set(channel: 1, [3, 4])
        let output = TestBuffers(layout: [1, 1], frames: 2)
        GainProcessor.process(input: input.pointer, output: output.pointer, from: .unity, to: .unity)
        #expect(output.samples(channel: 0) == [1, 2])
        #expect(output.samples(channel: 1) == [3, 4])
    }

    @Test func rampsBetweenGainsAcrossTheBuffer() {
        let input = TestBuffers(layout: [2], frames: 4, fill: 1)
        let output = TestBuffers(layout: [2], frames: 4)
        GainProcessor.process(input: input.pointer, output: output.pointer, from: .silent, to: .unity)
        #expect(output.samples(channel: 0) == [0.25, 0.5, 0.75, 1])
        #expect(output.samples(channel: 1) == [0.25, 0.5, 0.75, 1])
    }

    @Test func silencesOutputChannelsWithNoInput() {
        let input = TestBuffers(layout: [2], frames: 2, fill: 1)
        let output = TestBuffers(layout: [4], frames: 2, fill: 9)
        GainProcessor.process(input: input.pointer, output: output.pointer, from: .unity, to: .unity)
        #expect(output.samples(channel: 2) == [0, 0])
        #expect(output.samples(channel: 3) == [0, 0])
    }

    @Test func silencesFramesBeyondTheInput() {
        let input = TestBuffers(layout: [2], frames: 2, fill: 1)
        let output = TestBuffers(layout: [2], frames: 4, fill: 9)
        GainProcessor.process(input: input.pointer, output: output.pointer, from: .unity, to: .unity)
        #expect(output.samples(channel: 0) == [1, 1, 0, 0])
    }

    @Test func monoOutputAveragesGainedChannels() {
        let input = TestBuffers(layout: [2], frames: 2)
        input.set(channel: 0, [1, 1])
        input.set(channel: 1, [0.5, 0.5])
        let output = TestBuffers(layout: [1], frames: 2)
        let gains = ChannelGains(left: 1, right: 0)
        GainProcessor.process(input: input.pointer, output: output.pointer, from: gains, to: gains)
        #expect(output.samples(channel: 0) == [0.5, 0.5])
    }

    @Test func emptyBuffersDoNothing() {
        let input = TestBuffers(layout: [2], frames: 0)
        let output = TestBuffers(layout: [2], frames: 0)
        GainProcessor.process(input: input.pointer, output: output.pointer, from: .unity, to: .unity)
        #expect(output.samples(channel: 0).isEmpty)
    }
}
