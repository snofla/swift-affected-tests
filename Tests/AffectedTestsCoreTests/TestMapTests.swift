@testable import AffectedTestsCore
import Foundation
import TestSupport
import Testing

/// Reading a package's `.affected-tests.json` (row 53).
@Suite struct TestMapTests {
    @Test func aMapReadsTestTargetsAndTestFiles() throws {
        let map = try self.map("""
            {"entries": [
                {"paths": ["../golden/**", "data"], "testTargets": ["CoreTests"], "testFiles": ["Tests/CoreTests/CoreTests.swift"]}
            ]}
            """)
        let patterns = [
            try PathPattern("../golden/**", root: "/repo/pkg", boundary: "/repo"),
            try PathPattern("data", root: "/repo/pkg", boundary: "/repo"),
        ]
        let tests = [
            TestMap.Test(target: "CoreTests", file: nil),
            TestMap.Test(target: "CoreTests", file: "/repo/pkg/Tests/CoreTests/CoreTests.swift"),
        ]
        #expect(map == TestMap(entries: [TestMap.Entry(patterns: patterns, tests: tests)]))
    }

    @Test func aTestTargetPatternSelectsEveryTestTargetItMatches() throws {
        let map = try self.map(#"{"entries": [{"paths": ["data"], "testTargets": ["*Tests", "Core?ests"]}]}"#)
        #expect(map.entries[0].tests == [
            TestMap.Test(target: "CoreTests", file: nil),
            TestMap.Test(target: "FeatureTests", file: nil),
        ])
    }

    @Test(arguments: ["Tests/*/*.swift", "Tests/**", "Tests"])
    func aTestFilePatternSelectsEverySwiftFileItMatches(pattern: String) throws {
        let map = try self.map(#"{"entries": [{"paths": ["data"], "testFiles": ["\#(pattern)"]}]}"#)
        #expect(map.entries[0].tests == [
            TestMap.Test(target: "CoreTests", file: "/repo/pkg/Tests/CoreTests/CoreTests.swift"),
            TestMap.Test(target: "FeatureTests", file: "/repo/pkg/Tests/FeatureTests/FeatureTests.swift"),
            TestMap.Test(target: "FeatureTests", file: "/repo/pkg/Tests/FeatureTests/Fixtures.swift"),
        ])
    }

    @Test func aTestThatTwoPatternsMatchIsSelectedOnce() throws {
        let map = try self.map(#"{"entries": [{"paths": ["data"], "testTargets": ["Feature*", "*Tests"], "testFiles": ["Tests/CoreTests", "Tests/*/CoreTests.swift"]}]}"#)
        #expect(map.entries[0].tests == [
            TestMap.Test(target: "FeatureTests", file: nil),
            TestMap.Test(target: "CoreTests", file: nil),
            TestMap.Test(target: "CoreTests", file: "/repo/pkg/Tests/CoreTests/CoreTests.swift"),
        ])
    }

    @Test func entriesMatchingAPathAreTheEntriesThatCoverIt() throws {
        let map = try self.map("""
            {"entries": [
                {"paths": ["data"], "testTargets": ["CoreTests"]},
                {"paths": ["../golden"], "testFiles": ["Tests/CoreTests/CoreTests.swift"]}
            ]}
            """)
        let golden = try PathPattern("../golden", root: "/repo/pkg", boundary: "/repo")
        #expect(map.matches(of: "/repo/golden/a.txt") == [TestMap.Match(entry: map.entries[1], pattern: golden)])
        #expect(map.matches(of: "/repo/pkg/data/a.txt").map(\.entry) == [map.entries[0]])
        #expect(map.matches(of: "/repo/pkg/Sources/Core/Core.swift").isEmpty)
        #expect(map.entries[0].matches("/repo/pkg/data"))
        #expect(map.entries[0].pattern(matching: "/repo/pkg/data/a.txt")?.text == "data")
        #expect(map.entries[0].pattern(matching: "/repo/golden/a.txt") == nil)
        #expect(TestMap.empty.matches(of: "/repo/pkg/data").isEmpty)
        #expect(map.covers("/repo/pkg/../golden/a.txt"))
        #expect(!map.covers("/repo/pkg/Sources/Core/Core.swift"))
    }

    @Test(arguments: [
        ("not json", "not valid JSON"),
        ("", "not valid JSON"),
        ("[]", #"it must be a JSON object, such as {"entries": []}"#),
        (#"{"entries": 5}"#, "entries must be a list of objects"),
        (#"{"entries": [5]}"#, "entry 1 must be an object"),
        (#"{"entries": [{"paths": "data", "testTargets": ["CoreTests"]}]}"#, "entry 1: paths must be a list of strings"),
        (#"{"entries": [{"paths": ["data", 3], "testTargets": ["CoreTests"]}]}"#, "entry 1: paths must be a list of strings"),
        (#"{"entries": [{"paths": null, "testTargets": ["CoreTests"]}]}"#, "entry 1: paths must be a list of strings"),
        (#"{"entries": [{"paths": ["data"], "testFiles": "Tests"}]}"#, "entry 1: testFiles must be a list of strings"),
        (#"{"entries": [{"paths": ["data"], "testTargets": ["CoreTests"]}, {"testTargets": ["CoreTests"]}]}"#, "entry 2 needs paths, and testTargets, testFiles or tests"),
        (#"{"entries": [{"paths": [], "testTargets": ["CoreTests"]}]}"#, "entry 1 needs paths, and testTargets, testFiles or tests"),
        (#"{"entries": [{"paths": ["data"], "testTargets": []}]}"#, "entry 1 needs paths, and testTargets, testFiles or tests"),
        (#"{"entries": [{"paths": ["data"], "testTargets": ["Core"]}]}"#, "\"Core\" matches no test target"),
        (#"{"entries": [{"paths": ["data"], "testTargets": ["Missing"]}]}"#, "\"Missing\" matches no test target"),
        (#"{"entries": [{"paths": ["data"], "testFiles": ["Sources/Core/Core.swift"]}]}"#, "\"Sources/Core/Core.swift\" matches no Swift file of a test target"),
        (#"{"entries": [{"paths": ["../../x"], "testTargets": ["CoreTests"]}]}"#, "the path \"../../x\" leads out of /repo"),
        (#"{"entries": [{"paths": ["data"], "testFiles": ["../pkg2/Tests/A.swift"]}]}"#, "the path \"../pkg2/Tests/A.swift\" leads out of /repo/pkg"),
        (#"{"entries": [{"paths": ["data"], "testFiles": ["Tests/FeatureTests/*.json"]}]}"#, "\"Tests/FeatureTests/*.json\" matches no Swift file of a test target"),
        (#"{"entries": [{"paths": ["data"], "testTargets": ["Tests/*"]}]}"#, "\"Tests/*\" matches no test target"),
        (#"{"entrys": [{"paths": ["data"], "testTargets": ["CoreTests"]}]}"#, "the map holds the unknown key \"entrys\"; its keys are alwaysRunTags, entries, neverSkipTags, unaffectedPaths and xcTestCases"),
        (#"{"unaffectedPaths": "*.md"}"#, "unaffectedPaths must be a list of strings"),
        (#"{"unaffectedPaths": ["/etc"]}"#, "the path \"/etc\" isn't relative to the package"),
        (#"{"unaffectedPaths": ["../../x"]}"#, "the path \"../../x\" leads out of /repo"),
        (#"{"entries": [{"paths": ["data"], "testTarget": ["CoreTests"]}]}"#, "an entry holds the unknown key \"testTarget\"; its keys are paths, testTargets, testFiles and tests"),
        (#"{"xcTestCases": ["Kit.BaseCase"]}"#, "xcTestCases: \"Kit.BaseCase\" is no class name"),
        (#"{"xcTestCases": [""]}"#, "xcTestCases: \"\" is no class name"),
        (#"{"xcTestCases": "BaseCase"}"#, "xcTestCases must be a list of strings"),
        (#"{"xcTestCases": [null]}"#, "xcTestCases must be a list of strings"),
        (#"{"alwaysRunTags": "smoke"}"#, "alwaysRunTags must be a list of strings"),
        (#"{"alwaysRunTags": [".smoke"]}"#, "alwaysRunTags: \".smoke\" is no tag name; write it as .tags(...) does, without the leading dot, as \"smoke\" for .tags(.smoke)"),
        (#"{"neverSkipTags": ["Area..parsing"]}"#, "neverSkipTags: \"Area..parsing\" is no tag name"),
        (#"{"neverSkipTags": [""]}"#, "neverSkipTags: \"\" is no tag name"),
        (#"{"neverSkipTags": ["reads files"]}"#, "neverSkipTags: \"reads files\" is no tag name"),
        (#"{"entries": [{"paths": ["data"], "tests": "CoreTests.AddTests"}]}"#, "entry 1: tests must be a list of strings"),
        (#"{"entries": [{"paths": ["data"], "tests": ["CoreTests"]}]}"#, "tests: \"CoreTests\" is no test's name; name it as swift test list does, as CoreTests.OutputTests/hardCase()"),
        (#"{"entries": [{"paths": ["data"], "tests": [".AddTests"]}]}"#, "tests: \".AddTests\" is no test's name"),
        (#"{"entries": [{"paths": ["data"], "tests": ["CoreTests.AddTests//adds()"]}]}"#, "tests: \"CoreTests.AddTests//adds()\" is no test's name"),
        (#"{"entries": [{"paths": ["data"], "tests": ["CoreTests.AddTests/"]}]}"#, "tests: \"CoreTests.AddTests/\" is no test's name"),
        (#"{"entries": [{"paths": ["data"], "tests": ["Core.AddTests"]}]}"#, "tests: \"Core.AddTests\" names no test target: Core is no test target's module"),
    ])
    func aMapThatCannotBeReadSaysWhy(json: String, reason: String) {
        #expect {
            try self.map(json)
        } throws: { error in
            (error as? TestMapError)?.description.hasPrefix(".affected-tests.json: \(reason)") == true
        }
    }

    /// A file that isn't JSON says so, and no more on Linux, whose decoder
    /// gives no position; on macOS it says where, as the decoder does
    /// (row 81).
    @Test func aFileThatIsNotJSONSaysSoAndWhereThePlatformKnows() {
        let error = #expect(throws: TestMapError.self) {
            try self.map(#"{"entries":[}"#)
        }
        #if os(Linux)
        #expect(error?.description == ".affected-tests.json: not valid JSON")
        #else
        #expect(error?.description.hasPrefix(".affected-tests.json: not valid JSON: ") == true)
        #endif
    }

    /// An entry is numbered from 1 by its index in the coding path, and a
    /// path that holds none, which no decoder gives, names the first (row 81).
    @Test func anEntryIsNumberedByItsIndexInThePath() {
        struct Key: CodingKey {
            init(stringValue: String) {
                self.stringValue = stringValue
                self.intValue = nil
            }

            init(intValue: Int) {
                self.stringValue = "Index \(intValue)"
                self.intValue = intValue
            }

            let stringValue: String
            let intValue: Int?
        }
        #expect(TestMap.entryNumber([Key(stringValue: "entries"), Key(intValue: 2)]) == 3)
        #expect(TestMap.entryNumber([Key(stringValue: "entries")]) == 1)
    }

    /// The position comes from the decoder's underlying error, where there
    /// is one (row 81).
    @Test func thePositionOfInvalidJSONIsTheUnderlyingErrorsDescription() {
        let underlying = NSError(
            domain: NSCocoaErrorDomain,
            code: 3840,
            userInfo: [NSDebugDescriptionErrorKey: "Unexpected character '}' around line 1, column 13."]
        )
        #expect(TestMap.invalidJSON(underlying) == "not valid JSON: Unexpected character '}' around line 1, column 13.")
        #expect(TestMap.invalidJSON(NSError(domain: NSCocoaErrorDomain, code: 3840)) == "not valid JSON")
        #expect(TestMap.invalidJSON(nil) == "not valid JSON")
    }

    /// A path of an entry or of `unaffectedPaths` that matches none of the
    /// files is reported once, as the map writes it (row 77).
    @Test func aMapReportsThePathsThatMatchNoFile() throws {
        let map = try self.map("""
            {"entries": [
                {"paths": ["data", "../dta/**"], "testTargets": ["CoreTests"]},
                {"paths": ["../dta/**", "../golden/*.txt"], "testTargets": ["CoreTests"]}
            ], "unaffectedPaths": ["*.md", "docs"]}
            """)
        let files = ["pkg/data/a.txt", "golden/b.txt", "pkg/README.md"]
        #expect(map.unmatchedPaths(among: files, relativeTo: "/repo") == ["../dta/**", "docs"])
        #expect(map.unmatchedPaths(among: files + ["dta/x", "pkg/docs/guide.md"], relativeTo: "/repo") == nil)
        #expect(map.unmatchedPaths(among: ["pkg/data"], relativeTo: "/repo")?.contains("data") == false)
        // A path outside the directory the files are relative to can't be
        // told, so it isn't reported.
        #expect(map.unmatchedPaths(among: [], relativeTo: "/repo/pkg/data/sub") == nil)
        #expect(map.hasPaths)
        #expect(try self.map(#"{"unaffectedPaths": ["*.md"]}"#).hasPaths)
        #expect(!(try self.map(#"{"xcTestCases": ["BaseCase"]}"#).hasPaths))
        #expect(TestMap.empty.unmatchedPaths(among: [], relativeTo: "/repo") == nil)
    }

    /// `unaffectedPaths` names files that affect no tests, in paths as an
    /// entry writes them (row 76).
    @Test func aMapReadsThePathsThatAffectNoTests() throws {
        let map = try self.map(#"{"unaffectedPaths": ["*.md", "../.github"]}"#)
        #expect(map.entries.isEmpty)
        #expect(map.unaffectedPaths == [
            try PathPattern("*.md", root: "/repo/pkg", boundary: "/repo"),
            try PathPattern("../.github", root: "/repo/pkg", boundary: "/repo"),
        ])
        #expect(map.isUnaffected("/repo/pkg/README.md"))
        #expect(map.isUnaffected("/repo/.github/workflows/ci.yml"))
        #expect(!map.isUnaffected("/repo/pkg/data/expected.txt"))
        #expect(!TestMap.empty.isUnaffected("/repo/pkg/README.md"))
        #expect(TestMap.empty.unaffectedPaths.isEmpty)
    }

    /// `xcTestCases` names XCTest test cases, beside the entries or alone
    /// (row 71).
    @Test func aMapReadsTheNamesOfXCTestTestCases() throws {
        let both = try self.map(#"{"entries": [{"paths": ["data"], "testTargets": ["CoreTests"]}], "xcTestCases": ["BaseCase", "*Tests", "Case_?2"]}"#)
        #expect(both.xcTestCases == XCTestCases(["BaseCase", "*Tests", "Case_?2"]))
        #expect(both.entries.count == 1)
        let alone = try self.map(#"{"xcTestCases": ["BaseCase"]}"#)
        #expect(alone.entries.isEmpty)
        #expect(alone.xcTestCases.patterns == ["BaseCase"])
        #expect(try self.map("{}") == .empty)
        #expect(TestMap.empty.xcTestCases == .none)
    }

    /// `alwaysRunTags` and `neverSkipTags` name tags as `.tags(...)` writes
    /// them, without the leading dot (row 38).
    @Test func aMapReadsTheTagsThatAlwaysRunAndThatAreNeverSkipped() throws {
        let map = try self.map(#"{"alwaysRunTags": ["smoke", "Area.parsing"], "neverSkipTags": ["readsFiles"]}"#)
        #expect(map.alwaysRunTags == ["smoke", "Area.parsing"])
        #expect(map.neverSkipTags == ["readsFiles"])
        #expect(TestMap.empty.alwaysRunTags.isEmpty)
        #expect(TestMap.empty.neverSkipTags.isEmpty)
    }

    /// The map's objects have string keys only.
    @Test func aKeyOfTheMapIsNoInteger() {
        #expect(TestMap.AnyKey(intValue: 1) == nil)
        #expect(TestMap.AnyKey(stringValue: "entries").intValue == nil)
    }

    @Test func loadGivesAnEmptyMapForAPackageWithoutOne() throws {
        let directory = try TemporaryDirectory()
        defer {
            directory.remove()
        }
        let unit = Project.Unit(directory: directory.path, targets: [])
        #expect(try TestMap.load(for: unit, boundary: directory.path) == .empty)
    }

    @Test func loadReadsThePackagesMap() throws {
        let directory = try TemporaryDirectory()
        defer {
            directory.remove()
        }
        let test = try directory.write("", to: "Tests/CoreTests/CoreTests.swift")
        try directory.write(#"{"entries": [{"paths": ["data"], "testTargets": ["CoreTests"]}]}"#, to: ".affected-tests.json")
        let target = Project.Target(name: "CoreTests", moduleName: "CoreTests", kind: .test, directory: directory.path(of: "Tests/CoreTests"), sources: [test], dependencies: [])
        let unit = Project.Unit(directory: directory.path, targets: [target])
        let map = try TestMap.load(for: unit, boundary: directory.path)
        #expect(map.entries.map(\.tests) == [[TestMap.Test(target: "CoreTests", file: nil)]])
        #expect(map.matches(of: directory.path(of: "data/a.txt")).count == 1)
    }

    /// The map `json` of the package `/repo/pkg`, in the repository `/repo`.
    /// `tests` names suites and tests after their test target's module, as
    /// `swift test list` does, beside the entry's other tests (row 66).
    @Test func testsNamesSuitesAndTestsInTheirTarget() throws {
        let json = #"{"entries": [{"paths": ["data"], "testTargets": ["CoreTests"], "tests": ["CoreTests.AddTests", "CoreTests.AddTests/Nested/adds(value:)", "CoreTests.AddTests"]}]}"#
        let map = try self.map(json)
        #expect(map.entries[0].tests == [
            TestMap.Test(target: "CoreTests", file: nil),
            TestMap.Test(target: "CoreTests", file: nil, name: "AddTests"),
            TestMap.Test(target: "CoreTests", file: nil, name: "AddTests/Nested/adds(value:)"),
        ])
        let alone = try self.map(#"{"entries": [{"paths": ["data"], "tests": ["CoreTests.freeAdd()"]}]}"#)
        #expect(alone.entries[0].tests == [TestMap.Test(target: "CoreTests", file: nil, name: "freeAdd()")])
    }

    func map(_ json: String) throws -> TestMap {
        try TestMap(json: Data(json.utf8), unit: Self.unit, boundary: "/repo")
    }

    static let unit = Project.Unit(
        directory: "/repo/pkg",
        targets: [
            .init(name: "Core", moduleName: "Core", kind: .library, directory: "/repo/pkg/Sources/Core", sources: ["/repo/pkg/Sources/Core/Core.swift"], dependencies: []),
            .init(name: "CoreTests", moduleName: "CoreTests", kind: .test, directory: "/repo/pkg/Tests/CoreTests", sources: ["/repo/pkg/Tests/CoreTests/CoreTests.swift"], dependencies: ["Core"]),
            .init(
                name: "FeatureTests",
                moduleName: "FeatureTests",
                kind: .test,
                directory: "/repo/pkg/Tests/FeatureTests",
                sources: [
                    "/repo/pkg/Tests/FeatureTests/FeatureTests.swift",
                    "/repo/pkg/Tests/FeatureTests/Fixtures.swift",
                    "/repo/pkg/Tests/FeatureTests/sample.json",
                ],
                dependencies: ["Core"]
            ),
        ]
    )
}
