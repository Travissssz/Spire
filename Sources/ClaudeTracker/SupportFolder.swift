import Foundation

/// The app's folder in Application Support, and the one-time move from the
/// app's old name.
///
/// The app was called MyTab before it became Spire. `usage-history.json` keeps
/// days whose transcripts Claude Code has since deleted, so it can't be
/// rebuilt and has to move with the app.
public enum SupportFolder {
    public static let name = "Spire"
    public static let oldName = "MyTab"

    /// Moves files from `MyTab` into `Spire` inside `parent`, then removes
    /// `MyTab` if it's empty. A file already in `Spire` is never overwritten.
    /// Safe to call on every launch. Returns the names of the files it moved.
    @discardableResult
    public static func migrate(in parent: URL = defaultParent) -> [String] {
        let fm = FileManager.default
        let old = parent.appendingPathComponent(oldName)
        let new = parent.appendingPathComponent(name)
        guard let items = try? fm.contentsOfDirectory(atPath: old.path) else { return [] }

        try? fm.createDirectory(at: new, withIntermediateDirectories: true)
        var moved: [String] = []
        for item in items.sorted() {
            let target = new.appendingPathComponent(item)
            guard !fm.fileExists(atPath: target.path) else { continue }
            if (try? fm.moveItem(at: old.appendingPathComponent(item), to: target)) != nil {
                moved.append(item)
            }
        }
        if (try? fm.contentsOfDirectory(atPath: old.path))?.isEmpty == true {
            try? fm.removeItem(at: old)
        }
        return moved
    }

    public static var defaultParent: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
    }
}
