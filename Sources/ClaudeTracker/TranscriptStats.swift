import Foundation

/// Token counts summed across a session's assistant messages.
public struct TokenTotals: Equatable, Sendable {
    public var input = 0
    public var output = 0
    public var cacheRead = 0
    public var cacheCreation = 0

    public init(input: Int = 0, output: Int = 0, cacheRead: Int = 0, cacheCreation: Int = 0) {
        self.input = input
        self.output = output
        self.cacheRead = cacheRead
        self.cacheCreation = cacheCreation
    }

    public var all: Int { input + output + cacheRead + cacheCreation }
}

/// Whether Claude is busy or waiting for the user, read from the last message.
public enum SessionActivity: Equatable, Sendable {
    case working
    case waitingForYou
    case unknown
}

/// Everything the tracker pulls out of one transcript. Built up line by line,
/// so a growing transcript can be read incrementally.
///
/// Transcript format notes (Claude Code's JSONL, not officially documented)
/// - Each assistant message can appear on several lines with the same
///   `message.id` and the same `usage`. Count each id once.
/// - `isSidechain: true` lines belong to subagents. They're skipped, so
///   numbers reflect the main conversation only.
/// - Context in use is the latest message's input plus cache tokens.
/// - An `ai-title` line carries the session's title in `aiTitle`.
public struct TranscriptStats: Equatable, Sendable {
    public private(set) var totals = TokenTotals()
    public private(set) var contextTokens = 0
    public private(set) var model: String?
    public private(set) var title: String?
    public private(set) var lastActivity: Date?
    public private(set) var activity = SessionActivity.unknown
    public private(set) var assistantMessages = 0
    private var seenMessageIDs: Set<String> = []

    public init() {}

    /// Reads one JSONL line. Lines that aren't valid JSON, or that the tracker
    /// doesn't care about, are ignored.
    public mutating func consume(_ line: Data) {
        guard let record = try? JSONDecoder().decode(Record.self, from: line) else { return }
        if record.type == "ai-title", let title = record.aiTitle, !title.isEmpty {
            self.title = title
            return
        }
        guard record.isSidechain != true else { return }

        switch record.type {
        case "user":
            if record.isMeta != true {
                activity = .working
                touch(record.timestamp)
            }
        case "assistant":
            guard let message = record.message else { return }
            touch(record.timestamp)
            if let stop = message.stopReason {
                activity = stop == "end_turn" ? .waitingForYou : .working
            }
            if let model = message.model, !model.hasPrefix("<") { self.model = model }
            guard let usage = message.usage else { return }
            let input = usage.inputTokens ?? 0
            let cacheRead = usage.cacheReadInputTokens ?? 0
            let cacheCreation = usage.cacheCreationInputTokens ?? 0
            contextTokens = input + cacheRead + cacheCreation
            if let id = message.id {
                guard seenMessageIDs.insert(id).inserted else { return }
            }
            assistantMessages += 1
            totals.input += input
            totals.output += usage.outputTokens ?? 0
            totals.cacheRead += cacheRead
            totals.cacheCreation += cacheCreation
        default:
            return
        }
    }

    private mutating func touch(_ timestamp: String?) {
        guard let timestamp, let date = Self.parseDate(timestamp) else { return }
        if lastActivity.map({ date > $0 }) ?? true { lastActivity = date }
    }

    static func parseDate(_ text: String) -> Date? {
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return withFraction.date(from: text) ?? ISO8601DateFormatter().date(from: text)
    }

    private struct Record: Decodable {
        let type: String?
        let isSidechain: Bool?
        let isMeta: Bool?
        let timestamp: String?
        let aiTitle: String?
        let message: Message?
    }

    private struct Message: Decodable {
        let id: String?
        let model: String?
        let stopReason: String?
        let usage: Usage?

        enum CodingKeys: String, CodingKey {
            case id, model, usage
            case stopReason = "stop_reason"
        }
    }

    private struct Usage: Decodable {
        let inputTokens: Int?
        let outputTokens: Int?
        let cacheReadInputTokens: Int?
        let cacheCreationInputTokens: Int?

        enum CodingKeys: String, CodingKey {
            case inputTokens = "input_tokens"
            case outputTokens = "output_tokens"
            case cacheReadInputTokens = "cache_read_input_tokens"
            case cacheCreationInputTokens = "cache_creation_input_tokens"
        }
    }
}

/// Guesses the model's context window.
///
/// Transcripts don't record the window. The default is 400k tokens, which is
/// what `/context` reports for current Opus models. A "[1m]" model name, or
/// context already past 400k, means the 1M window.
public enum ContextWindow {
    public static let standard = 400_000
    public static let extended = 1_000_000

    public static func size(model: String?, observedContext: Int) -> Int {
        if model?.contains("[1m]") == true || observedContext > standard { return extended }
        return standard
    }
}
