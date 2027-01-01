@testable import AffectedTestsCore
import Foundation
import Testing

/// A changed Swift file whose change touches only comments and white space
/// is left out, in the package that `SelectorTests` uses (row 62).
@Suite struct TriviaOnlyTests {
    @Test func aSourceFileWhoseChangeTouchesOnlyTriviaIsLeftOut() {
        let s = Self.select(["/pkg/Sources/Core/Core.swift"], triviaOnly: ["/pkg/Sources/Core/Core.swift"])
        #expect(s.runsNothing)
        #expect(s.changedModules.isEmpty)
        #expect(s.triviaOnlyFiles == ["Sources/Core/Core.swift"])
        #expect(s.triviaOnlyFilesWarning == "warning: no tests selected; 1 changed Swift file changes only comments and white space and was left out: Sources/Core/Core.swift")
        #expect(s.explanation.contains("Left out (comments and white space only): Sources/Core/Core.swift"))
    }

    @Test func aTestFileWhoseChangeTouchesOnlyTriviaIsLeftOut() {
        let s = Self.select(
            ["/pkg/Tests/CoreTests/CoreTests.swift", "/pkg/Sources/Other/Other.swift"],
            triviaOnly: ["/pkg/Tests/CoreTests/CoreTests.swift"]
        )
        #expect(s.testTargets.map(\.target) == ["FeatureTests"])
        #expect(s.triviaOnlyFiles == ["Tests/CoreTests/CoreTests.swift"])
        #expect(s.triviaOnlyFilesWarning == "warning: 1 changed Swift file changes only comments and white space and was left out: Tests/CoreTests/CoreTests.swift")
    }

    @Test func aChangeToCodeCounts() {
        let s = Self.select(["/pkg/Sources/Other/Other.swift"], triviaOnly: [])
        #expect(s.testTargets.map(\.target) == ["FeatureTests"])
        #expect(s.triviaOnlyFiles == nil)
        #expect(s.triviaOnlyFilesWarning == nil)
        #expect(!s.explanation.contains("comments and white space"))
    }

    /// Only a Swift file is compared; another file a target owns, such as a
    /// fixture, counts as changed whatever the closure says.
    @Test func onlyASwiftFileIsCompared() {
        let fixture = "/pkg/Tests/FeatureTests/Resources/sample.json"
        let s = Self.select([fixture], triviaOnly: [fixture])
        #expect(s.testTargets.map(\.target) == ["FeatureTests"])
        #expect(s.triviaOnlyFiles == nil)
    }

    /// A file the map names counts as changed, since a test may read it as
    /// text, where its comments are part of what it reads.
    @Test func aFileTheMapNamesCountsAsChanged() throws {
        let map = try SelectorTests.map(#"{"entries": [{"paths": ["Sources/Core/Core.swift"], "testTargets": ["CoreTests"]}]}"#)
        let s = Self.select(["/pkg/Sources/Core/Core.swift"], triviaOnly: ["/pkg/Sources/Core/Core.swift"], map: map)
        #expect(s.changedModules == ["Core"])
        #expect(s.testTargets.map(\.target) == ["CoreTests", "FeatureTests"])
        #expect(s.triviaOnlyFiles == nil)
    }

    /// When every test runs, the files aren't left out, and the warning
    /// isn't given; the explanation still lists them.
    @Test func whenEveryTestRunsNoFileIsLeftOut() {
        let s = Self.select(["/pkg/Package.swift", "/pkg/Sources/Core/Core.swift"], triviaOnly: ["/pkg/Sources/Core/Core.swift"])
        #expect(s.runAllReason == "Package.swift changed")
        #expect(s.triviaOnlyFiles == ["Sources/Core/Core.swift"])
        #expect(s.triviaOnlyFilesWarning == nil)
        #expect(s.explanation.contains("Comments and white space only: Sources/Core/Core.swift"))
    }

    @Test func theWarningCountsTheFilesAndListsTen() {
        let files = (1...12).map { index in
            "/pkg/Sources/Core/File\(index).swift"
        }
        let s = Self.select(files, triviaOnly: Set(files))
        let listed = (1...10).map { index in
            "Sources/Core/File\(index).swift"
        }
        #expect(s.triviaOnlyFilesWarning == "warning: no tests selected; 12 changed Swift files change only comments and white space and were left out: \(listed.joined(separator: ", ")) and 2 more")
    }

    @Test func jsonListsTheFilesLeftOut() throws {
        let s = Self.select(["/pkg/Sources/Core/Core.swift"], triviaOnly: ["/pkg/Sources/Core/Core.swift"])
        let json = try JSONSerialization.jsonObject(with: Data(try s.json().utf8)) as? [String: Any]
        #expect(json?["triviaOnlyFiles"] as? [String] == ["Sources/Core/Core.swift"])
    }

    /// Like the other keys added since the first release, `triviaOnlyFiles`
    /// is present only when there are any, so that JSON written before it
    /// still decodes.
    @Test func jsonLeavesTheKeyOutWhenNoFileIsLeftOut() throws {
        let s = Self.select(["/pkg/Sources/Other/Other.swift"], triviaOnly: [])
        let json = try s.json()
        let object = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
        #expect(object?["triviaOnlyFiles"] == nil)
        #expect(try JSONDecoder().decode(Selection.self, from: Data(json.utf8)) == s)
    }

    /// Selects `changed` in `SelectorTests`' package, where the change to
    /// each of `triviaOnly` touches only comments and white space.
    static func select(_ changed: [String], triviaOnly: Set<String>, map: TestMap = .empty) -> Selection {
        let options = AffectedTestsCore.Selector.Options(testMap: map) { path in
            triviaOnly.contains(path)
        }
        let selector = Selector(project: Project.Model(root: SelectorTests.unit), options: options) { path in
            SelectorTests.files[path].map(TokenScanner.scan)
        }
        return selector.select(changedFiles: changed)
    }
}
