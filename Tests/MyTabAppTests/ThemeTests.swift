import AppKit
import SwiftUI
import Testing
@testable import MyTabApp

@Suite("Theme")
struct ThemeTests {
    @Test func hexColourMatchesClaudeOrange() throws {
        let rgb = try #require(NSColor(Theme.claude).usingColorSpace(.sRGB))
        #expect(Int((rgb.redComponent * 255).rounded()) == 0xD9)
        #expect(Int((rgb.greenComponent * 255).rounded()) == 0x77)
        #expect(Int((rgb.blueComponent * 255).rounded()) == 0x57)
    }

    // The selected tab is saved by raw value, so renaming a case would lose it.
    @Test func tabRawValuesAreStable() {
        #expect(FeatureTab.allCases.map(\.rawValue) == ["mixer", "claude", "awake", "clipboard"])
    }
}
