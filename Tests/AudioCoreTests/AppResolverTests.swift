import Darwin
import Testing
@testable import AudioCore

/// Fake process table. Paths and pids mirror what was seen on a real Mac.
struct FakeLookup: ProcessLookup {
    var responsible: [pid_t: pid_t] = [:]
    var regular: [pid_t: (String, String)] = [:]
    var paths: [pid_t: String] = [:]
    var bundles: [String: (String, String)] = [:]

    func responsiblePID(for pid: pid_t) -> pid_t? { responsible[pid] }
    func regularApp(pid: pid_t) -> (bundleID: String, name: String)? { regular[pid].map { ($0.0, $0.1) } }
    func executablePath(pid: pid_t) -> String? { paths[pid] }
    func bundleInfo(atPath path: String) -> (bundleID: String, name: String)? { bundles[path].map { ($0.0, $0.1) } }
}

func process(pid: pid_t, bundleID: String?) -> AudioProcess {
    AudioProcess(id: UInt32(pid), pid: pid, bundleID: bundleID, isPlaying: true)
}

@Suite("AppResolver")
struct AppResolverTests {
    @Test func chromeHelperResolvesToChrome() {
        let lookup = FakeLookup(responsible: [1618: 690], regular: [690: ("com.google.Chrome", "Google Chrome")])
        let id = AppResolver.identity(for: process(pid: 1618, bundleID: "com.google.Chrome.helper"), lookup: lookup)
        #expect(id == AppIdentity(key: "com.google.Chrome", name: "Google Chrome"))
    }

    @Test func webKitAudioProcessResolvesToSafari() {
        let lookup = FakeLookup(responsible: [76794: 76779], regular: [76779: ("com.apple.Safari", "Safari")])
        let id = AppResolver.identity(for: process(pid: 76794, bundleID: "com.apple.WebKit.GPU"), lookup: lookup)
        #expect(id == AppIdentity(key: "com.apple.Safari", name: "Safari"))
    }

    @Test func helperFallsBackToOutermostAppWhenNoResponsibleLookup() {
        let lookup = FakeLookup(
            paths: [29066: "/Applications/Microsoft Teams.app/Contents/Helpers/Microsoft Teams WebView.app/Contents/MacOS/Helper"],
            bundles: ["/Applications/Microsoft Teams.app": ("com.microsoft.teams2", "Microsoft Teams")]
        )
        let id = AppResolver.identity(for: process(pid: 29066, bundleID: "com.microsoft.teams2.helper"), lookup: lookup)
        #expect(id == AppIdentity(key: "com.microsoft.teams2", name: "Microsoft Teams"))
    }

    @Test func appExtensionResolvesToItsApp() {
        let lookup = FakeLookup(
            responsible: [1346: 1346],
            paths: [1346: "/Applications/WhatsApp.app/Contents/PlugIns/ServiceExtension.appex/Contents/MacOS/ServiceExtension"],
            bundles: ["/Applications/WhatsApp.app": ("net.whatsapp.WhatsApp", "WhatsApp")]
        )
        let id = AppResolver.identity(for: process(pid: 1346, bundleID: "net.whatsapp.WhatsApp.ServiceExtension"), lookup: lookup)
        #expect(id == AppIdentity(key: "net.whatsapp.WhatsApp", name: "WhatsApp"))
    }

    @Test func unknownProcessFallsBackToBundleID() {
        let id = AppResolver.identity(for: process(pid: 522, bundleID: "com.apple.audiomxd"), lookup: FakeLookup())
        #expect(id == AppIdentity(key: "com.apple.audiomxd", name: "com.apple.audiomxd"))
    }

    @Test func processWithNothingKnownFallsBackToPid() {
        let id = AppResolver.identity(for: process(pid: 627, bundleID: nil), lookup: FakeLookup())
        #expect(id == AppIdentity(key: "pid.627", name: "Process 627"))
    }

    @Test(arguments: [
        ("/Applications/Google Chrome.app/Contents/Frameworks/Helper.app/Contents/MacOS/Helper", "/Applications/Google Chrome.app"),
        ("/System/Library/Frameworks/WebKit.framework/XPCServices/com.apple.WebKit.GPU.xpc/Contents/MacOS/com.apple.WebKit.GPU", nil),
        ("/usr/libexec/audiomxd", nil),
        ("/private/var/folders/x/Google Chrome.app.bundle/Contents/MacOS/Google Chrome", nil),
    ] as [(String, String?)])
    func outermostAppBundle(path: String, expected: String?) {
        #expect(AppResolver.outermostAppBundle(inPath: path) == expected)
    }

    @Test func realLookupResolvesThisTestProcessWithoutCrashing() {
        let pid = getpid()
        let lookup = SystemProcessLookup()
        #expect(lookup.executablePath(pid: pid) != nil)
        _ = lookup.responsiblePID(for: pid)
    }
}
