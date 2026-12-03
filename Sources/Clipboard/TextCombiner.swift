import Foundation

/// Combines several copied texts into one. If every text is a JSON object or array, the result is one merged JSON
/// document (so apps that read pasted JSON, like Arrows.app, accept it). Otherwise the texts are joined with newlines.
public enum TextCombiner {
    public static func combine(_ texts: [String]) -> String {
        if texts.count > 1, let merged = mergedJSON(texts) { return merged }
        return texts.joined(separator: "\n")
    }

    // Objects merge key by key: arrays are appended (identical entries are skipped), objects merge recursively,
    // and for any other clash the oldest value wins. Several top-level arrays are appended.
    private static func mergedJSON(_ texts: [String]) -> String? {
        var parsed: [Any] = []
        for text in texts {
            guard
                let data = text.data(using: .utf8),
                let value = try? JSONSerialization.jsonObject(with: data),
                value is [String: Any] || value is [Any]
            else { return nil }
            parsed.append(value)
        }
        var result = parsed[0]
        for next in parsed.dropFirst() {
            guard let combined = merge(result, next) else { return nil }
            result = combined
        }
        guard
            let out = try? JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys]),
            let string = String(data: out, encoding: .utf8)
        else { return nil }
        return string
    }

    /// Nil only when the two top-level values are different kinds (object vs array).
    private static func merge(_ a: Any, _ b: Any) -> Any? {
        switch (a, b) {
        case let (a as [String: Any], b as [String: Any]): return mergeObjects(a, b)
        case let (a as [Any], b as [Any]): return mergeArrays(a, b)
        default: return nil
        }
    }

    private static func mergeObjects(_ a: [String: Any], _ b: [String: Any]) -> [String: Any] {
        var result = a
        for (key, value) in b {
            guard let existing = result[key] else { result[key] = value; continue }
            if let combined = merge(existing, value) { result[key] = combined }
        }
        return result
    }

    private static func mergeArrays(_ a: [Any], _ b: [Any]) -> [Any] {
        var result = a
        for value in b where !result.contains(where: { ($0 as AnyObject).isEqual(value) }) {
            result.append(value)
        }
        return result
    }
}
