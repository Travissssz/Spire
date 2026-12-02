import Testing
@testable import Mixer

@Suite("SessionPlanner")
struct SessionPlannerTests {
    let quiet = MixSettings(volume: 0.5)

    @Test func untouchedAppsGetNoTap() {
        let plan = SessionPlanner.plan(present: ["chrome": [1, 2]], settings: [:], running: [:])
        #expect(plan.isEmpty)
    }

    @Test func unchangedSettingsGetNoTap() {
        let plan = SessionPlanner.plan(present: ["chrome": [1]], settings: ["chrome": .unchanged], running: [:])
        #expect(plan.isEmpty)
    }

    @Test func adjustedAppGetsTapCoveringAllItsProcesses() {
        let plan = SessionPlanner.plan(present: ["chrome": [1, 2]], settings: ["chrome": quiet], running: [:])
        #expect(plan == .init(start: ["chrome": [1, 2]]))
    }

    @Test func runningTapWithSameProcessesIsLeftAlone() {
        let plan = SessionPlanner.plan(present: ["chrome": [1, 2]], settings: ["chrome": quiet], running: ["chrome": [1, 2]])
        #expect(plan.isEmpty)
    }

    @Test func newHelperProcessRebuildsTap() {
        let plan = SessionPlanner.plan(present: ["chrome": [1, 2, 3]], settings: ["chrome": quiet], running: ["chrome": [1, 2]])
        #expect(plan == .init(stop: ["chrome"], start: ["chrome": [1, 2, 3]]))
    }

    @Test func resetToUnchangedStopsTap() {
        let plan = SessionPlanner.plan(present: ["chrome": [1]], settings: [:], running: ["chrome": [1]])
        #expect(plan == .init(stop: ["chrome"]))
    }

    @Test func quitAppStopsTap() {
        let plan = SessionPlanner.plan(present: [:], settings: ["zoom": quiet], running: ["zoom": [7]])
        #expect(plan == .init(stop: ["zoom"]))
    }

    @Test func outputDeviceChangeRebuildsEveryTap() {
        let plan = SessionPlanner.plan(
            present: ["chrome": [1], "zoom": [7]],
            settings: ["chrome": quiet, "zoom": quiet],
            running: ["chrome": [1], "zoom": [7]],
            rebuildAll: true
        )
        #expect(plan == .init(stop: ["chrome", "zoom"], start: ["chrome": [1], "zoom": [7]]))
    }

    @Test func appWithNoProcessesIsIgnored() {
        let plan = SessionPlanner.plan(present: ["zoom": []], settings: ["zoom": quiet], running: [:])
        #expect(plan.isEmpty)
    }
}
