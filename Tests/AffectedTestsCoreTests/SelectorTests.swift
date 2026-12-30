@testable import AffectedTestsCore
import Foundation
import TestSupport
import Testing

/// Package layout used by these tests:
///
///   Core  <-  Feature  <-  App(executable)
///   Other
///   CoreTests     imports Core
///   FeatureTests  FeatureTests.swift imports Feature, OtherTests.swift imports Other,
///                 Fixtures.swift is a helper, Resources/sample.json is a fixture
@Suite struct SelectorTests {
    @Test func leafModuleChangeSelectsOnlyItsImporters() {
        let s = self.select(["/pkg/Sources/Other/Other.swift"])
        #expect(s.affectedModules == ["Other"])
        #expect(s.testTargets.map(\.target) == ["FeatureTests"])
        #expect(s.testTargets[0].types == ["OtherTests"])
        #expect(s.filterRegex == #"^FeatureTests\.(?:OtherTests)/"#)
    }

    @Test func coreChangePropagatesToDependents() {
        let s = self.select(["/pkg/Sources/Core/Core.swift"])
        #expect(s.changedModules == ["Core"])
        #expect(s.affectedModules == ["App", "Core", "Feature"])
        #expect(s.filterRegex == #"^CoreTests\.(?:AddTests)/|^CoreTests\.(?:freeAdd)\(|^FeatureTests\.(?:DoubleTests)/"#)
    }

    @Test func changedTestFileRunsItsOwnTests() {
        let s = self.select(["/pkg/Tests/CoreTests/CoreTests.swift"])
        #expect(s.affectedModules.isEmpty)
        #expect(s.testTargets.map(\.target) == ["CoreTests"])
        #expect(!s.testTargets[0].all)
    }

    @Test func aFixtureChangeRunsTheWholeTestTarget() {
        let s = self.select(["/pkg/Tests/FeatureTests/Resources/sample.json"])
        #expect(s.testTargets.count == 1)
        #expect(s.testTargets[0].all)
        #expect(s.filterRegex == #"^FeatureTests\."#)
    }

    /// A helper runs the tests of the files that use it, and no test file
    /// uses `Fixtures` (row 64).
    @Test func aHelperThatNoTestFileUsesSelectsNothing() {
        let s = self.select(["/pkg/Tests/FeatureTests/Fixtures.swift"])
        #expect(s.testTargets.isEmpty)
        #expect(s.filterRegex == nil)
    }

    @Test(arguments: ["/pkg/Package.swift", "/pkg/Package.resolved", "/pkg/Package@swift-6.0.swift"])
    func manifestChangeRunsEverything(file: String) {
        let s = self.select([file, "/pkg/Sources/Other/Other.swift"])
        #expect(s.runAllReason != nil)
        #expect(s.swiftTestArguments.isEmpty)
    }

    /// The map decides what a change selects, so a change to it, a deleted
    /// map included, runs everything, as one to the manifest does (row 78).
    @Test func aChangeToTheMapRunsEverything() {
        let s = self.select(["/pkg/.affected-tests.json"])
        #expect(s.runAllReason == ".affected-tests.json changed")
        #expect(s.ignoredFiles.isEmpty)
        #expect(s.swiftTestArguments.isEmpty)
        #expect(s.explanation.hasPrefix("Run all tests: .affected-tests.json changed."))
    }

