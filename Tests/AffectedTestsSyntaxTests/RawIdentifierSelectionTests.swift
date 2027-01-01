@testable import AffectedTestsCore
import AffectedTestsSyntax
import Foundation
import Testing

/// What the selector selects among tests whose names are raw identifiers
/// (row 34), for each scanner: the filters keep the backticks, as the IDs
/// that `swift test` matched with Swift 6.2 do.
@Suite struct RawIdentifierSelectionTests {
    @Test(arguments: Scanner.allCases)
    func aChangedFileRunsItsSuitesAndFreeTestsByTheirIDs(scanner: Scanner) throws {
        let target = try Self.select(json: #"{"entries": []}"#, changing: "/pkg/Tests/KitTests/RawTests.swift", scanner: scanner)
        #expect(target.types == ["`Output checks`"])
        #expect(target.functions == ["`adds two numbers`"])
        #expect(target.filterAlternatives == [#"^KitTests\.(?:`Output checks`)/"#, #"^KitTests\.(?:`adds two numbers`)\("#])
    }

    @Test(arguments: Scanner.allCases)
    func theMapNamesTestsByTheirIDs(scanner: Scanner) throws {
        let names = #""KitTests.`Output checks`/`a/b`()", "KitTests.`Output checks`/`Inner suite`", "KitTests.`adds two numbers`()""#
        let json = #"{"entries": [{"paths": ["golden"], "tests": [\#(names)]}]}"#
        let selector = try Self.selector(json: json, scanner: scanner)
        try selector.checkNamedTests()
        let selection = selector.select(changedFiles: ["/pkg/golden/a.txt"])
        let target = try #require(selection.testTargets.first)
        #expect(target.types.isEmpty)
        #expect(target.functions == ["`adds two numbers`"])
        #expect(target.tests == ["`Output checks`/`a/b`()", "`Output checks`/`Inner suite`"])
        #expect(target.filterAlternatives == [
            #"^KitTests\.(?:`adds two numbers`)\("#,
            #"^KitTests\.(?:`Output checks`/`a/b`\(\)|`Output checks`/`Inner suite`)(?:/|$)"#,
        ])
        #expect(selector.counting(selection).testDeclarations == Selection.TestDeclarationCount(selected: 3, total: 4))
    }

    /// A name without the backticks its ID has is no test's name.
    @Test(arguments: Scanner.allCases)
    func aNameWithoutItsBackticksIsAnError(scanner: Scanner) throws {
        let json = #"{"entries": [{"paths": ["golden"], "tests": ["KitTests.Output checks/hard case()"]}]}"#
        let selector = try Self.selector(json: json, scanner: scanner)
        #expect(throws: TestMapError("tests: \"KitTests.Output checks/hard case()\" is no suite or test that KitTests declares; name it as swift test list does")) {
            try selector.checkNamedTests()
        }
    }

    /// The selection in `KitTests` when `path` changes.
    static func select(json: String, changing path: String, scanner: Scanner) throws -> Selection.TestTargetSelection {
        let selection = try Self.selector(json: json, scanner: scanner).select(changedFiles: [path])
        return try #require(selection.testTargets.first)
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

    /// Four tests: three in `Output checks`, one of them in `Inner suite`,
    /// and a free one.
    static let files: [String: String] = [
        "/pkg/Tests/KitTests/RawTests.swift": """
            import Testing
            @Suite struct `Output checks` {
                @Test func `hard case`() {}
                @Test func `a/b`() {}
                @Suite struct `Inner suite` {
                    @Test func `deep one`() {}
                }
            }
            @Test func `adds two numbers`() {}
            """,
    ]
}
