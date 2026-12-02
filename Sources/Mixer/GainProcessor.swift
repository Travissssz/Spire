import CoreAudio

/// Copies audio from a tap's input buffers to the output buffers, applying gains.
///
/// This runs on the realtime audio thread, so it never allocates or locks.
/// Both buffer lists must hold Float32 samples. Buffers can be interleaved or
/// not. Channels are counted across buffers in order, so channel 0 is left and
/// channel 1 is right.
public enum GainProcessor {
    /// Processes one buffer.
    ///
    /// Gains ramp linearly from `from` to `to` across the buffer, so a slider
    /// move doesn't click. Output channels with no matching input are silenced.
    /// A mono output gets the average of the gained left and right inputs.
    public static func process(
        input: UnsafePointer<AudioBufferList>,
        output: UnsafeMutablePointer<AudioBufferList>,
        from: ChannelGains,
        to: ChannelGains
    ) {
        let inList = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
        let outList = UnsafeMutableAudioBufferListPointer(output)
        let inChannels = channelCount(inList)
        let outChannels = channelCount(outList)

        if outChannels == 1 && inChannels >= 2,
           let out = channel(outList, 0), let left = channel(inList, 0), let right = channel(inList, 1) {
            let frames = min(out.frames, left.frames, right.frames)
            for i in 0..<frames {
                let t = Float(i + 1) / Float(frames)
                let gl = from.left + (to.left - from.left) * t
                let gr = from.right + (to.right - from.right) * t
                let l: Float = left.data[i * left.stride] * gl
                let r: Float = right.data[i * right.stride] * gr
                out.data[i * out.stride] = (l + r) / 2
            }
            silence(out, from: frames)
            return
        }

        for c in 0..<outChannels {
            guard let out = channel(outList, c) else { continue }
            guard let src = channel(inList, c) else {
                silence(out, from: 0)
                continue
            }
            let start = gain(forChannel: c, from)
            let end = gain(forChannel: c, to)
            let frames = min(out.frames, src.frames)
            for i in 0..<frames {
                let g = start + (end - start) * Float(i + 1) / Float(frames)
                out.data[i * out.stride] = src.data[i * src.stride] * g
            }
            silence(out, from: frames)
        }
    }

    /// Left gain for channel 0, right gain for channel 1, and their average for
    /// any extra channels.
    static func gain(forChannel c: Int, _ g: ChannelGains) -> Float {
        switch c {
        case 0: return g.left
        case 1: return g.right
        default: return (g.left + g.right) / 2
        }
    }

    struct ChannelView {
        let data: UnsafeMutablePointer<Float>
        let stride: Int
        let frames: Int
    }

    static func channelCount(_ list: UnsafeMutableAudioBufferListPointer) -> Int {
        var total = 0
        for buffer in list { total += Int(buffer.mNumberChannels) }
        return total
    }

    /// Finds channel `index` counted across all buffers in the list.
    static func channel(_ list: UnsafeMutableAudioBufferListPointer, _ index: Int) -> ChannelView? {
        var remaining = index
        for buffer in list {
            let count = Int(buffer.mNumberChannels)
            if remaining < count {
                guard let raw = buffer.mData, count > 0 else { return nil }
                let frames = Int(buffer.mDataByteSize) / (MemoryLayout<Float>.size * count)
                let base = raw.assumingMemoryBound(to: Float.self)
                return ChannelView(data: base + remaining, stride: count, frames: frames)
            }
            remaining -= count
        }
        return nil
    }

    static func silence(_ view: ChannelView, from start: Int) {
        guard start < view.frames else { return }
        for i in start..<view.frames { view.data[i * view.stride] = 0 }
    }
}
