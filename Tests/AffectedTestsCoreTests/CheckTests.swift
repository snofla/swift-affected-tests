import Foundation
import Testing
@testable import AffectedTestsCore

/// `--check`: what the selector finds in a project, whatever changed, and
/// how the check writes it (row 89).
@Suite struct CheckTests {
    /// Every unit is listed from the root's folder, with its targets, and a
    /// project the tool reads for sure, without a map, passes.
    @Test func aProjectWithoutProblemsPasses() {
        let check = Self.selector().check(source: "swift package describe")
        #expect(check.units == [
            .init(name: "A", kind: "package", directory: ".", targets: ["ACore", "AOther", "APlain", "ACoreTests", "AOtherTests", "APlainTests"]),
            .init(name: "B", kind: "package", directory: "../B", targets: ["BLib", "BOther", "BUtil"]),
            .init(name: "D", kind: "package", directory: "Vendor/D", targets: ["DLib"]),
            .init(name: "C", kind: "package", directory: "../C", targets: ["CLib"]),
        ])
        #expect(check.ambiguities.isEmpty)
        #expect(check.unmatchedPaths == [])
        #expect(check.unusedXCTestCases.isEmpty)
        #expect(check.hiddenInputs.isEmpty)
        #expect(check.passed)
        #expect(check.text.hasSuffix("\nCheck passed: the build graph is read for sure, and everything .affected-tests.json names exists."))
    }

    /// The subgraph is the ambiguous target and every target that depends on
    /// it, directly or not; the test targets that depend on the subgraph are
    /// the ones that run whole, whatever the change.
    @Test func anAmbiguityListsItsSubgraphAndTheTestTargetsThatRunWhole() {
        let ambiguity = Project.Ambiguity(target: "BLib", candidates: ["CLib", "BOther"], reason: "which CLib BLib uses is unknown")
        let project = Project.Model(root: LocalPackagesTests.project.root, units: LocalPackagesTests.project.units, ambiguities: [ambiguity])
        let check = Self.selector(project: project).check(source: "swift package describe")
        #expect(check.ambiguities == [
            .init(target: "BLib", candidates: ["CLib", "BOther"], reason: "which CLib BLib uses is unknown", subgraph: ["ACore", "BLib"], testTargets: ["ACoreTests"]),
        ])
        #expect(!check.passed)
        #expect(check.problems == 1)
        #expect(check.text.hasSuffix("\nCheck failed: 1 ambiguous dependency."))
    }

    /// The map's paths are left unchecked until `checkingPaths` checks them
    /// against the files git tracks; a map without paths has none to check.
    @Test func theMapsPathsAreCheckedAgainstTheTrackedFiles() throws {
        let json = #"{"entries": [{"paths": ["data", "golden/**"], "testTargets": ["ACoreTests"]}]}"#
        let map = try TestMap(json: Data(json.utf8), unit: LocalPackagesTests.project.root, boundary: "/repo")
        let selector = Self.selector(options: .init(testMap: map))
        let check = selector.check(source: "swift package describe")
        #expect(check.unmatchedPaths == nil)
        let checked = selector.checkingPaths(check, trackedFiles: ["app/Packages/A/golden/a.txt", "README.md"], in: "/repo")
        #expect(checked.unmatchedPaths == ["data"])
        #expect(!checked.passed)
        #expect(checked.units == check.units)
        let all = selector.checkingPaths(check, trackedFiles: ["app/Packages/A/golden/a.txt", "app/Packages/A/data/b.txt"], in: "/repo")
        #expect(all.unmatchedPaths == [])
        #expect(all.passed)
    }

    /// A name of the map's `xcTestCases` that matches no class, superclass or
    /// extension of the test targets is a problem.
    @Test func aNameOfXCTestCasesThatMatchesNothingFailsTheCheck() {
        let file = "\(LocalPackagesTests.a)/Tests/ACoreTests/ACoreTests.swift"
        let files = LocalPackagesTests.files.merging([file: "import XCTest\nimport ACore\nfinal class ACoreTests: XCTestCase {\n    func testA() {}\n}\n"]) { _, new in
            new
        }
        let map = TestMap(entries: [], xcTestCases: XCTestCases(["XCTestCase", "Missing*"]))
        let selector = Selector(project: LocalPackagesTests.project, options: .init(testMap: map)) { path in
            files[path].map(TokenScanner.scan)
        }
        let check = selector.check(source: "swift package describe")
        #expect(check.unusedXCTestCases == ["Missing*"])
        #expect(!check.passed)
        #expect(check.text.hasSuffix("\nCheck failed: 1 xcTestCases name that matches nothing."))
    }

    /// A tag of the map's `alwaysRunTags` or `neverSkipTags` that marks no
    /// suite or test is a problem, listed in its section (row 38).
    @Test func aTagThatMarksNothingFailsTheCheck() throws {
        let file = "\(LocalPackagesTests.a)/Tests/ACoreTests/ACoreTests.swift"
        let files = LocalPackagesTests.files.merging([file: "import Testing\nimport ACore\n@Test(.tags(.smoke)) func a() {}\n"]) { _, new in
            new
        }
        let map = TestMap(entries: [], alwaysRunTags: ["smoke", "smok"], neverSkipTags: ["readsFiles"])
        let selector = Selector(project: LocalPackagesTests.project, options: .init(testMap: map)) { path in
            files[path].map(TokenScanner.scan)
        }
        let check = selector.check(source: "swift package describe")
        #expect(check.unusedTags == ["smok", "readsFiles"])
        #expect(check.problems == 2)
        #expect(check.text.contains("\nTags in alwaysRunTags and neverSkipTags of .affected-tests.json that mark no suite or test: 2\n  \"smok\"\n  \"readsFiles\"\n"))
        #expect(check.text.hasSuffix("\nCheck failed: 2 tags that mark nothing."))
        #expect(try check.json().contains(#""unusedTags" : ["#))
        let one = Check(source: "x", units: [], ambiguities: [], unmatchedPaths: [], unusedXCTestCases: [], unusedTags: ["smok"], hiddenInputs: [])
        #expect(one.text.hasSuffix("\nCheck failed: 1 tag that marks nothing."))
    }

    /// A test file with hidden inputs is listed, and is no problem.
    @Test func hiddenInputsAreListedAndDontFailTheCheck() {
        let file = "\(LocalPackagesTests.a)/Tests/ACoreTests/ACoreTests.swift"
        let files = LocalPackagesTests.files.merging([file: "import Testing\nimport ACore\n@Test func a() { _ = #filePath }\n"]) { _, new in
            new
        }
        let selector = Selector(project: LocalPackagesTests.project) { path in
            files[path].map(TokenScanner.scan)
        }
        let check = selector.check(source: "swift package describe")
        #expect(check.hiddenInputs == [.init(file: "Tests/ACoreTests/ACoreTests.swift", macros: ["#filePath"])])
        #expect(check.passed)
    }

    @Test func theTextHasASectionForEachKindOfFinding() {
        #expect(Self.failing.text.components(separatedBy: "\n") == [
            "Project, read with the model in /tmp/model.json:",
            "  . (package A): ACore, ACoreTests",
            "  ../B (package B): no targets",
            "Ambiguous dependencies: 2",
            "  ACore: which Shared ACore uses is unknown",
            "    may depend on: BShared, CShared",
            "    subgraph: ACore, AFeature",
            "    test targets that run whole when a change reaches it: ACoreTests",
            "  AOther: which Other AOther uses is unknown",
            "    may depend on: BOther",
            "    subgraph: AOther",
            "    test targets that run whole when a change reaches it: none",
            "Paths of .affected-tests.json that match no file: 2",
            "  \"data\"",
            "  \"golden/**\"",
            "Names in xcTestCases of .affected-tests.json that match no class or extension: 2",
            "  \"Missing*\"",
            "  \"UI?\"",
            "Tags in alwaysRunTags and neverSkipTags of .affected-tests.json that mark no suite or test: none",
            "Test files with hidden inputs (#filePath or #file, themselves or through another file), which no entry of .affected-tests.json names: 2",
            "  Tests/ACoreTests/Golden.swift: #filePath, #file",
            "  Tests/ACoreTests/Uses.swift: #filePath, through Tests/Support/Files.swift, Tests/Support/More.swift",
            "Check failed: 2 ambiguous dependencies, 2 paths that match no file, 2 xcTestCases names that match nothing.",
        ])
    }

    @Test func theSummaryCountsEachKindOfProblem() {
        let path = Self.failing.with(unmatchedPaths: ["data"])
        #expect(path.text.hasSuffix("\nCheck failed: 2 ambiguous dependencies, 1 path that matches no file, 2 xcTestCases names that match nothing."))
        let unchecked = Self.failing.with(unmatchedPaths: nil)
        #expect(unchecked.text.hasSuffix("\nCheck failed: 2 ambiguous dependencies, 2 xcTestCases names that match nothing."))
        #expect(unchecked.problems == 4)
        let noAmbiguity = Check(source: "x", units: [], ambiguities: [], unmatchedPaths: ["a", "b"], unusedXCTestCases: [], hiddenInputs: [])
        #expect(noAmbiguity.text.hasSuffix("\nCheck failed: 2 paths that match no file."))
        #expect(noAmbiguity.problems == 2)
    }

    @Test func pathsThatWerentCheckedSaySo() {
        let check = Check(source: "x", units: [], ambiguities: [], unmatchedPaths: nil, unusedXCTestCases: [], hiddenInputs: [])
        #expect(check.text.contains("\nPaths of .affected-tests.json that match no file: not checked, since the package is in no git repository\n"))
        #expect(check.passed)
    }

    /// The JSON holds every field, and `passed`; it decodes back to the
    /// check.
    @Test func theJSONHoldsTheCheckAndWhetherItPassed() throws {
        let json = try Self.failing.json()
        #expect(json.contains(#""passed" : false"#))
        #expect(json.contains(#""source" : "the model in /tmp/model.json""#))
        #expect(try JSONDecoder().decode(Check.self, from: Data(json.utf8)) == Self.failing)
        let passing = Check(source: "x", units: [], ambiguities: [], unmatchedPaths: nil, unusedXCTestCases: [], hiddenInputs: [])
        let passed = try passing.json()
        #expect(passed.contains(#""passed" : true"#))
        #expect(!passed.contains("unmatchedPaths"))
        #expect(!passed.contains("unusedTags"))
        #expect(passing.text.contains("\nTags in alwaysRunTags and neverSkipTags of .affected-tests.json that mark no suite or test: none\n"))
    }

    /// A selector on the local packages' project, reading its files.
    static func selector(
        project: Project.Model = LocalPackagesTests.project,
        options: AffectedTestsCore.Selector.Options = .init()
    ) -> AffectedTestsCore.Selector {
        Selector(project: project, options: options) { path in
            LocalPackagesTests.files[path].map(TokenScanner.scan)
        }
    }

    /// A check that finds something of every kind.
    static let failing = Check(
        source: "the model in /tmp/model.json",
        units: [
            .init(name: "A", kind: "package", directory: ".", targets: ["ACore", "ACoreTests"]),
            .init(name: "B", kind: "package", directory: "../B", targets: []),
        ],
        ambiguities: [
            .init(target: "ACore", candidates: ["BShared", "CShared"], reason: "which Shared ACore uses is unknown", subgraph: ["ACore", "AFeature"], testTargets: ["ACoreTests"]),
            .init(target: "AOther", candidates: ["BOther"], reason: "which Other AOther uses is unknown", subgraph: ["AOther"], testTargets: []),
        ],
        unmatchedPaths: ["data", "golden/**"],
        unusedXCTestCases: ["Missing*", "UI?"],
        hiddenInputs: [
            .init(file: "Tests/ACoreTests/Golden.swift", macros: ["#filePath", "#file"]),
            .init(file: "Tests/ACoreTests/Uses.swift", macros: ["#filePath"], through: ["Tests/Support/Files.swift", "Tests/Support/More.swift"]),
        ]
    )
}
