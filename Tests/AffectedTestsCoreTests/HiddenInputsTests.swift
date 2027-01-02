@testable import AffectedTestsCore
import Foundation
import Testing

/// The test files that use `#filePath` or `#file`, which may read files
/// that no import shows, and that no entry of the map names (row 83);
/// themselves, or through a declaration of another file (row 91).
@Suite struct HiddenInputsTests {
    @Test func aTestFileThatUsesThePathMacrosIsReportedRelativeToThePackage() {
        let counted = Self.selector().counting(Self.nothing)
        #expect(counted.hiddenInputs == [
            .init(file: "Tests/CoreTests/Golden.swift", macros: ["#filePath"]),
            .init(file: "Tests/CoreTests/Fixtures.swift", macros: ["#file", "#filePath"]),
            .init(file: "Tests/UITests/Screens.swift", macros: ["#filePath"]),
        ])
    }

    /// An entry names a file by its `testFiles` or by its whole target in
    /// `testTargets`; a file of another target stays reported.
    @Test func aFileThatAnEntryNamesIsNotReported() throws {
        let byFile = try Self.map(#"{"entries": [{"paths": ["../golden"], "testFiles": ["Tests/CoreTests/Golden.swift"]}]}"#)
        #expect(Self.selector(map: byFile).counting(Self.nothing).hiddenInputs?.map(\.file) == [
            "Tests/CoreTests/Fixtures.swift", "Tests/UITests/Screens.swift",
        ])
        let byTarget = try Self.map(#"{"entries": [{"paths": ["../golden"], "testTargets": ["CoreTests"]}]}"#)
        #expect(Self.selector(map: byTarget).counting(Self.nothing).hiddenInputs?.map(\.file) == ["Tests/UITests/Screens.swift"])
        let every = try Self.map(#"{"entries": [{"paths": ["../golden"], "testTargets": ["*"]}]}"#)
        #expect(Self.selector(map: every).counting(Self.nothing).hiddenInputs == nil)
    }

    /// Only the outputs that count look, and the files are reported whatever
    /// the selection runs.
    @Test func theFilesAreReportedOnlyWhenCountedAndWhateverRuns() {
        let selector = Self.selector()
        #expect(selector.select(changedFiles: ["/pkg/Sources/Core/Core.swift"]).hiddenInputs == nil)
        let all = Selection(runAllReason: "Package.swift changed", changedModules: [], affectedModules: [], testTargets: [], ignoredFiles: [])
        #expect(selector.counting(all).hiddenInputs?.count == 3)
    }

    /// One file is named with its macros; several are listed, up to ten.
    @Test func theExplanationWarnsOfTheFiles() {
        let one = Self.selection(hiddenInputs: [.init(file: "Tests/KitTests/Golden.swift", macros: ["#filePath", "#file"])])
        #expect(one.hiddenInputsLine == "Warning: Tests/KitTests/Golden.swift uses #filePath and #file, and no entry of .affected-tests.json names it, so a change to a file it reads that way doesn't select it")
        #expect(one.explanation.hasSuffix(one.hiddenInputsLine ?? "-"))
        let many = Self.selection(hiddenInputs: (1...12).map { number in
            .init(file: "T\(number).swift", macros: ["#filePath"])
        })
        #expect(many.hiddenInputsLine == "Warning: 12 test files use #filePath or #file, and no entry of .affected-tests.json names them, so a change to a file they read that way doesn't select them: T1.swift, T2.swift, T3.swift, T4.swift, T5.swift, T6.swift, T7.swift, T8.swift, T9.swift, T10.swift and 2 more")
        #expect(Self.nothing.hiddenInputsLine == nil)
    }

    /// A file that reaches a macro through another file is named with that
    /// file, and several are said to use them themselves or through another
    /// file (row 91).
    @Test func theExplanationNamesTheFilesAMacroIsReachedThrough() {
        let through = Selection.HiddenInput(file: "Tests/KitTests/A.swift", macros: ["#filePath"], through: ["Tests/Support/Files.swift", "Tests/Support/More.swift"])
        let one = Self.selection(hiddenInputs: [through])
        #expect(one.hiddenInputsLine == "Warning: Tests/KitTests/A.swift uses #filePath through Tests/Support/Files.swift, Tests/Support/More.swift, and no entry of .affected-tests.json names it, so a change to a file it reads that way doesn't select it")
        let two = Self.selection(hiddenInputs: [through, .init(file: "Tests/KitTests/B.swift", macros: ["#file"])])
        #expect(two.hiddenInputsLine == "Warning: 2 test files use #filePath or #file, themselves or through another file, and no entry of .affected-tests.json names them, so a change to a file they read that way doesn't select them: Tests/KitTests/A.swift, Tests/KitTests/B.swift")
    }

    // MARK: Following names (row 91)

    /// A test file that uses a name whose declaration holds a macro, in a
    /// target the test target depends on or in another test file, directly
    /// or through another declaration, is reported with the files that hold
    /// the macros. A declaration beside a marked one in its file isn't
    /// marked, nor is a test file that uses only it.
    @Test func aTestFileThatReachesAMacroThroughAnotherFileIsReported() {
        let counted = Self.selector(unit: Self.helperUnit, files: Self.helperFiles).counting(Self.nothing)
        #expect(counted.hiddenInputs == [
            .init(file: "Tests/KitTests/HelperTests.swift", macros: ["#filePath"], through: ["Tests/Support/Files.swift"]),
            .init(file: "Tests/KitTests/ChainTests.swift", macros: ["#filePath"], through: ["Tests/Support/Files.swift"]),
            .init(file: "Tests/KitTests/LocalTests.swift", macros: ["#filePath"]),
            .init(file: "Tests/KitTests/UsesLocalTests.swift", macros: ["#filePath"], through: ["Tests/KitTests/LocalTests.swift"]),
        ])
    }

    /// An entry that names a file reached through a helper leaves it out,
    /// as it does a file that holds the macro itself; `--check` reports the
    /// others the same way.
    @Test func aReachedFileThatAnEntryNamesIsNotReported() throws {
        let map = try TestMap(
            json: Data(#"{"entries": [{"paths": ["../data/**"], "testFiles": ["Tests/KitTests/HelperTests.swift", "Tests/KitTests/ChainTests.swift"]}]}"#.utf8),
            unit: Self.helperUnit,
            boundary: "/"
        )
        let selector = Self.selector(unit: Self.helperUnit, files: Self.helperFiles, map: map)
        let files = ["Tests/KitTests/LocalTests.swift", "Tests/KitTests/UsesLocalTests.swift"]
        #expect(selector.counting(Self.nothing).hiddenInputs?.map(\.file) == files)
        #expect(selector.check(source: "the model").hiddenInputs.map(\.file) == files)
    }

    @Test func theJSONListsTheFilesWithTheirMacros() throws {
        let selection = Self.selection(hiddenInputs: [.init(file: "Tests/KitTests/Golden.swift", macros: ["#filePath"])])
        let object = try JSONSerialization.jsonObject(with: Data(selection.json().utf8)) as? [String: Any]
        let inputs = object?["hiddenInputs"] as? [[String: Any]]
        #expect(inputs?.first?["file"] as? String == "Tests/KitTests/Golden.swift")
        #expect(inputs?.first?["macros"] as? [String] == ["#filePath"])
        #expect(inputs?.first?["through"] == nil)
        let reached = Self.selection(hiddenInputs: [.init(file: "Tests/KitTests/A.swift", macros: ["#filePath"], through: ["Tests/Support/Files.swift"])])
        let reachedObject = try JSONSerialization.jsonObject(with: Data(reached.json().utf8)) as? [String: Any]
        let reachedInputs = reachedObject?["hiddenInputs"] as? [[String: Any]]
        #expect(reachedInputs?.first?["through"] as? [String] == ["Tests/Support/Files.swift"])
        let none = try JSONSerialization.jsonObject(with: Data(Self.nothing.json().utf8)) as? [String: Any]
        #expect(none?["hiddenInputs"] == nil)
    }

    static func selection(hiddenInputs: [Selection.HiddenInput]) -> Selection {
        Selection(runAllReason: nil, changedModules: [], affectedModules: [], testTargets: [], ignoredFiles: [], hiddenInputs: hiddenInputs)
    }

    // Named in full: on macOS, Foundation's Objective-C Selector, which isn't
    // generic, would be taken.
    static func selector(map: TestMap = .empty) -> AffectedTestsCore.Selector {
        Self.selector(unit: Self.unit, files: Self.files, map: map)
    }

    static func selector(unit: Project.Unit, files: [String: String], map: TestMap = .empty) -> AffectedTestsCore.Selector {
        AffectedTestsCore.Selector(project: Project.Model(root: unit), options: .init(testMap: map)) { path in
            files[path].map(TokenScanner.scan)
        }
    }

    static func map(_ json: String) throws -> TestMap {
        try TestMap(json: Data(json.utf8), unit: Self.unit, boundary: "/")
    }

    static let nothing = Selection(runAllReason: nil, changedModules: [], affectedModules: [], testTargets: [], ignoredFiles: [])

    /// Two test targets, whose files use the macros or don't, and a source
    /// target whose file uses one, which isn't a test's.
    static let unit = Project.Unit(
        directory: "/pkg",
        targets: [
            .init(name: "Core", moduleName: "Core", kind: .library, directory: "/pkg/Sources/Core", sources: ["/pkg/Sources/Core/Core.swift"], dependencies: []),
            .init(
                name: "CoreTests",
                moduleName: "CoreTests",
                kind: .test,
                directory: "/pkg/Tests/CoreTests",
                sources: ["/pkg/Tests/CoreTests/Golden.swift", "/pkg/Tests/CoreTests/Fixtures.swift", "/pkg/Tests/CoreTests/Plain.swift", "/pkg/Tests/CoreTests/data.json"],
                dependencies: ["Core"]
            ),
            .init(name: "UITests", moduleName: "UITests", kind: .test, directory: "/pkg/Tests/UITests", sources: ["/pkg/Tests/UITests/Screens.swift"], dependencies: []),
        ]
    )

    static let files: [String: String] = [
        "/pkg/Sources/Core/Core.swift": "public let here = #filePath\n",
        "/pkg/Tests/CoreTests/Golden.swift": "import Testing\n@Test func golden() { _ = URL(fileURLWithPath: #filePath) }\n",
        "/pkg/Tests/CoreTests/Fixtures.swift": "let old = #file\nlet new = #filePath\n",
        "/pkg/Tests/CoreTests/Plain.swift": "import Testing\nfunc check(file: StaticString = #filePath) {}\n@Test func plain() {}\n",
        "/pkg/Tests/UITests/Screens.swift": "import Testing\n@Test func screens() { _ = #filePath }\n",
    ]

    /// A test target that depends on a support target, whose files declare
    /// a helper with `#filePath`, one that uses it, and one that doesn't
    /// (row 91), and a test target that nothing reaches.
    static let helperUnit = Project.Unit(
        directory: "/pkg",
        targets: [
            .init(
                name: "Support",
                moduleName: "Support",
                kind: .library,
                directory: "/pkg/Tests/Support",
                sources: ["/pkg/Tests/Support/Files.swift", "/pkg/Tests/Support/Chain.swift"],
                dependencies: ["Base"]
            ),
            .init(name: "Base", moduleName: "Base", kind: .library, directory: "/pkg/Sources/Base", sources: ["/pkg/Sources/Base/Base.swift"], dependencies: []),
            .init(
                name: "KitTests",
                moduleName: "KitTests",
                kind: .test,
                directory: "/pkg/Tests/KitTests",
                sources: [
                    "/pkg/Tests/KitTests/HelperTests.swift", "/pkg/Tests/KitTests/ChainTests.swift", "/pkg/Tests/KitTests/OtherTests.swift",
                    "/pkg/Tests/KitTests/LocalTests.swift", "/pkg/Tests/KitTests/UsesLocalTests.swift",
                ],
                dependencies: ["Support", "OtherTests"]
            ),
            .init(name: "OtherTests", moduleName: "OtherTests", kind: .test, directory: "/pkg/Tests/OtherTests", sources: ["/pkg/Tests/OtherTests/A.swift"], dependencies: []),
        ]
    )

    static let helperFiles: [String: String] = [
        "/pkg/Sources/Base/Base.swift": "public let base = 1\n",
        "/pkg/Tests/Support/Files.swift": """
        import Foundation
        public enum Files {
            public static let data = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        }
        public enum Other { public static let value = base }
        """,
        "/pkg/Tests/Support/Chain.swift": "public enum Fixtures {\n    public static var answer: URL { Files.data.appendingPathComponent(\"answer.txt\") }\n}\n",
        "/pkg/Tests/KitTests/HelperTests.swift": "import Testing\nimport Support\n@Test func helper() { _ = Files.data }\n",
        "/pkg/Tests/KitTests/ChainTests.swift": "import Testing\nimport Support\n@Test func chain() { _ = Fixtures.answer }\n",
        "/pkg/Tests/KitTests/OtherTests.swift": "import Testing\nimport Support\n@Test func other() { _ = Other.value }\n",
        "/pkg/Tests/KitTests/LocalTests.swift": "import Testing\nenum Local { static let url = URL(filePath: #filePath) }\n@Test func local() { _ = Local.url }\n",
        "/pkg/Tests/KitTests/UsesLocalTests.swift": "import Testing\n@Test func usesLocal() { _ = Local.url }\n",
        "/pkg/Tests/OtherTests/A.swift": "import Testing\n@Test func a() {}\n",
    ]
}
