@testable import AffectedTestsCore
import AffectedTestsSyntax
import Foundation
import Testing

/// What an entry of the map selects when its `tests` names a suite or a
/// test, as `swift test list` names them (row 66), for each scanner. The
/// filters are the ones row 66 ran with `swift test` on Swift 6.2.
@Suite struct NamedTestsTests {
    @Test(arguments: Scanner.allCases)
    func aSuiteRunsAsAType(scanner: Scanner) throws {
        let target = try Self.select(naming: ["KitTests.OutputTests"], scanner: scanner)
        #expect(target.types == ["OutputTests"])
        #expect(target.tests == nil)
        #expect(target.filterAlternatives == [#"^KitTests\.(?:OutputTests)/"#])
        #expect(target.reasons == [#"KitTests.OutputTests: golden/a.txt changed, which .affected-tests.json maps with "golden" to it"#])
    }

    @Test(arguments: Scanner.allCases)
    func aTestInASuiteRunsAlone(scanner: Scanner) throws {
        let target = try Self.select(naming: ["KitTests.OutputTests/hardCase()", "KitTests.OutputTests/sized(value:)"], scanner: scanner)
        #expect(target.types.isEmpty)
        #expect(target.tests == ["OutputTests/hardCase()", "OutputTests/sized(value:)"])
        #expect(target.filterAlternatives == [#"^KitTests\.(?:OutputTests/hardCase\(\)|OutputTests/sized\(value:\))(?:/|$)"#])
        #expect(target.explanation[0] == "KitTests: OutputTests/hardCase(), OutputTests/sized(value:)")
    }

    @Test(arguments: Scanner.allCases)
    func aNestedSuiteAndItsTestRunAlone(scanner: Scanner) throws {
        let target = try Self.select(naming: ["KitTests.OutputTests/Inner", "KitTests.OutputTests/Inner/deep()"], scanner: scanner)
        #expect(target.tests == ["OutputTests/Inner", "OutputTests/Inner/deep()"])
        #expect(target.filterAlternatives == [#"^KitTests\.(?:OutputTests/Inner|OutputTests/Inner/deep\(\))(?:/|$)"#])
    }

    @Test(arguments: Scanner.allCases)
    func aFreeTestRunsAsAFunction(scanner: Scanner) throws {
        let target = try Self.select(naming: ["KitTests.freeCheck()"], scanner: scanner)
        #expect(target.functions == ["freeCheck"])
        #expect(target.filterAlternatives == [#"^KitTests\.(?:freeCheck)\("#])
    }

    @Test(arguments: Scanner.allCases)
    func anXCTestMethodRunsAlone(scanner: Scanner) throws {
        let target = try Self.select(naming: ["KitTests.LegacyTests/testHard"], scanner: scanner)
        #expect(target.tests == ["LegacyTests/testHard"])
        #expect(target.filterAlternatives == [#"^KitTests\.(?:LegacyTests/testHard)(?:/|$)"#])
    }

