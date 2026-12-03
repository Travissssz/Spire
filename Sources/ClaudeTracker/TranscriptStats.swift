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
/// - `isSidechain: true` lines belong to subagents. They're skipped in a
///   main transcript. Subagents have their own transcripts, read with
///   `includeSidechain: true`.
/// - Context in use is the latest message's input plus cache tokens.
/// - An `ai-title` line carries the session's title in `aiTitle`.
/// - A `/compact` summary is a plain user message with `isCompactSummary`.
///   It isn't a prompt. Auto-compact writes one in the middle of a task.
/// - An API error is a `<synthetic>` assistant message with stop reason
///   `stop_sequence`. Claude Code can then carry on with a fallback model.
public struct TranscriptStats: Equatable, Sendable {
    public private(set) var totals = TokenTotals()
    public private(set) var contextTokens = 0
    public private(set) var model: String?
    public private(set) var title: String?
    public private(set) var lastActivity: Date?
    public private(set) var activity = SessionActivity.unknown
    public private(set) var assistantMessages = 0
    /// When the task in progress started, meaning the user's latest prompt.
    /// Nil while Claude is waiting for you.
    public private(set) var currentTaskStart: Date?
    /// How long the most recent finished task took, from prompt to final reply.
    public private(set) var lastTaskDuration: TimeInterval?
    private var latestPromptDate: Date?
    /// True when the task ended on a stop other than `end_turn`, such as an
    /// API error. Claude may still carry on, which reopens the task.
    private var endedEarly = false
    private var seenMessageIDs: Set<String> = []
    /// True for subagent transcripts, where every line is a sidechain line.
    private let includeSidechain: Bool

    public init(includeSidechain: Bool = false) {
        self.includeSidechain = includeSidechain
    }

    /// Reads one JSONL line. Lines that aren't valid JSON, or that the tracker
    /// doesn't care about, are ignored.
    public mutating func consume(_ line: Data) {
        guard let record = try? JSONDecoder().decode(Record.self, from: line) else { return }
        if record.type == "ai-title", let title = record.aiTitle, !title.isEmpty {
            self.title = title
            return
        }
        guard includeSidechain || record.isSidechain != true else { return }

        switch record.type {
        case "user":
            guard record.isMeta != true, record.isCompactSummary != true else { return }
            touch(record.timestamp)
            let date = record.timestamp.flatMap(Self.parseDate)
            switch record.message?.content?.kind {
            case .interrupt:
                // The user pressed Esc. Claude stops and waits.
                activity = .waitingForYou
                finishTask(at: date)
            case .prompt:
                activity = .working
                latestPromptDate = date
                currentTaskStart = date
                endedEarly = false
            case .toolResult, .none:
                activity = .working
            case .localCommand:
                // Slash commands like /context run locally. No task starts.
                break
            }
        case "assistant":
            guard let message = record.message else { return }
            touch(record.timestamp)
            if let stop = message.stopReason {
                if Self.continuingStops.contains(stop) {
                    activity = .working
                    if endedEarly, currentTaskStart == nil, let start = latestPromptDate {
                        currentTaskStart = start
                        endedEarly = false
                    }
                } else {
                    // end_turn, plus stop_sequence (API errors), max_tokens and refusal.
                    activity = .waitingForYou
                    finishTask(at: record.timestamp.flatMap(Self.parseDate))
                    endedEarly = stop != "end_turn"
                }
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

    /// Stop reasons that mean Claude is still going. Any other stop ends the task.
    static let continuingStops: Set<String> = ["tool_use", "pause_turn"]

    private mutating func finishTask(at end: Date?) {
        if let start = latestPromptDate, let end, end >= start {
            lastTaskDuration = end.timeIntervalSince(start)
        }
        currentTaskStart = nil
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
        let isCompactSummary: Bool?
        let timestamp: String?
        let aiTitle: String?
        let message: Message?
    }

    private struct Message: Decodable {
        let id: String?
        let model: String?
        let stopReason: String?
        let usage: Usage?
        let content: Content?

        enum CodingKeys: String, CodingKey {
            case id, model, usage, content
            case stopReason = "stop_reason"
        }
    }

    /// A message's content, reduced to what kind of user turn it is.
    /// Prompts are plain text or text and image blocks. Tool results are
    /// `tool_result` blocks. An Esc interrupt is a text block that starts
    /// with "[Request interrupted". Local slash commands start with
    /// "<command-name>" or "<local-command".
    private struct Content: Decodable {
        enum Kind { case prompt, toolResult, interrupt, localCommand }
        let kind: Kind

        private struct Block: Decodable {
            let type: String?
            let text: String?
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let text = try? container.decode(String.self) {
                kind = Self.kind(ofText: text)
                return
            }
            let blocks = (try? container.decode([Block].self)) ?? []
            let texts = blocks.filter { $0.type == "text" }.compactMap(\.text)
            // An interrupt can sit beside a tool result, so look for it first.
            if texts.contains(where: { Self.kind(ofText: $0) == .interrupt }) {
                kind = .interrupt
            } else if blocks.contains(where: { $0.type == "tool_result" }) {
                kind = .toolResult
            } else if let text = texts.first {
                kind = Self.kind(ofText: text)
            } else {
                kind = .prompt
            }
        }

        private static func kind(ofText text: String) -> Kind {
            if text.hasPrefix("[Request interrupted") { return .interrupt }
            if text.hasPrefix("<command-name>") || text.hasPrefix("<local-command") { return .localCommand }
            return .prompt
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
