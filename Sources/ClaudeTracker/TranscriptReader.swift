import Foundation

/// Reads a transcript file incrementally. Each call to `update` reads only the
/// bytes added since the last call and feeds complete lines to the stats.
public final class TranscriptReader {
    public let url: URL
    public private(set) var stats: TranscriptStats
    private let includeSidechain: Bool
    private var offset: UInt64 = 0
    private var partialLine = Data()

    public init(url: URL, includeSidechain: Bool = false) {
        self.url = url
        self.includeSidechain = includeSidechain
        stats = TranscriptStats(includeSidechain: includeSidechain)
    }

    /// Reads new lines. If the file got shorter (rewritten or replaced), starts
    /// again from the beginning.
    public func update() throws {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let size = try handle.seekToEnd()
        if size < offset {
            offset = 0
            partialLine.removeAll()
            stats = TranscriptStats(includeSidechain: includeSidechain)
        }
        guard size > offset else { return }
        try handle.seek(toOffset: offset)
        let chunk = try handle.readToEnd() ?? Data()
        offset += UInt64(chunk.count)
        consume(chunk)
    }

    func consume(_ chunk: Data) {
        var buffer = partialLine + chunk
        while let newline = buffer.firstIndex(of: UInt8(ascii: "\n")) {
            let line = buffer[buffer.startIndex..<newline]
            if !line.isEmpty { stats.consume(Data(line)) }
            buffer = buffer[(newline + 1)...]
        }
        // A line without its newline yet is still being written. Keep it for next time.
        partialLine = Data(buffer)
    }
}