    /// A name the target doesn't declare is an error, rather than a filter
    /// that selects nothing without a word.
    @Test(arguments: Scanner.allCases)
    func aNameTheTargetDoesNotDeclareIsAnError(scanner: Scanner) throws {
        for name in ["KitTests.OutputTests/hardKase()", "KitTests.OutputTests/sized()", "KitTests.Inner", "KitTests.LegacyTests/testHard()"] {
            let selector = try Self.selector(naming: [name], scanner: scanner)
            let expected = TestMapError("tests: \"\(name)\" is no suite or test that KitTests declares; name it as swift test list does")
            #expect(throws: expected) {
                try selector.checkNamedTests()
            }
        }
        let declared = try Self.selector(naming: ["KitTests.OutputTests/Inner", "KitTests.freeCheck()", "KitTests.LegacyTests"], scanner: scanner)
        try declared.checkNamedTests()
    }

    /// The count takes each named test once, and none twice where its suite
    /// runs too.
    @Test(arguments: Scanner.allCases)
    func theCountTakesEachNamedTestOnce(scanner: Scanner) throws {
        let selector = try Self.selector(naming: ["KitTests.OutputTests/hardCase()", "KitTests.OutputTests/Inner"], scanner: scanner)
        let single = selector.counting(selector.select(changedFiles: ["/pkg/golden/a.txt"]))
        #expect(single.testDeclarations == Selection.TestDeclarationCount(selected: 3, total: 7))
        let withSuite = try Self.selector(naming: ["KitTests.OutputTests", "KitTests.OutputTests/hardCase()"], scanner: scanner)
        let counted = withSuite.counting(withSuite.select(changedFiles: ["/pkg/golden/a.txt"]))
        #expect(counted.testDeclarations == Selection.TestDeclarationCount(selected: 5, total: 7))
    }

    /// When the whole target runs, the named tests add nothing to its filter.
    @Test(arguments: Scanner.allCases)
    func theWholeTargetLeavesOutTheNamedTests(scanner: Scanner) throws {
        let json = #"{"entries": [{"paths": ["golden"], "tests": ["KitTests.OutputTests/hardCase()"]}, {"paths": ["golden"], "testTargets": ["KitTests"]}]}"#
        let selector = try Self.selector(json: json, scanner: scanner)
        let s = selector.select(changedFiles: ["/pkg/golden/a.txt"])
        #expect(s.testTargets[0].all)
        #expect(s.testTargets[0].tests == nil)
        #expect(s.filterRegex == #"^KitTests\."#)
    }

    @Test(arguments: Scanner.allCases)
    func jsonListsTheNamedTestsOnlyWhenThereAreAny(scanner: Scanner) throws {
        let named = try Self.selector(naming: ["KitTests.OutputTests/hardCase()"], scanner: scanner).select(changedFiles: ["/pkg/golden/a.txt"])
        let suite = try Self.selector(naming: ["KitTests.OutputTests"], scanner: scanner).select(changedFiles: ["/pkg/golden/a.txt"])
        #expect(try Self.targetObject(of: named)["tests"] as? [String] == ["OutputTests/hardCase()"])
        #expect(try Self.targetObject(of: suite)["tests"] == nil)
        #expect(try JSONDecoder().decode(Selection.self, from: Data(named.json().utf8)) == named)
    }

    /// The first test target of `selection`'s JSON.
    static func targetObject(of selection: Selection) throws -> [String: Any] {
        let object = try JSONSerialization.jsonObject(with: Data(selection.json().utf8)) as? [String: Any]
        let targets = try #require(object?["testTargets"] as? [[String: Any]])
        return try #require(targets.first)
    }

    /// The selection in `KitTests` when `golden/a.txt` changes, and the
    /// map's entry maps `golden` to `names`.
    static func select(naming names: [String], scanner: Scanner) throws -> Selection.TestTargetSelection {
        let selection = try Self.selector(naming: names, scanner: scanner).select(changedFiles: ["/pkg/golden/a.txt"])
        #expect(selection.testTargets.count == 1)
        return try #require(selection.testTargets.first)
    }

    /// A selector whose map's entry maps `golden` to `names`.
    static func selector(naming names: [String], scanner: Scanner) throws -> AffectedTestsCore.Selector {
        let tests = names.map { "\"\($0)\"" }.joined(separator: ", ")
        return try Self.selector(json: #"{"entries": [{"paths": ["golden"], "tests": [\#(tests)]}]}"#, scanner: scanner)
    }

    /// A selector of `unit`, with the map `json`, whose files `scanner` reads.
    static func selector(json: String, scanner: Scanner) throws -> AffectedTestsCore.Selector {
        let map = try TestMap(json: Data(json.utf8), unit: Self.unit, boundary: "/pkg")
        return AffectedTestsCore.Selector(project: Project.Model(root: Self.unit), options: .init(testMap: map)) { path in
            Self.files[path].map(scanner.scan)
        }
    }

    static let unit = Project.Unit(
        directory: "/pkg",
        targets: [
            .init(name: "Kit", moduleName: "Kit", kind: .library, directory: "/pkg/Sources/Kit", sources: ["/pkg/Sources/Kit/Kit.swift"], dependencies: []),
            .init(
                name: "KitTests",
                moduleName: "KitTests",
                kind: .test,
                directory: "/pkg/Tests/KitTests",
                sources: Self.files.keys.sorted(),
                dependencies: ["Kit"]
            ),
        ]
    )

    /// Seven tests: five in `OutputTests`, two of them in `Inner`, a free
    /// one, and an XCTest method.
    static let files: [String: String] = [
        "/pkg/Tests/KitTests/OutputTests.swift": """
            import Testing
            @Suite struct OutputTests {
                @Test func hardCase() {}
                @Test func hardCaseTwo() {}
                @Test(arguments: [1, 2]) func sized(value: Int) {}
                @Suite struct Inner {
                    @Test func deep() {}
                }
            }
            extension OutputTests.Inner {
                @Test func extended() {}
            }
            @Test func freeCheck() {}
            """,
        "/pkg/Tests/KitTests/LegacyTests.swift": """
            import XCTest
            final class LegacyTests: XCTestCase {
                func testHard() {}
            }
            """,
    ]
}