    /// A file the map declares to affect no tests is left out, without a
    /// warning, and doesn't run everything; another unowned file still does
    /// (rows 76 and 31).
    @Test func aFileTheMapDeclaresUnaffectedIsLeftOut() throws {
        let map = try Self.map(#"{"unaffectedPaths": ["*.md"]}"#)
        let quiet = self.select(["/pkg/README.md", "/pkg/Sources/Other/Other.swift"], options: .init(testMap: map))
        #expect(quiet.ignoredFiles.isEmpty)
        #expect(quiet.ignoredFilesWarning == nil)
        #expect(quiet.filterRegex == #"^FeatureTests\.(?:OtherTests)/"#)
        let unowned = AffectedTestsCore.Selector.Options(testMap: map)
        #expect(self.select(["/pkg/README.md"], options: unowned).runsNothing)
        #expect(self.select(["/pkg/README.md", "/pkg/notes.txt"], options: unowned).runAllReason == Self.unowned("notes.txt"))
    }

    /// An entry's mapping, and a target's ownership, count before
    /// `unaffectedPaths` (row 76).
    @Test func aMappedOrOwnedFileIsNotLeftOutByUnaffectedPaths() throws {
        let map = try Self.map(#"{"entries": [{"paths": ["docs/tested.md"], "testTargets": ["CoreTests"]}], "unaffectedPaths": ["**/*.md", "Tests"]}"#)
        let mapped = self.select(["/pkg/docs/tested.md"], options: .init(testMap: map))
        #expect(mapped.testTargets.map(\.target) == ["CoreTests"])
        let owned = self.select(["/pkg/Tests/FeatureTests/Resources/sample.json"], options: .init(testMap: map))
        #expect(owned.testTargets.map(\.target) == ["FeatureTests"])
    }

    /// The paths are checked against the files git tracks and the changed
    /// ones, so a deleted file that a path matched still counts (row 77).
    @Test func checkingPathsReportsThoseThatMatchNoFile() throws {
        let map = try Self.map(#"{"entries": [{"paths": ["data", "../golden"], "testTargets": ["CoreTests"]}], "unaffectedPaths": ["*.md"]}"#)
        let selector = Selector(project: Project.Model(root: Self.unit), options: .init(testMap: map)) { _ in nil }
        let selection = selector.select(changedFiles: ["/golden/gone.txt"])
        let checked = selector.checkingPaths(selection, trackedFiles: ["pkg/README.md"], in: "/", changedFiles: ["/golden/gone.txt"])
        #expect(checked.unmatchedPaths == ["data"])
        #expect(checked.testTargets == selection.testTargets)
        let all = selector.checkingPaths(selection, trackedFiles: ["pkg/README.md", "pkg/data/a.txt"], in: "/", changedFiles: ["/golden/gone.txt"])
        #expect(all.unmatchedPaths == nil)
        // A changed file outside the working tree matches nothing of it.
        let outside = selector.checkingPaths(selection, trackedFiles: ["README.md"], in: "/pkg", changedFiles: ["/golden/gone.txt"])
        #expect(outside.unmatchedPaths == ["data"])
    }

    /// Only the package's own map runs everything: a file of the same name
    /// elsewhere is any other file (row 78).
    @Test func aMapOutsideThePackageRootIsAnyOtherFile() {
        let s = self.select(["/pkg/Tests/.affected-tests.json", "/other/.affected-tests.json"])
        #expect(s.runAllReason == Self.unowned("Tests/.affected-tests.json"))
        #expect(s.ignoredFiles == ["Tests/.affected-tests.json", "../other/.affected-tests.json"])
    }

    /// A changed file inside the package that no target owns runs every
    /// test by default, since a test may read it; one outside the package is
    /// ignored, and warned of (row 31).
    @Test func unownedFilesRunEverythingByDefault() {
        let s = self.select(["/pkg/README.md"])
        #expect(s.runAllReason == "README.md belongs to no target (unaffectedPaths in .affected-tests.json leaves it out)")
        #expect(s.ignoredFiles == ["README.md"])
        #expect(s.swiftTestArguments == [])
        #expect(s.ignoredFilesWarning == nil)
        let outside = self.select(["/AR.md"])
        #expect(outside.runsNothing)
        #expect(outside.ignoredFiles == ["../AR.md"])
    }

    /// One form for every ignored file, relative to the package, in the
    /// JSON and in the explanation (row 58).
    @Test func ignoredFilesInsideAndOutsideThePackageAreNamedRelativeToIt() throws {
        let s = self.select(["/pkg/README.md", "/AR.md", "/docs/guide.md"])
        #expect(s.ignoredFiles == ["README.md", "../AR.md", "../docs/guide.md"])
        // The README runs everything, so none of them is called ignored
        // (row 85).
        #expect(s.explanation.hasSuffix("No target: README.md, ../AR.md, ../docs/guide.md"))
        let object = try JSONSerialization.jsonObject(with: Data(s.json().utf8)) as? [String: Any]
        #expect(object?["ignoredFiles"] as? [String] == ["README.md", "../AR.md", "../docs/guide.md"])
    }

    /// `--ignore-unowned`: such a file is ignored, as before row 31.
    @Test func unownedFilesCanBeIgnored() {
        let s = self.select(["/pkg/README.md"], options: .init(runAllOnUnownedFiles: false))
        #expect(s.runsNothing)
        #expect(s.ignoredFiles == ["README.md"])
        #expect(s.swiftTestArguments == ["--skip", ".*"])
    }

    @Test func resourceInSourceTargetCountsAsModuleChange() {
        let s = self.select(["/pkg/Sources/Feature/Resources/data.json"])
        #expect(s.changedModules == ["Feature"])
        #expect(s.testTargets.map(\.target) == ["FeatureTests"])
        #expect(s.testTargets[0].types == ["DoubleTests"])
    }

    @Test func deletedSourceFileStillMapsToItsTarget() {
        let s = self.select(["/pkg/Sources/Core/Removed.swift"])
        #expect(s.changedModules == ["Core"])
    }

    @Test func buildOutputIsNeverAChange() {
        let options = AffectedTestsCore.Selector.Options(runAllOnUnownedFiles: true)
        let s = self.select(["/pkg/.build/debug/Core.swift", "/pkg/.swiftpm/config"], options: options)
        #expect(s.runAllReason == nil)
        #expect(s.ignoredFiles.isEmpty)
        #expect(s.runsNothing)
    }

    @Test func aFileInANestedTargetBelongsToTheDeepestTarget() {
        let unit = Project.Unit(
            directory: Self.root,
            targets: [
                .init(name: "Core", moduleName: "Core", kind: .library, directory: "/pkg/Sources/Core", sources: [], dependencies: []),
                .init(name: "CoreParts", moduleName: "CoreParts", kind: .library, directory: "/pkg/Sources/Core/Parts", sources: [], dependencies: []),
            ]
        )
        let inner = self.select(["/pkg/Sources/Core/Parts/New.swift"], unit: unit)
        let outer = self.select(["/pkg/Sources/Core/New.swift"], unit: unit)
        #expect(inner.changedModules == ["CoreParts"])
        #expect(outer.changedModules == ["Core"])
    }

    @Test func aDeletedTestFileAddsOnlyAReason() {
        let deleted = "/pkg/Tests/CoreTests/Removed.swift"
        let alone = self.select([deleted])
        let withAnother = self.select([deleted, "/pkg/Tests/CoreTests/CoreTests.swift"])
        #expect(alone.runsNothing)
        #expect(withAnother.testTargets.count == 1)
        let core = withAnother.testTargets[0]
        #expect(core.types == ["AddTests"])
        #expect(core.functions == ["freeAdd"])
        #expect(core.reasons == ["Tests/CoreTests/Removed.swift: deleted", "Tests/CoreTests/CoreTests.swift: test file changed"])
    }

    @Test func twoChangedFilesInOneTestTargetBothRun() {
        let s = self.select(["/pkg/Tests/FeatureTests/FeatureTests.swift", "/pkg/Tests/FeatureTests/OtherTests.swift"])
        #expect(s.testTargets.map(\.target) == ["FeatureTests"])
        #expect(s.testTargets[0].types == ["DoubleTests", "OtherTests"])
        #expect(!s.testTargets[0].all)
    }

    @Test func aChangedTestFileWithNoSuitesOrTestsRunsTheWholeTarget() {
        let loose = "/pkg/Tests/FeatureTests/Loose.swift"
        let files = Self.files.merging([loose: "import Testing\nfunc register() { @Test func inner() {} }\n"]) { _, new in
            new
        }
        let s = self.select([loose], files: files)
        #expect(s.testTargets.map(\.target) == ["FeatureTests"])
        #expect(s.testTargets[0].all)
        #expect(s.testTargets[0].reasons == ["Tests/FeatureTests/Loose.swift: test file changed; no test containers found, running the whole target"])
    }

    @Test func anImporterThatCannotBeReadIsLeftOut() {
        let unit = Self.unit(addingSource: "/pkg/Tests/CoreTests/Unreadable.swift", toTarget: "CoreTests")
        let s = self.select(["/pkg/Sources/Core/Core.swift"], unit: unit)
        let core = s.testTargets.first { target in
            target.target == "CoreTests"
        }
        #expect(core?.types == ["AddTests"])
        #expect(core?.functions == ["freeAdd"])
        #expect(core?.reasons == ["Tests/CoreTests/CoreTests.swift: imports Core"])
    }

    /// A helper that imports an affected module runs the tests of the files
    /// that use it, and none uses `FeatureHelpers` (row 64).
    @Test func aHelperImportingAnAffectedModuleRunsOnlyTheTestsThatUseIt() {
        let helper = "/pkg/Tests/FeatureTests/FeatureHelpers.swift"
        let unit = Self.unit(addingSource: helper, toTarget: "FeatureTests")
        let files = Self.files.merging([helper: "import Feature\nenum FeatureHelpers { static let n = 1 }\n"]) { _, new in
            new
        }
        let s = self.select(["/pkg/Sources/Feature/Feature.swift"], unit: unit, files: files)
        #expect(s.testTargets.map(\.target) == ["FeatureTests"])
        #expect(!s.testTargets[0].all)
        #expect(s.testTargets[0].types == ["DoubleTests"])
        #expect(s.testTargets[0].reasons.contains("Tests/FeatureTests/FeatureHelpers.swift: helper imports Feature"))
    }

    /// Swift Testing names a test in a nested suite `CoreTests.Outer/Inner/…`,
    /// so the top-level type's alternative runs it, as row 51 measured. The
    /// file is selected through `Outer`, not as the whole target (row 52).
    @Test func aSuiteNestedInATopLevelTypeIsSelectedThroughThatType() {
        let nested = "/pkg/Tests/CoreTests/NestedTests.swift"
        let unit = Self.unit(addingSource: nested, toTarget: "CoreTests")
        let source = """
            import Testing
            enum Outer {
                @Suite struct Inner { @Test func inner() {} }
            }
            extension Outer.Inner { @Test func extended() {} }
            """
        let files = Self.files.merging([nested: source]) { _, new in
            new
        }
        let s = self.select([nested], unit: unit, files: files)
        #expect(s.testTargets.map(\.target) == ["CoreTests"])
        #expect(!s.testTargets[0].all)
        #expect(s.testTargets[0].types == ["Outer"])
        #expect(s.testTargets[0].functions.isEmpty)
        #expect(s.filterRegex == #"^CoreTests\.(?:Outer)/"#)
    }

    /// A helper with a method named `test…` that XCTest doesn't run, as
    /// `LineScanner`, runs no suite of its own, where it ran one with no
    /// tests in it (row 70); and the tests of the files that use it, of
    /// which there are none (row 64).
    @Test func aChangedHelperWithAMethodNamedTestRunsNoSuiteOfItsOwn() {
        let helper = "/pkg/Tests/CoreTests/LineScanner.swift"
        let unit = Self.unit(addingSource: helper, toTarget: "CoreTests")
        let source = "struct LineScanner {\n    static func testDeclarations(in source: String) -> Int { 0 }\n}\n"
        let files = Self.files.merging([helper: source]) { _, new in
            new
        }
        let s = self.select([helper], unit: unit, files: files)
        #expect(s.testTargets.isEmpty)
    }

    /// Its helper runs the tests of the files that use it, and none uses
    /// `makeOther` (row 64).
    @Test func aChangedTestFileWithAHelperBesideItsTestsRunsItsOwnTestsWhenNothingUsesIt() {
        let shared = "/pkg/Tests/FeatureTests/SharedTests.swift"
        let unit = Self.unit(addingSource: shared, toTarget: "FeatureTests")
        let files = Self.files.merging([shared: Self.sharedTests]) { _, new in
            new
        }
        let s = self.select([shared], unit: unit, files: files)
        #expect(s.testTargets.map(\.target) == ["FeatureTests"])
        #expect(!s.testTargets[0].all)
        #expect(s.testTargets[0].types == ["SharedTests"])
        #expect(s.testTargets[0].reasons == ["Tests/FeatureTests/SharedTests.swift: test file with helpers changed"])
    }

    @Test func aTestFileWithAHelperBesideItsTestsThatImportsAnAffectedModuleRunsItsOwnTests() {
        let shared = "/pkg/Tests/FeatureTests/SharedTests.swift"
        let unit = Self.unit(addingSource: shared, toTarget: "FeatureTests")
        let files = Self.files.merging([shared: Self.sharedTests]) { _, new in
            new
        }
        let s = self.select(["/pkg/Sources/Other/Other.swift"], unit: unit, files: files)
        #expect(s.testTargets.map(\.target) == ["FeatureTests"])
        #expect(!s.testTargets[0].all)
        #expect(s.testTargets[0].types == ["OtherTests", "SharedTests"])
        #expect(s.testTargets[0].reasons.contains("Tests/FeatureTests/SharedTests.swift: test file with helpers imports Other"))
    }

    @Test func aTestFileWithOnlyPrivateHelpersRunsItsOwnTests() {
        let own = "/pkg/Tests/FeatureTests/OwnTests.swift"
        let unit = Self.unit(addingSource: own, toTarget: "FeatureTests")
        let source = "import Testing\n@Suite struct OwnTests { @Test func own() {} }\nprivate func makeOwn() -> Int { 1 }\n"
        let files = Self.files.merging([own: source]) { _, new in
            new
        }
        let s = self.select([own], unit: unit, files: files)
        #expect(s.testTargets[0].types == ["OwnTests"])
        #expect(!s.testTargets[0].all)
    }

    @Test func aFileOutsideThePackageThatTheMapNamesSelectsItsTests() throws {
        let map = try Self.map(#"{"entries": [{"paths": ["../golden/**"], "testFiles": ["Tests/CoreTests/CoreTests.swift"]}]}"#)
        let s = self.select(["/golden/cases/hard.stdout"], options: .init(testMap: map))
        #expect(s.ignoredFiles.isEmpty)
        #expect(s.testTargets.map(\.target) == ["CoreTests"])
        #expect(s.testTargets[0].types == ["AddTests"])
        #expect(s.testTargets[0].functions == ["freeAdd"])
        #expect(s.testTargets[0].reasons == ["Tests/CoreTests/CoreTests.swift: ../golden/cases/hard.stdout changed, which .affected-tests.json maps with \"../golden/**\" to it"])
    }

    @Test func aFileTheMapNamesIsNotUnowned() throws {
        let map = try Self.map(#"{"entries": [{"paths": ["docs"], "testTargets": ["FeatureTests"]}]}"#)
        let options = AffectedTestsCore.Selector.Options(runAllOnUnownedFiles: true, testMap: map)
        let s = self.select(["/pkg/docs/guide.md"], options: options)
        #expect(s.runAllReason == nil)
        #expect(s.ignoredFiles.isEmpty)
        #expect(s.testTargets.map(\.target) == ["FeatureTests"])
        #expect(s.testTargets[0].all)
        #expect(s.testTargets[0].reasons == ["docs/guide.md changed, which .affected-tests.json maps with \"docs\" to the whole target"])
    }

    @Test func aSourceFileTheMapNamesAlsoSelectsItsImporters() throws {
        let map = try Self.map(#"{"entries": [{"paths": ["Sources/App"], "testTargets": ["CoreTests"]}]}"#)
        let s = self.select(["/pkg/Sources/App/main.swift"], options: .init(testMap: map))
        #expect(s.changedModules == ["App"])
        #expect(s.testTargets.map(\.target) == ["CoreTests"])
        #expect(s.testTargets[0].all)
    }

    @Test func twoFilesTheMapNamesAddUp() throws {
        let map = try Self.map(#"{"entries": [{"paths": ["docs", "data"], "testTargets": ["FeatureTests"]}]}"#)
        let s = self.select(["/pkg/docs/guide.md", "/pkg/data/a.txt"], options: .init(testMap: map))
        #expect(s.testTargets.map(\.target) == ["FeatureTests"])
        #expect(s.testTargets[0].reasons == [
            "docs/guide.md changed, which .affected-tests.json maps with \"docs\" to the whole target",
            "data/a.txt changed, which .affected-tests.json maps with \"data\" to the whole target",
        ])
    }

    /// The map names the file for its tests, and the file didn't change, so
    /// its helper doesn't widen what it runs (row 79).
    @Test func aTestFileWithAHelperThatTheMapNamesRunsItsOwnTests() throws {
        let shared = "/pkg/Tests/FeatureTests/SharedTests.swift"
        let unit = Self.unit(addingSource: shared, toTarget: "FeatureTests")
        let files = Self.files.merging([shared: Self.sharedTests]) { _, new in
            new
        }
        let json = #"{"entries": [{"paths": ["data"], "testFiles": ["Tests/FeatureTests/SharedTests.swift"]}]}"#
        let map = try TestMap(json: Data(json.utf8), unit: unit, boundary: "/")
        let s = self.select(["/pkg/data/a.txt"], options: .init(testMap: map), unit: unit, files: files)
        #expect(s.testTargets.map(\.target) == ["FeatureTests"])
        #expect(!s.testTargets[0].all)
        #expect(s.testTargets[0].types == ["SharedTests"])
        #expect(s.testTargets[0].reasons == ["Tests/FeatureTests/SharedTests.swift: data/a.txt changed, which .affected-tests.json maps with \"data\" to it"])
    }

    @Test func aTestFileTheMapNamesThatCannotBeReadRunsTheWholeTarget() throws {
        let unreadable = "/pkg/Tests/CoreTests/Unreadable.swift"
        let unit = Self.unit(addingSource: unreadable, toTarget: "CoreTests")
        let json = #"{"entries": [{"paths": ["data"], "testFiles": ["Tests/CoreTests/Unreadable.swift"]}]}"#
        let map = try TestMap(json: Data(json.utf8), unit: unit, boundary: "/")
        let s = self.select(["/pkg/data/a.txt"], options: .init(testMap: map), unit: unit)
        #expect(s.testTargets.map(\.target) == ["CoreTests"])
        #expect(s.testTargets[0].all)
        #expect(s.testTargets[0].reasons == ["data/a.txt changed, which .affected-tests.json maps with \"data\" to Tests/CoreTests/Unreadable.swift, which can't be read; running the whole target"])
    }

    @Test func aHelperTheMapNamesRunsTheWholeTarget() throws {
        let map = try Self.map(#"{"entries": [{"paths": ["../golden"], "testFiles": ["Tests/FeatureTests/Fixtures.swift"]}]}"#)
        let s = self.select(["/golden/a.txt", "/pkg/README.md"], options: .init(runAllOnUnownedFiles: false, testMap: map))
        #expect(s.ignoredFiles == ["README.md"])
        #expect(s.testTargets.map(\.target) == ["FeatureTests"])
        #expect(s.testTargets[0].all)
        #expect(s.testTargets[0].reasons == ["../golden/a.txt changed, which .affected-tests.json maps with \"../golden\" to Tests/FeatureTests/Fixtures.swift, a helper; running the whole target"])
    }

    @Test func aChangedExecutableRunsTheTestTargetThatDependsOnIt() {
        let s = self.select(["/pkg/Sources/App/main.swift"], unit: Self.programUnit)
        #expect(s.testTargets.map(\.target) == ["AppTests"])
        #expect(s.testTargets[0].all)
        #expect(s.testTargets[0].reasons == ["depends on App, an executable target the change affects; running the whole target"])
    }

    @Test func aChangeAnExecutableDependsOnRunsTheTestTargetThatDependsOnIt() {
        let s = self.select(["/pkg/Sources/Core/Core.swift"], unit: Self.programUnit)
        let appTests = s.testTargets.first { selection in
            selection.target == "AppTests"
        }
        #expect(appTests?.all == true)
        #expect(appTests?.reasons == [
            "depends on App, an executable target the change affects; running the whole target",
            "depends on Dyn, a target of a dynamic library the change affects; running the whole target",
        ])
    }

    @Test func aChangedTargetOfADynamicLibraryRunsTheTestTargetThatDependsOnIt() {
        let s = self.select(["/pkg/Sources/Dyn/Dyn.swift"], unit: Self.programUnit)
        #expect(s.testTargets.map(\.target) == ["AppTests"])
        #expect(s.testTargets[0].reasons == ["depends on Dyn, a target of a dynamic library the change affects; running the whole target"])
    }

    @Test func aProgramTheChangeDoesNotAffectSelectsNothing() {
        let s = self.select(["/pkg/Sources/Other/Other.swift"], unit: Self.programUnit)
        #expect(!s.testTargets.map(\.target).contains("AppTests"))
    }

    @Test func aSelectorWorksWithAnotherScanner() throws {
        let directory = try TemporaryDirectory()
        defer {
            directory.remove()
        }
        let source = try directory.write("", to: "Sources/Core/Core.swift")
        let test = try directory.write("uses Core\nsuite CoreSuite\ntest checksCore\n", to: "Tests/CoreTests/CoreTests.swift")
        let other = try directory.write("uses Other\ntest checksOther\n", to: "Tests/CoreTests/OtherTests.swift")
        let targets: [Project.Target] = [
            .init(name: "Core", moduleName: "Core", kind: .library, directory: directory.path(of: "Sources/Core"), sources: [source], dependencies: []),
            .init(name: "CoreTests", moduleName: "CoreTests", kind: .test, directory: directory.path(of: "Tests/CoreTests"), sources: [test, other], dependencies: ["Core"]),
        ]
        let selector = Selector(project: Project.Model(root: Project.Unit(directory: directory.path, targets: targets)), scanner: LineScanner.self)
        let selection = selector.select(changedFiles: [source])
        #expect(selection.filterRegex == #"^CoreTests\.(?:CoreSuite)/|^CoreTests\.(?:checksCore)\("#)
    }

    @Test func optionsDefaultToTheManifestsAndRunningEverythingForUnownedFiles() {
        let options = AffectedTestsCore.Selector.Options()
        #expect(options.runAllOnUnownedFiles)
        #expect(options.runAllFiles == ["Package.swift", "Package.resolved", ".affected-tests.json"])
    }

    @Test func selectorReadsTestFilesFromDiskByDefault() throws {
        let directory = try TemporaryDirectory()
        defer {
            directory.remove()
        }
        let source = try directory.write("public let core = 1\n", to: "Sources/Core/Core.swift")
        let test = try directory.write("import Testing\nimport Core\n@Test func core() {}\n", to: "Tests/CoreTests/CoreTests.swift")
        let targets: [Project.Target] = [
            .init(name: "Core", moduleName: "Core", kind: .library, directory: directory.path(of: "Sources/Core"), sources: [source], dependencies: []),
            .init(name: "CoreTests", moduleName: "CoreTests", kind: .test, directory: directory.path(of: "Tests/CoreTests"), sources: [test], dependencies: ["Core"]),
        ]
        let selector = Selector(project: Project.Model(root: Project.Unit(directory: directory.path, targets: targets)))
        let selection = selector.select(changedFiles: [source])
        #expect(selection.filterRegex == #"^CoreTests\.(?:core)\("#)
    }

    /// A test case whose base the file doesn't show runs its whole target,
    /// and the reason names the key that would narrow it (row 71).
    @Test func aChangedClassWithAnUnknownBaseRunsTheWholeTargetAndSaysWhy() {
        let helper = "/pkg/Tests/CoreTests/OutputTests.swift"
        let unit = Self.unit(addingSource: helper, toTarget: "CoreTests")
        let files = Self.files.merging([helper: "import Core\nfinal class OutputTests: BaseCase { func testA() {} }\n"]) { _, new in
            new
        }
        let changed = self.select([helper], unit: unit, files: files)
        #expect(changed.testTargets[0].all)
        let hint = "its test…() methods in OutputTests run as tests only if .affected-tests.json's xcTestCases names OutputTests or its superclass, BaseCase"
        #expect(changed.testTargets[0].reasons == ["Tests/CoreTests/OutputTests.swift: helper file changed; \(hint)"])
        let importer = self.select(["/pkg/Sources/Core/Core.swift"], unit: unit, files: files)
        #expect(importer.testTargets[0].reasons.contains("Tests/CoreTests/OutputTests.swift: helper imports Core; \(hint)"))
    }

    @Test func aChangedExtensionInAFileOfItsOwnSaysWhichNameWouldNarrowIt() {
        let helper = "/pkg/Tests/CoreTests/More.swift"
        let unit = Self.unit(addingSource: helper, toTarget: "CoreTests")
        let files = Self.files.merging([helper: "extension OutputTests { func testMore() {} }\n"]) { _, new in
            new
        }
        let s = self.select([helper], unit: unit, files: files)
        let hint = "its test…() methods in OutputTests run as tests only if .affected-tests.json's xcTestCases names OutputTests"
        #expect(s.testTargets[0].reasons == ["Tests/CoreTests/More.swift: helper file changed; \(hint)"])
    }

    /// The selector reads files with the names the map gives, so a class
    /// the map names is a test case, and its file runs only its tests.
    @Test func theMapsXCTestCasesNarrowWhatAChangedTestCaseRuns() throws {
        let directory = try TemporaryDirectory()
        defer {
            directory.remove()
        }
        let test = try directory.write("import XCTest\nfinal class OutputTests: BaseCase { func testA() {} }\n", to: "Tests/CoreTests/OutputTests.swift")
        let target = Project.Target(name: "CoreTests", moduleName: "CoreTests", kind: .test, directory: directory.path(of: "Tests/CoreTests"), sources: [test], dependencies: [])
        let unit = Project.Unit(directory: directory.path, targets: [target])
        let options = AffectedTestsCore.Selector.Options(testMap: TestMap(entries: [], xcTestCases: XCTestCases(["BaseCase"])))
        let selection = Selector(project: Project.Model(root: unit), options: options).select(changedFiles: [test])
        #expect(selection.filterRegex == #"^CoreTests\.(?:OutputTests)/"#)
        #expect(Selector(project: Project.Model(root: unit)).select(changedFiles: [test]).testTargets[0].all)
    }

    /// The reason a changed file that no target owns runs everything.
    static func unowned(_ file: String) -> String {
        "\(file) belongs to no target (unaffectedPaths in .affected-tests.json leaves it out)"
    }

    func select(
        _ changed: [String],
        options: AffectedTestsCore.Selector.Options = .init(),
        unit: Project.Unit = Self.unit,
        files: [String: String] = Self.files
    ) -> Selection {
        let selector = Selector(project: Project.Model(root: unit), options: options) { path in
            files[path].map(TokenScanner.scan)
        }
        return selector.select(changedFiles: changed)
    }

    /// The map `json` of the package layout, in a repository at `/`.
    static func map(_ json: String) throws -> TestMap {
        try TestMap(json: Data(json.utf8), unit: Self.unit, boundary: "/")
    }

    /// The package layout with one more source in the test target `name`.
    static func unit(addingSource source: String, toTarget name: String) -> Project.Unit {
        let targets = Self.unit.targets.map { target in
            guard target.name == name else {
                return target
            }
            return Project.Target(
                name: target.name,
                moduleName: target.moduleName,
                kind: target.kind,
                directory: target.directory,
                sources: target.sources + [source],
                dependencies: target.dependencies
            )
        }
        return Project.Unit(directory: Self.root, targets: targets)
    }

    static let root = "/pkg"
    static let unit = Project.Unit(
        directory: Self.root,
        targets: [
            .init(name: "Core", moduleName: "Core", kind: .library, directory: "/pkg/Sources/Core", sources: ["/pkg/Sources/Core/Core.swift"], dependencies: []),
            .init(name: "Feature", moduleName: "Feature", kind: .library, directory: "/pkg/Sources/Feature", sources: ["/pkg/Sources/Feature/Feature.swift"], dependencies: ["Core"]),
            .init(name: "App", moduleName: "App", kind: .executable, directory: "/pkg/Sources/App", sources: ["/pkg/Sources/App/main.swift"], dependencies: ["Feature"]),
            .init(name: "Other", moduleName: "Other", kind: .library, directory: "/pkg/Sources/Other", sources: ["/pkg/Sources/Other/Other.swift"], dependencies: []),
            .init(name: "CoreTests", moduleName: "CoreTests", kind: .test, directory: "/pkg/Tests/CoreTests", sources: ["/pkg/Tests/CoreTests/CoreTests.swift"], dependencies: ["Core"]),
            .init(
                name: "FeatureTests",
                moduleName: "FeatureTests",
                kind: .test,
                directory: "/pkg/Tests/FeatureTests",
                sources: [
                    "/pkg/Tests/FeatureTests/FeatureTests.swift",
                    "/pkg/Tests/FeatureTests/OtherTests.swift",
                    "/pkg/Tests/FeatureTests/Fixtures.swift",
                ],
                dependencies: ["Feature", "Other"]
            ),
        ]
    )

    /// The package layout with a test target that runs the executable `App`
    /// and loads `Dyn`, a dynamic library's target that depends on `Core`,
    /// importing neither (row 54).
    static let programUnit = Project.Unit(
        directory: Self.root,
        targets: Self.unit.targets + [
            .init(name: "Dyn", moduleName: "Dyn", kind: .library, directory: "/pkg/Sources/Dyn", sources: ["/pkg/Sources/Dyn/Dyn.swift"], dependencies: ["Core"], isInDynamicLibrary: true),
            .init(name: "AppTests", moduleName: "AppTests", kind: .test, directory: "/pkg/Tests/AppTests", sources: ["/pkg/Tests/AppTests/AppTests.swift"], dependencies: ["App", "Dyn", "Missing"]),
        ]
    )

    static let files: [String: String] = [
        "/pkg/Tests/AppTests/AppTests.swift": """
            import Foundation
            import Testing
            @Suite struct AppTests { @Test func runsTheApp() {} }
            """,
        "/pkg/Tests/CoreTests/CoreTests.swift": """
            import Testing
            @testable import Core
            @Suite struct AddTests { @Test func adds() {} }
            @Test func freeAdd() {}
            """,
        "/pkg/Tests/FeatureTests/FeatureTests.swift": """
            import XCTest
            import Feature
            final class DoubleTests: XCTestCase { func testDouble() {} }
            """,
        "/pkg/Tests/FeatureTests/OtherTests.swift": """
            import Testing
            import Other
            struct OtherTests { @Test func other() {} }
            """,
        "/pkg/Tests/FeatureTests/Fixtures.swift": """
            import Foundation
            enum Fixtures { static let n = 1 }
            """,
    ]

    /// A test file that declares, beside its suite, a helper that another
    /// test file may call: the two forms of row 60.
    static let sharedTests = """
        import Testing
        import Other
        @Suite struct SharedTests { @Test func shared() {} }
        func makeOther() -> Int { 1 }
        """
}
