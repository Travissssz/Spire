/// Short one-paragraph previews of copied text for the clipboard tiles.
public enum PreviewText {
    /// Characters shown before the "…". About three lines in a tile.
    public static let defaultLimit = 140

    /// Flattens line breaks into spaces and cuts long text to `limit`
    /// characters with a trailing "…". Only the head of the string is read,
    /// so huge copies stay cheap. Text that is only whitespace shows as
    /// "(whitespace)" so the tile is never blank.
    public static func make(_ text: String, limit: Int = defaultLimit) -> String {
        let head = text.prefix(limit * 4)
        let flat = head
            .split(whereSeparator: \.isNewline)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
        if flat.isEmpty { return "(whitespace)" }
        if flat.count > limit || head.endIndex != text.endIndex {
            return String(flat.prefix(limit)).trimmingCharacters(in: .whitespaces) + "\u{2026}"
        }
        return flat
    }
}
