@testable import AffectedTestsCore
import Foundation
import Testing

/// The test files that use `#filePath` or `#file`, which may read files
/// that no import shows, and that no entry of the map names (row 83).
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

    @Test func theJSONListsTheFilesWithTheirMacros() throws {
        let selection = Self.selection(hiddenInputs: [.init(file: "Tests/KitTests/Golden.swift", macros: ["#filePath"])])
        let object = try JSONSerialization.jsonObject(with: Data(selection.json().utf8)) as? [String: Any]
        let inputs = object?["hiddenInputs"] as? [[String: Any]]
        #expect(inputs?.first?["file"] as? String == "Tests/KitTests/Golden.swift")
        #expect(inputs?.first?["macros"] as? [String] == ["#filePath"])
        let none = try JSONSerialization.jsonObject(with: Data(Self.nothing.json().utf8)) as? [String: Any]
        #expect(none?["hiddenInputs"] == nil)
    }

    static let nothing = Selection(runAllReason: nil, changedModules: [], affectedModules: [], testTargets: [], ignoredFiles: [])

    static func selection(hiddenInputs: [Selection.HiddenInput]) -> Selection {
        Selection(runAllReason: nil, changedModules: [], affectedModules: [], testTargets: [], ignoredFiles: [], hiddenInputs: hiddenInputs)
    }

    // Named in full: on macOS, Foundation's Objective-C Selector, which isn't
    // generic, would be taken.
    static func selector(map: TestMap = .empty) -> AffectedTestsCore.Selector<TokenScanner> {
        AffectedTestsCore.Selector(model: Self.model, options: SelectorOptions(testMap: map)) { path in
            Self.files[path].map(TokenScanner.scan)
        }
    }

    static func map(_ json: String) throws -> TestMap {
        try TestMap(json: Data(json.utf8), model: Self.model, boundary: "/")
    }

    /// Two test targets, whose files use the macros or don't, and a source
    /// target whose file uses one, which isn't a test's.
    static let model = PackageModel(
        root: "/pkg",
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
}
