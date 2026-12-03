import Foundation
import IOKit.pwr_mgt
import Testing
@testable import KeepAwake

final class FakeAssertion: PowerAssertionProviding {
    private(set) var heldWithDisplay: Bool?
    private(set) var holdCalls = 0
    var isHeld: Bool { heldWithDisplay != nil }

    func hold(keepDisplayOn: Bool) -> Bool {
        holdCalls += 1
        heldWithDisplay = keepDisplayOn
        return true
    }

    func release() { heldWithDisplay = nil }
}

@Suite("KeepAwakePolicy")
struct KeepAwakePolicyTests {
    let now = Date(timeIntervalSince1970: 1_000)

    @Test func offNeverHolds() {
        #expect(!KeepAwakePolicy.shouldHold(.off, now: now, claudeWorking: true))
    }

    @Test func indefinitelyAlwaysHolds() {
        #expect(KeepAwakePolicy.shouldHold(.indefinitely, now: now, claudeWorking: false))
    }

    @Test func timedHoldsUntilTheEnd() {
        let end = now.addingTimeInterval(60)
        #expect(KeepAwakePolicy.shouldHold(.until(end), now: now, claudeWorking: false))
        #expect(!KeepAwakePolicy.shouldHold(.until(end), now: end, claudeWorking: false))
        #expect(KeepAwakePolicy.expired(.until(end), now: end))
    }

    @Test func remainingCountsDownAndStopsAtZero() {
        let end = now.addingTimeInterval(90)
        #expect(KeepAwakePolicy.remaining(.until(end), now: now) == 90)
        #expect(KeepAwakePolicy.remaining(.until(end), now: end.addingTimeInterval(5)) == 0)
    }

    @Test func remainingIsNilWithoutATimer() {
        #expect(KeepAwakePolicy.remaining(.off, now: now) == nil)
        #expect(KeepAwakePolicy.remaining(.indefinitely, now: now) == nil)
        #expect(KeepAwakePolicy.remaining(.whileClaudeWorks, now: now) == nil)
    }

    @Test func claudeModeFollowsClaude() {
        #expect(KeepAwakePolicy.shouldHold(.whileClaudeWorks, now: now, claudeWorking: true))
        #expect(!KeepAwakePolicy.shouldHold(.whileClaudeWorks, now: now, claudeWorking: false))
    }
}

@Suite("KeepAwakeController")
@MainActor
struct KeepAwakeControllerTests {
    final class Clock { var now = Date(timeIntervalSince1970: 1_000) }

    func make() -> (KeepAwakeController, FakeAssertion, Clock) {
        let fake = FakeAssertion()
        let clock = Clock()
        return (KeepAwakeController(assertion: fake, now: { clock.now }), fake, clock)
    }

    @Test func turningOnAndOffHoldsAndReleases() {
        let (controller, fake, _) = make()
        controller.setMode(.indefinitely)
        #expect(fake.isHeld && controller.isHolding)
        controller.setMode(.off)
        #expect(!fake.isHeld && !controller.isHolding)
    }

    @Test func timedModeTurnsItselfOff() {
        let (controller, fake, clock) = make()
        controller.keepAwake(for: 3600)
        #expect(fake.isHeld)
        clock.now = clock.now.addingTimeInterval(3600)
        controller.update()
        #expect(!fake.isHeld)
        #expect(controller.mode == .off)
    }

    @Test func claudeModeHoldsOnlyWhileWorking() {
        let (controller, fake, _) = make()
        controller.setMode(.whileClaudeWorks)
        #expect(!fake.isHeld)
        controller.setClaudeWorking(true)
        #expect(fake.isHeld)
        controller.setClaudeWorking(false)
        #expect(!fake.isHeld)
    }

    @Test func displayOptionIsPassedThrough() {
        let (controller, fake, _) = make()
        controller.setMode(.indefinitely)
        #expect(fake.heldWithDisplay == false)
        controller.keepDisplayOn = true
        #expect(fake.heldWithDisplay == true)
    }
}

/// Uses the real IOKit assertion and checks macOS lists it for this process,
/// then releases it. Harmless, and it proves the wrapper works.
@Suite("PowerAssertion")
struct PowerAssertionTests {
    /// Names of assertions macOS currently lists for this test process.
    /// (The system-wide status only says whether any assertion of a type is
    /// active, so it can't show ours when another app already holds one.)
    func ownAssertionNames() -> [String] {
        var raw: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&raw) == kIOReturnSuccess,
              let byProcess = raw?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else { return [] }
        let mine = byProcess[NSNumber(value: getpid())] ?? []
        return mine.compactMap { $0[kIOPMAssertionNameKey] as? String }
    }

    @Test func realAssertionIsListedByMacOSAndReleased() {
        let name = "MyTab test \(UUID().uuidString)"
        let assertion = PowerAssertion(reason: name)
        #expect(assertion.hold(keepDisplayOn: false))
        #expect(ownAssertionNames().contains(name))
        assertion.release()
        #expect(!ownAssertionNames().contains(name))
        #expect(!assertion.isHeld)
    }
}

// Bug 13. The 1 hour and 3 hours pills never showed as selected, because
// the controller didn't keep which duration was picked.
@Suite("Timed pill")
@MainActor
struct TimedPillTests {
    @Test func remembersTheChosenDurationUntilTheModeChanges() {
        let controller = KeepAwakeController(assertion: FakeAssertion(), now: { Date(timeIntervalSince1970: 1_000) })
        #expect(controller.timedDuration == nil)
        controller.keepAwake(for: KeepAwakeController.oneHour)
        #expect(controller.timedDuration == KeepAwakeController.oneHour)
        controller.keepAwake(for: KeepAwakeController.threeHours)
        #expect(controller.timedDuration == KeepAwakeController.threeHours)
        controller.setMode(.indefinitely)
        #expect(controller.timedDuration == nil)
    }

    @Test func forgetsTheDurationWhenTheTimerRunsOut() {
        var clock = Date(timeIntervalSince1970: 1_000)
        let controller = KeepAwakeController(assertion: FakeAssertion(), now: { clock })
        controller.keepAwake(for: 3600)
        clock = clock.addingTimeInterval(3600)
        controller.update()
        #expect(controller.mode == .off)
        #expect(controller.timedDuration == nil)
    }
}
