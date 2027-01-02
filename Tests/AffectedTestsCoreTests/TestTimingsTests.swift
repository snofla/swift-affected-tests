import AffectedTestsCore
import Testing

/// Reading the times of a recorded run from the files `swift test
/// --xunit-output` writes (row 84).
@Suite struct TestTimingsTests {
    @Test func readsEveryTestCaseOfSwiftTestingAndOfXCTest() throws {
        let swiftTesting = try TestTimings(xUnit: Self.swiftTesting)
        #expect(swiftTesting.cases.map(\.classname) == ["CoreTests", "CoreTests.AddTests", "CoreTests.AddTests.Nested", "CoreTests.AddTests"])
        #expect(swiftTesting.cases.map(\.seconds) == [0.300543242, 0.302153333, 0.050480562, 0.200551814])
        let xcTest = try TestTimings(xUnit: Self.xcTest)
        #expect(xcTest.cases == [.init(classname: "CoreTests.LegacyTests", name: "testAdds", seconds: 0.262808721)])
        #expect(swiftTesting.adding(xcTest).cases.count == 5)
    }

    /// The module, the top-level type, nil for a free test, and the
    /// function's name without its parameters.
    @Test func aCaseNamesItsModuleTypeAndFunction() throws {
        let cases = try TestTimings(xUnit: Self.swiftTesting).cases
        #expect(cases.map(\.module) == ["CoreTests", "CoreTests", "CoreTests", "CoreTests"])
        #expect(cases.map(\.topLevelType) == [nil, "AddTests", "AddTests", "AddTests"])
        #expect(cases.map(\.function) == ["freeAdd", "parameterized", "inner", "adds"])
    }

    /// A raw identifier is one component, dots, slashes and parentheses
    /// inside its backticks and all, as xUnit wrote them with Swift 6.2
    /// (row 34).
    @Test func aRawIdentifierIsOneComponent() throws {
        let cases = try TestTimings(xUnit: """
            <testcase classname="CoreTests.`a.b`.`Inner suite`" name="`deep one`()" time="0.1" />
            <testcase classname="CoreTests.Named" name="`f(x)`(value:)" time="0.1" />
            """).cases
        #expect(cases.map(\.topLevelType) == ["`a.b`", "Named"])
        #expect(cases.map(\.testName) == ["`a.b`/`Inner suite`/`deep one`()", "Named/`f(x)`(value:)"])
        #expect(cases.map(\.function) == ["`deep one`", "`f(x)`"])
    }

    @Test func attributesMayBeSingleQuotedAndHoldEntities() throws {
        let timings = try TestTimings(xUnit: "<testcase name='a &amp;lt; &quot;b&quot; &amp; &apos;c&apos; &gt;' time = '1.5' classname='M.T'/>")
        #expect(timings.cases == [.init(classname: "M.T", name: "a &lt; \"b\" & 'c' >", seconds: 1.5)])
    }

    /// A test case without a classname, a name or a valid time is skipped,
    /// and a file with none left is an error.
    @Test func aFileWithNoTestsTimeIsAnError() throws {
        let some = try TestTimings(xUnit: """
            <testcase classname="M.T" name="a()" time="0.5"/>
            <testcase ="orphan" classname="M.T" name="h()" time="0.25"/>
            <testcase classname="M.T" name="b()"/>
            <testcase name="c()" time="1"/>
            <testcase classname="M.T" name="d()" time="soon"/>
            <testcase classname="M.T" name="e()" time="-1"/>
            <testcase classname="M.T" name="f()" time=1/>
            <testcase classname="M.T" name="g()" time="2
            """)
        #expect(some.cases.map(\.name) == ["a()", "h()"])
        #expect(throws: TestTimingsError()) {
            try TestTimings(xUnit: "// swift-tools-version:6.2\n")
        }
    }

    /// What Swift Testing wrote in `swift:6.2`, for a suite, a nested suite,
    /// a parameterized test and a free test.
    static let swiftTesting = """
        <?xml version="1.0" encoding="UTF-8"?>
        <testsuites>
          <testsuite name="TestResults" errors="0" tests="4" failures="0" skipped="0" time="0.856174668">
            <testcase classname="CoreTests" name="freeAdd()" time="0.300543242" />
            <testcase classname="CoreTests.AddTests" name="parameterized(x:)" time="0.302153333" />
            <testcase classname="CoreTests.AddTests.Nested" name="inner()" time="0.050480562" />
            <testcase classname="CoreTests.AddTests" name="adds()" time="0.200551814" />
          </testsuite>
        </testsuites>
        """

    /// What XCTest wrote there, with `--parallel`.
    static let xcTest = """
        <?xml version="1.0" encoding="UTF-8"?>

        <testsuites>
        <testsuite name="TestResults" errors="0" tests="1" failures="0" time="0.262808721">
        <testcase classname="CoreTests.LegacyTests" name="testAdds" time="0.262808721">
        </testcase>
        </testsuite>
        </testsuites>
        """
}
