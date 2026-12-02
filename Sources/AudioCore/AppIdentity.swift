import AppKit
import Darwin

/// The app a sound belongs to, as the user thinks of it, such as "Google Chrome"
/// rather than "com.google.Chrome.helper".
public struct AppIdentity: Hashable, Sendable {
    /// Stable key used to group processes and save settings. Usually the owning
    /// app's bundle ID.
    public let key: String
    public let name: String
}

/// What the resolver needs to know about a running process. Real lookups come
/// from `SystemProcessLookup`. Tests pass a fake.
public protocol ProcessLookup {
    /// The process macOS holds responsible for `pid`. For example Safari for
    /// its shared WebKit audio process. Nil when unknown.
    func responsiblePID(for pid: pid_t) -> pid_t?
    /// Bundle ID and name of a normal, Dock-visible app. Nil for helpers.
    func regularApp(pid: pid_t) -> (bundleID: String, name: String)?
    func executablePath(pid: pid_t) -> String?
    /// Bundle ID and display name of the app bundle at `path`.
    func bundleInfo(atPath path: String) -> (bundleID: String, name: String)?
}

public enum AppResolver {
    /// Works out which app owns an audio process.
    ///
    /// Order of attempts
    /// 1. Ask macOS which process is responsible (maps WebKit helpers to Safari or Teams).
    /// 2. If that owner is a normal app, use its name.
    /// 3. Otherwise use the outermost .app folder in the owner's executable path
    ///    (maps Chrome and Teams helpers, and app extensions, to their app).
    /// 4. Otherwise fall back to the bundle ID, then the pid.
    public static func identity(for process: AudioProcess, lookup: ProcessLookup = SystemProcessLookup()) -> AppIdentity {
        let owner = lookup.responsiblePID(for: process.pid) ?? process.pid
        if let app = lookup.regularApp(pid: owner) {
            return AppIdentity(key: app.bundleID, name: app.name)
        }
        for pid in Set([owner, process.pid]) {
            if let path = lookup.executablePath(pid: pid),
               let bundlePath = outermostAppBundle(inPath: path),
               let info = lookup.bundleInfo(atPath: bundlePath) {
                return AppIdentity(key: info.bundleID, name: info.name)
            }
        }
        if let bundleID = process.bundleID, !bundleID.isEmpty {
            return AppIdentity(key: bundleID, name: bundleID)
        }
        return AppIdentity(key: "pid.\(process.pid)", name: "Process \(process.pid)")
    }

    /// Returns the outermost `.app` folder in a path, or nil if there isn't one.
    /// "/Applications/Google Chrome.app/Contents/Frameworks/Helper.app/Contents/MacOS/Helper"
    /// gives "/Applications/Google Chrome.app".
    public static func outermostAppBundle(inPath path: String) -> String? {
        var result = ""
        for component in path.split(separator: "/", omittingEmptySubsequences: true) {
            result += "/" + component
            if component.hasSuffix(".app") { return result }
        }
        return nil
    }
}

/// Real process lookups using libproc, AppKit and one private libsystem call.
public struct SystemProcessLookup: ProcessLookup {
    public init() {}

    private typealias ResponsibleFunction = @convention(c) (pid_t) -> pid_t

    /// `responsibility_get_pid_responsible_for_pid` is private but has been
    /// stable for years. It's looked up at runtime, so if Apple removes it we
    /// fall back to the path method instead of crashing.
    private static let responsibleFunction: ResponsibleFunction? = {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid") else {
            return nil
        }
        return unsafeBitCast(symbol, to: ResponsibleFunction.self)
    }()

    public func responsiblePID(for pid: pid_t) -> pid_t? {
        guard let function = Self.responsibleFunction else { return nil }
        let owner = function(pid)
        return owner > 0 ? owner : nil
    }

    public func regularApp(pid: pid_t) -> (bundleID: String, name: String)? {
        guard let app = NSRunningApplication(processIdentifier: pid),
              app.activationPolicy == .regular,
              let bundleID = app.bundleIdentifier,
              let name = app.localizedName else { return nil }
        return (bundleID, name)
    }

    public func executablePath(pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        guard length > 0 else { return nil }
        return String(decoding: buffer.prefix(Int(length)).map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    public func bundleInfo(atPath path: String) -> (bundleID: String, name: String)? {
        guard let bundle = Bundle(path: path), let bundleID = bundle.bundleIdentifier else { return nil }
        let name = FileManager.default.displayName(atPath: path)
        return (bundleID, name.hasSuffix(".app") ? String(name.dropLast(4)) : name)
    }
}
