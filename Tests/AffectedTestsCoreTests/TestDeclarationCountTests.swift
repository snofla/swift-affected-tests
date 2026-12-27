import AffectedTestsCore
import Testing

/// How many of the test targets' test declarations a selection runs
/// (row 63).
@Suite struct TestDeclarationCountTests {
    @Test func countsTheSelectedTypesInEveryFileAndTheSelectedFreeFunctions() {
        let selection = Self.selection([Self.target("CoreTests", types: ["AddTests"], functions: ["freeAdd"])])
        let counted = Self.selector.counting(selection)
        #expect(counted.testDeclarations == .init(selected: 4, total: 8))
        #expect(counted.testTargets == selection.testTargets)
        #expect(counted.ignoredFiles == ["README.md"])
    }

    @Test func aWholeTargetCountsAllOfItsTests() {
        let selection = Self.selection([Self.target("CoreTests", all: true)])
        #expect(Self.selector.counting(selection).testDeclarations == .init(selected: 6, total: 8))
    }

    @Test func runningEverythingCountsEveryTest() {
        let selection = Selection(runAllReason: "Package.swift changed", changedModules: [], affectedModules: [], testTargets: [], ignoredFiles: [])
        let counted = Self.selector.counting(selection)
        #expect(counted.testDeclarations == .init(selected: 8, total: 8))
        #expect(counted.runAllReason == "Package.swift changed")
    }

    @Test func runningNothingCountsNone() {
        let counted = Self.selector.counting(Self.selection([]))
        #expect(counted.testDeclarations == .init(selected: 0, total: 8))
    }

    @Test func aSelectionIsNotCountedUntilAsked() {
        let selection = Self.selector.select(changedFiles: ["/pkg/Sources/Core/Core.swift"])
        #expect(selection.testDeclarations == nil)
    }

    /// A name in the map's `xcTestCases` that matches no class, superclass
    /// or extension of a test target is reported, since it narrows nothing
    /// (row 71).
    @Test func namesInTheMapThatMatchNothingAreReported() {
        let map = TestMap(entries: [], xcTestCases: XCTestCases(["Legacy*", "XCTestCase", "AddTests", "Missing*", "UI?"]))
        let selector = Selector(project: Project.Model(root: Self.unit), options: .init(testMap: map)) { path in
            Self.files[path].map(TokenScanner.scan)
        }
        let counted = selector.counting(Self.selection([]))
        #expect(counted.unusedXCTestCases == ["Missing*", "UI?"])
        #expect(Self.selector.counting(Self.selection([])).unusedXCTestCases == nil)
    }

    static func target(_ name: String, all: Bool = false, types: [String] = [], functions: [String] = []) -> Selection.TestTargetSelection {
        Selection.TestTargetSelection(target: name, moduleName: name, all: all, types: types, functions: functions, reasons: [])
    }

    static func selection(_ testTargets: [Selection.TestTargetSelection]) -> Selection {
        Selection(runAllReason: nil, changedModules: ["Core"], affectedModules: ["Core"], testTargets: testTargets, ignoredFiles: ["README.md"])
    }

    /// Two test targets: `CoreTests`, whose `AddTests` spans two files, with
    /// a deleted file and a resource, and `UITests`.
    static let unit = Project.Unit(
        directory: "/pkg",
        targets: [
            .init(name: "Core", moduleName: "Core", kind: .library, directory: "/pkg/Sources/Core", sources: ["/pkg/Sources/Core/Core.swift"], dependencies: []),
            .init(
                name: "CoreTests",
                moduleName: "CoreTests",
                kind: .test,
                directory: "/pkg/Tests/CoreTests",
                sources: ["/pkg/Tests/CoreTests/A.swift", "/pkg/Tests/CoreTests/B.swift", "/pkg/Tests/CoreTests/Deleted.swift", "/pkg/Tests/CoreTests/data.json"],
                dependencies: ["Core"]
            ),
            .init(name: "UITests", moduleName: "UITests", kind: .test, directory: "/pkg/Tests/UITests", sources: ["/pkg/Tests/UITests/C.swift"], dependencies: []),
        ]
    )

    static let files: [String: String] = [
        "/pkg/Sources/Core/Core.swift": "public let core = 1\n",
        "/pkg/Tests/CoreTests/A.swift": """
            import Testing
            @testable import Core
            @Suite struct AddTests {
                @Test func adds() {}
                @Test(arguments: [1, 2]) func addsMany(x: Int) {}
            }
            @Test func freeAdd() {}
            @Test func freeOther() {}
            """,
        "/pkg/Tests/CoreTests/B.swift": """
            import XCTest
            extension AddTests { @Test func more() {} }
            final class LegacyTests: XCTestCase { func testOld() {} }
            """,
        "/pkg/Tests/CoreTests/data.json": "{}",
        "/pkg/Tests/UITests/C.swift": "import Testing\n@Suite struct UITests { @Test func a() {}\n@Test func b() {} }\n",
    ]

    static let selector = Selector(project: Project.Model(root: Self.unit)) { path in
        Self.files[path].map(TokenScanner.scan)
    }
}
