@testable import AffectedTestsCore
import Foundation
import Testing

/// The tests that the map's tags add to a selection (row 38): those of
/// `alwaysRunTags` when it runs something, those of `neverSkipTags`
/// whatever it runs.
@Suite struct TagSelectionTests {
    /// A change to `Engine` runs `EngineTests`; the tags add the suites and
    /// tests they mark in `KitTests`, which runs nothing of its own.
    @Test func theTagsAddWhatTheyMarkToASelection() throws {
        let selection = try Self.select(changing: "/pkg/Sources/Engine/Engine.swift")
        #expect(selection.testTargets.map(\.target) == ["EngineTests", "KitTests"])
        let engine = selection.testTargets[0]
        #expect(engine.types == ["EngineTests"])
        #expect(engine.tests == nil)
        let kit = selection.testTargets[1]
        #expect(kit.types == ["SmokeTests"])
        #expect(kit.functions == ["freeSmoke"])
        #expect(kit.tests == ["OutputTests/golden()"])
        #expect(kit.reasons == [
            "KitTests.OutputTests/golden(): tagged .readsFiles, which neverSkipTags in .affected-tests.json names",
            "KitTests.SmokeTests: tagged .smoke, which alwaysRunTags in .affected-tests.json names",
            "KitTests.freeSmoke(): tagged .smoke, which alwaysRunTags in .affected-tests.json names",
        ])
    }

    /// With nothing else to run, only the never-skip tags add their tests.
    @Test func withNothingElseOnlyTheNeverSkipTagsRun() throws {
        let selection = try Self.select(changing: "/pkg/docs/notes.md")
        #expect(selection.testTargets.map(\.target) == ["EngineTests", "KitTests"])
        #expect(selection.testTargets.map(\.tests) == [["EngineTests/fixture()"], ["OutputTests/golden()"]])
        #expect(selection.testTargets.allSatisfy { $0.types.isEmpty && $0.functions.isEmpty })
        #expect(!selection.runsNothing)
    }

    /// A test in a suite that a tag marks is left out, since the suite runs
    /// it, and so is one the selection already runs.
    @Test func whatASuiteOrTheSelectionRunsIsNotAddedAgain() throws {
        let selection = try Self.select(changing: "/pkg/Tests/EngineTests/EngineTests.swift", alwaysRun: ["smoke", "deep"])
        let engine = try #require(selection.testTargets.first)
        #expect(engine.types == ["EngineTests"])
        #expect(engine.tests == nil)
        #expect(engine.reasons == ["Tests/EngineTests/EngineTests.swift: test file changed"])
    }

    /// When every test runs, the tags add nothing, and without tags the map
    /// adds nothing either.
    @Test func everyTestOrNoTagAddsNothing() throws {
        let all = try Self.select(changing: "/pkg/Package.swift")
        #expect(all.runAllReason == "Package.swift changed")
        #expect(all.testTargets.isEmpty)
        let untagged = try Self.select(changing: "/pkg/docs/notes.md", alwaysRun: [], neverSkip: [])
        #expect(untagged.runsNothing)
    }

    /// The counted selection names the tags that mark nothing, in the map's
    /// order, and its explanation warns of them.
    @Test func theTagsThatMarkNothingAreNamed() throws {
        let selector = try Self.selector(alwaysRun: ["smoke", "smok"], neverSkip: ["gone"])
        let counted = selector.counting(selector.select(changedFiles: ["/pkg/docs/notes.md"]))
        #expect(counted.unusedTags == ["smok", "gone"])
        #expect(counted.explanation.hasSuffix(#"Warning: in .affected-tests.json's alwaysRunTags and neverSkipTags, "smok", "gone" mark no suite or test in the test targets"#))
        let one = try Self.selector(alwaysRun: ["smok"], neverSkip: [])
        #expect(one.counting(one.select(changedFiles: ["/pkg/docs/notes.md"])).explanation.hasSuffix(#""smok" marks no suite or test in the test targets"#))
        let used = try Self.selector()
        #expect(used.counting(used.select(changedFiles: ["/pkg/docs/notes.md"])).unusedTags == nil)
    }

    /// The selection when `path` changes, with the map's tags.
    static func select(changing path: String, alwaysRun: [String] = ["smoke"], neverSkip: [String] = ["readsFiles"]) throws -> Selection {
        try Self.selector(alwaysRun: alwaysRun, neverSkip: neverSkip).select(changedFiles: [path])
    }

    /// A selector of `unit`, with a map of the tags, that leaves `docs` out.
    static func selector(alwaysRun: [String] = ["smoke"], neverSkip: [String] = ["readsFiles"]) throws -> AffectedTestsCore.Selector {
        let tags = #""alwaysRunTags": \#(Self.list(alwaysRun)), "neverSkipTags": \#(Self.list(neverSkip))"#
        let json = #"{\#(tags), "unaffectedPaths": ["docs"]}"#
        let map = try TestMap(json: Data(json.utf8), unit: Self.unit, boundary: "/pkg")
        return AffectedTestsCore.Selector(project: Project.Model(root: Self.unit), options: .init(testMap: map)) { path in
            Self.files[path].map(TokenScanner.scan)
        }
    }

    static func list(_ names: [String]) -> String {
        "[" + names.map { "\"\($0)\"" }.joined(separator: ", ") + "]"
    }

    static let unit = Project.Unit(
        directory: "/pkg",
        targets: [
            .init(name: "Kit", moduleName: "Kit", kind: .library, directory: "/pkg/Sources/Kit", sources: ["/pkg/Sources/Kit/Kit.swift"], dependencies: []),
            .init(name: "Engine", moduleName: "Engine", kind: .library, directory: "/pkg/Sources/Engine", sources: ["/pkg/Sources/Engine/Engine.swift"], dependencies: []),
            .init(
                name: "KitTests",
                moduleName: "KitTests",
                kind: .test,
                directory: "/pkg/Tests/KitTests",
                sources: ["/pkg/Tests/KitTests/FreeTests.swift", "/pkg/Tests/KitTests/OutputTests.swift"],
                dependencies: ["Kit"]
            ),
            .init(
                name: "EngineTests",
                moduleName: "EngineTests",
                kind: .test,
                directory: "/pkg/Tests/EngineTests",
                sources: ["/pkg/Tests/EngineTests/EngineTests.swift"],
                dependencies: ["Engine"]
            ),
        ]
    )

    static let files: [String: String] = [
        "/pkg/Tests/KitTests/OutputTests.swift": """
            import Testing
            import Kit
            @Suite(.tags(.smoke)) struct SmokeTests {
                @Test func starts() {}
                @Test(.tags(.smoke)) func inner() {}
            }
            @Suite struct OutputTests {
                @Test func plain() {}
                @Test(.tags(.readsFiles)) func golden() {}
            }
            """,
        "/pkg/Tests/KitTests/FreeTests.swift": """
            import Testing
            import Kit
            @Test(.tags(.smoke)) func freeSmoke() {}
            """,
        "/pkg/Tests/EngineTests/EngineTests.swift": """
            import Testing
            import Engine
            @Suite struct EngineTests {
                @Test(.tags(.readsFiles)) func fixture() {}
                @Suite(.tags(.smoke, .deep)) struct Deep {
                    @Test func d() {}
                }
            }
            """,
    ]
}
