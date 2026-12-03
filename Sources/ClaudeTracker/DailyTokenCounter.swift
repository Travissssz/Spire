import Foundation

/// A calendar day, used as a key for daily token totals.
public struct UsageDay: Hashable, Comparable, Codable, Sendable {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public init(_ date: Date, calendar: Calendar) {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year ?? 0, month: parts.month ?? 0, day: parts.day ?? 0)
    }

    /// "2026-12-02", used as the key in the cache file.
    public var key: String { String(format: "%04d-%02d-%02d", year, month, day) }

    public init?(key: String) {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        self.init(year: parts[0], month: parts[1], day: parts[2])
    }

    public func date(in calendar: Calendar) -> Date? {
        calendar.date(from: DateComponents(year: year, month: month, day: day))
    }

    public static func < (a: UsageDay, b: UsageDay) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }
}

/// Adds up tokens per day from one transcript's lines.
///
/// Follows the same rules as `TranscriptStats`. Each assistant message ID is
/// counted once, and sidechain lines are skipped in main transcripts because
/// subagents have their own files.
public struct DailyTokenCounter {
    public private(set) var days: [UsageDay: Int] = [:]
    private let includeSidechain: Bool
    private let calendar: Calendar
    private var seenMessageIDs: Set<String> = []
    private let withFraction: ISO8601DateFormatter
    private let plain = ISO8601DateFormatter()

    public init(includeSidechain: Bool, calendar: Calendar) {
        self.includeSidechain = includeSidechain
        self.calendar = calendar
        withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    }

    /// Reads one JSONL line. Anything that isn't an assistant reply with usage is ignored.
    public mutating func consume(_ line: Data) {
        // Cheap check first. Most lines in a transcript carry no usage.
        guard line.range(of: Self.usageMarker) != nil,
              let record = try? JSONDecoder().decode(Record.self, from: line),
              record.type == "assistant",
              includeSidechain || record.isSidechain != true,
              let usage = record.message?.usage,
              let timestamp = record.timestamp,
              let date = withFraction.date(from: timestamp) ?? plain.date(from: timestamp)
        else { return }
        if let id = record.message?.id {
            guard seenMessageIDs.insert(id).inserted else { return }
        }
        let tokens = (usage.input ?? 0) + (usage.output ?? 0) + (usage.cacheRead ?? 0) + (usage.cacheCreation ?? 0)
        days[UsageDay(date, calendar: calendar), default: 0] += tokens
    }

    /// Reads a whole file, line by line.
    public mutating func consume(file data: Data) {
        var start = data.startIndex
        while let newline = data[start...].firstIndex(of: UInt8(ascii: "\n")) {
            if newline > start { consume(Data(data[start..<newline])) }
            start = data.index(after: newline)
        }
        if start < data.endIndex { consume(Data(data[start...])) }
    }

    private static let usageMarker = Data("\"usage\"".utf8)

    private struct Record: Decodable {
        let type: String?
        let isSidechain: Bool?
        let timestamp: String?
        let message: Message?

        struct Message: Decodable {
            let id: String?
            let usage: Usage?
        }

        struct Usage: Decodable {
            let input: Int?
            let output: Int?
            let cacheRead: Int?
            let cacheCreation: Int?

            enum CodingKeys: String, CodingKey {
                case input = "input_tokens"
                case output = "output_tokens"
                case cacheRead = "cache_read_input_tokens"
                case cacheCreation = "cache_creation_input_tokens"
            }
        }
    }
}
