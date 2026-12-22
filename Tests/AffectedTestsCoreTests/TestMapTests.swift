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
        ("not json", "it isn't a map of paths to tests"),
        (#"{"entries": [{"paths": [], "testTargets": ["CoreTests"]}]}"#, "entry 1 needs paths, and testTargets or testFiles"),
        (#"{"entries": [{"paths": ["data"], "testTargets": []}]}"#, "entry 1 needs paths, and testTargets or testFiles"),
        (#"{"entries": [{"paths": ["data"], "testTargets": ["Core"]}]}"#, "\"Core\" names no test target"),
        (#"{"entries": [{"paths": ["data"], "testTargets": ["Missing"]}]}"#, "\"Missing\" names no test target"),
        (#"{"entries": [{"paths": ["data"], "testFiles": ["Sources/Core/Core.swift"]}]}"#, "\"Sources/Core/Core.swift\" is no source of a test target"),
        (#"{"entries": [{"paths": ["../../x"], "testTargets": ["CoreTests"]}]}"#, "the path \"../../x\" leads out of /repo"),
    ])
    func aMapThatCannotBeReadSaysWhy(json: String, reason: String) {
        #expect {
            try self.map(json)
        } throws: { error in
            (error as? TestMapError)?.description.hasPrefix(".affected-tests.json: \(reason)") == true
        }
    }

    @Test func loadGivesAnEmptyMapForAPackageWithoutOne() throws {
        let directory = try TemporaryDirectory()
        defer {
            directory.remove()
        }
        let model = PackageModel(root: directory.path, targets: [])
        #expect(try TestMap.load(for: model, boundary: directory.path) == .empty)
    }

    @Test func loadReadsThePackagesMap() throws {
        let directory = try TemporaryDirectory()
        defer {
            directory.remove()
        }
        let test = try directory.write("", to: "Tests/CoreTests/CoreTests.swift")
        try directory.write(#"{"entries": [{"paths": ["data"], "testTargets": ["CoreTests"]}]}"#, to: ".affected-tests.json")
        let target = PackageModel.Target(name: "CoreTests", moduleName: "CoreTests", kind: .test, directory: directory.path(of: "Tests/CoreTests"), sources: [test], dependencies: [])
        let model = PackageModel(root: directory.path, targets: [target])
        let map = try TestMap.load(for: model, boundary: directory.path)
        #expect(map.entries.map(\.tests) == [[TestMap.Test(target: "CoreTests", file: nil)]])
        #expect(map.matches(of: directory.path(of: "data/a.txt")).count == 1)
    }

    /// The map `json` of the package `/repo/pkg`, in the repository `/repo`.
    func map(_ json: String) throws -> TestMap {
        try TestMap(json: Data(json.utf8), model: Self.model, boundary: "/repo")
    }

    static let model = PackageModel(
        root: "/repo/pkg",
        targets: [
            .init(name: "Core", moduleName: "Core", kind: .library, directory: "/repo/pkg/Sources/Core", sources: ["/repo/pkg/Sources/Core/Core.swift"], dependencies: []),
            .init(name: "CoreTests", moduleName: "CoreTests", kind: .test, directory: "/repo/pkg/Tests/CoreTests", sources: ["/repo/pkg/Tests/CoreTests/CoreTests.swift"], dependencies: ["Core"]),
        ]
    )
}
