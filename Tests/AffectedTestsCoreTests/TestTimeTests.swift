@testable import AffectedTestsCore
import Testing

/// The time the tests a selection runs took in a recorded run (row 84).
@Suite struct TestTimeTests {
    @Test func aSelectionSumsTheTimesOfItsTypesAndFreeFunctions() {
        let selection = Self.selection([Self.target("CoreTests", types: ["AddTests"], functions: ["freeAdd"])])
        let timed = Self.selector.timing(selection, with: Self.timings)
        // AddTests and its nested suite, and freeAdd, of 4 tests of the
        // package's test targets; Other.Tests is no module of the package.
        #expect(timed.testTime == .init(selected: 1.75, total: 2.25, timedTests: 4, untimed: 0))
        #expect(timed.testTargets == selection.testTargets)
    }

    @Test func runningEverythingTakesEveryTestsTimeAndNothingNone() {
        let all = Selection(runAllReason: "Package.swift changed", changedModules: [], affectedModules: [], testTargets: [], ignoredFiles: [])
        #expect(Self.selector.timing(all, with: Self.timings).testTime == .init(selected: 2.25, total: 2.25, timedTests: 4, untimed: 0))
        #expect(Self.selector.timing(Self.selection([]), with: Self.timings).testTime == .init(selected: 0, total: 2.25, timedTests: 4, untimed: 0))
    }

    @Test func aWholeTargetTakesAllOfItsTests() {
        let selection = Self.selection([Self.target("UITests", all: true)])
        #expect(Self.selector.timing(selection, with: Self.timings).testTime?.selected == 0.5)
    }

    /// A type, a free function, or a whole target the timings have nothing
    /// for is counted, so that a stale file shows.
    @Test func whatTheTimingsDontListIsCounted() {
        let selection = Self.selection([
            Self.target("CoreTests", types: ["AddTests", "NewTests"], functions: ["freeAdd", "freeNew"]),
            Self.target("SlowTests", all: true),
        ])
        #expect(Self.selector.timing(selection, with: Self.timings).testTime?.untimed == 3)
    }

    /// A suite or a test that the map names takes its own tests' time, and
    /// one the timings have nothing for is counted (row 66).
    @Test func aNamedTestTakesItsOwnTime() {
        let nested = Self.selection([Self.target("CoreTests", tests: ["AddTests/Nested"])])
        #expect(Self.selector.timing(nested, with: Self.timings).testTime == .init(selected: 0.25, total: 2.25, timedTests: 4, untimed: 0))
        let single = Self.selection([Self.target("CoreTests", tests: ["AddTests/adds()", "AddTests/removed()"])])
        #expect(Self.selector.timing(single, with: Self.timings).testTime == .init(selected: 1, total: 2.25, timedTests: 4, untimed: 1))
    }

    /// The counting and the check of the map's paths keep the time.
    @Test func theTimeIsKeptByTheStepsAfterIt() {
        let timed = Self.selector.timing(Self.selection([]), with: Self.timings)
        #expect(Self.selector.counting(timed).testTime == timed.testTime)
        #expect(Self.selector.checkingPaths(timed, trackedFiles: [], in: "/", changedFiles: []).testTime == timed.testTime)
    }

    @Test func theExplanationSaysTheTimeAndWhatHasNone() {
        let time = Selection.TestTime(selected: 48.24, total: 50.06, timedTests: 1119, untimed: 0)
        #expect(Self.selection([], time: time).testTimeLine == "Test time selected: 48.2 of 50.1 s, summed over 1,119 timed tests")
        let small = Selection.TestTime(selected: 0.004, total: 2.184, timedTests: 264, untimed: 2)
        #expect(Self.selection([], time: small).testTimeLine == "Test time selected: 0.00 of 2.18 s, summed over 264 timed tests; 2 selected suites or tests have no time there")
        #expect(Self.selection([], time: small).explanation.contains("Test time selected: 0.00 of 2.18 s"))
        #expect(Self.selection([]).testTimeLine == nil)
    }

    static func target(_ name: String, all: Bool = false, types: [String] = [], functions: [String] = [], tests: [String]? = nil) -> Selection.TestTargetSelection {
        Selection.TestTargetSelection(target: name, moduleName: name, all: all, types: types, functions: functions, tests: tests, reasons: [])
    }

    static func selection(_ testTargets: [Selection.TestTargetSelection], time: Selection.TestTime? = nil) -> Selection {
        Selection(runAllReason: nil, changedModules: ["Core"], affectedModules: ["Core"], testTargets: testTargets, ignoredFiles: [], testTime: time)
    }

    static let timings = TestTimings(cases: [
        .init(classname: "CoreTests.AddTests", name: "adds()", seconds: 1),
        .init(classname: "CoreTests.AddTests.Nested", name: "inner()", seconds: 0.25),
        .init(classname: "CoreTests", name: "freeAdd()", seconds: 0.5),
        .init(classname: "UITests.Screens", name: "testScreens", seconds: 0.5),
        .init(classname: "Other.Tests", name: "elsewhere()", seconds: 9),
    ])

    static let selector = Selector(project: Project.Model(root: Self.unit), scanner: TokenScanner.self) { _ in nil }

    static let unit = Project.Unit(
        directory: "/pkg",
        targets: [
            .init(name: "Core", moduleName: "Core", kind: .library, directory: "/pkg/Sources/Core", sources: [], dependencies: []),
            .init(name: "CoreTests", moduleName: "CoreTests", kind: .test, directory: "/pkg/Tests/CoreTests", sources: [], dependencies: ["Core"]),
            .init(name: "UITests", moduleName: "UITests", kind: .test, directory: "/pkg/Tests/UITests", sources: [], dependencies: []),
            .init(name: "SlowTests", moduleName: "SlowTests", kind: .test, directory: "/pkg/Tests/SlowTests", sources: [], dependencies: []),
        ]
    )
}
