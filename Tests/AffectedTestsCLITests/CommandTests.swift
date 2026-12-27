@testable import AffectedTestsCore
import AffectedTestsCLI
import Foundation
import TestSupport
import Testing

@Suite struct CommandTests {
    @Test func helpWritesTheUsage() throws {
        let run = try Self.run(["--help"])
        #expect(run.status == 0)
        #expect(run.output.first?.hasPrefix("USAGE: affected-tests [options]") == true)
        #expect(run.errors.isEmpty)
    }

    @Test func helpWithATopicWritesTheTopic() throws {
        let run = try Self.run(["--help", "cases"])
        #expect(run.status == 0)
        #expect(run.output.first == "CASES THE FILES DON'T SETTLE")
        #expect(run.errors.isEmpty)
        let unknown = try Self.run(["--help", "json"])
        #expect(unknown.status == 1)
        #expect(unknown.output.isEmpty)
        #expect(unknown.errors == [#"error: unknown help topic "json"; the topics are map, cases, model and ci"#])
    }

    @Test func aWrongArgumentIsReportedAsAnError() throws {
        let run = try Self.run(["--base"])
        #expect(run.status == 1)
        #expect(run.output.isEmpty)
        #expect(run.errors == ["error: --base needs a value"])
    }

    @Test func aChangedModuleFiltersItsImporters() throws {
        let package = try Self.package()
        defer {
            package.remove()
        }
        let run = try Self.run(package, changing: "Sources/Core/Core.swift")
        #expect(run.status == 0)
        #expect(run.output == ["--filter", #"^CoreTests\.(?:CoreTests)/"#])
    }

    @Test(arguments: BuiltIn.scannerChoices)
    func eachScannerFindsTheImporters(arguments: [String]) throws {
        let package = try Self.package()
        defer {
            package.remove()
        }
        let run = try Self.run(package, changing: "Sources/Core/Core.swift", arguments)
        #expect(run.status == 0)
        #expect(run.output == ["--filter", #"^CoreTests\.(?:CoreTests)/"#])
    }

    #if !SyntaxScanner
    @Test func withoutTheTraitTheSyntaxScannerIsAnError() throws {
        let package = try Self.package()
        defer {
            package.remove()
        }
        let run = try Self.run(package, changing: "Sources/Core/Core.swift", ["--scanner", "syntax"])
        #expect(run.status == 1)
        #expect(run.output.isEmpty)
        #expect(run.errors.first?.hasPrefix("error: the syntax scanner is not built in") == true)
    }
    #endif

    @Test func aPackagesMapSelectsTheTestsOfAFileNoTargetOwns() throws {
        let package = try Self.package()
        defer {
            package.remove()
        }
        try package.write(#"{"entries": [{"paths": ["data"], "testFiles": ["Tests/CoreTests/CoreTests.swift"]}]}"#, to: ".affected-tests.json")
        let run = try Self.run(package, changing: "data/expected.txt")
        #expect(run.status == 0)
        #expect(run.output == ["--filter", #"^CoreTests\.(?:CoreTests)/"#])
    }

    @Test func aPackagesMapMayNameFilesOfItsRepositoryOutsideIt() throws {
        let package = try Self.package(in: "pkg")
        defer {
            package.remove()
        }
        _ = try Shell.run(["git", "init", "-q"], in: package.path)
        try package.write(#"{"entries": [{"paths": ["../golden"], "testTargets": ["CoreTests"]}]}"#, to: "pkg/.affected-tests.json")
        let run = try Self.run(package, changing: "golden/cases/hard.stdout")
        #expect(run.status == 0)
        #expect(run.output == ["--filter", #"^CoreTests\."#])
        #expect(run.errors.isEmpty)
    }

    /// Row 58's case: a package in `pkg/` of its repository, and a change to
    /// a file in it and to one at the repository's top level.
    @Test func ignoredFilesInAndBesideAPackageAreNamedRelativeToIt() throws {
        let package = try Self.package(in: "pkg")
        defer {
            package.remove()
        }
        _ = try Shell.run(["git", "init", "-q"], in: package.path)
        let changes = try package.write("pkg/README.md\nAR.md\n", to: "changes.txt")
        let arguments = ["--model", package.path(of: "model.json"), "--changed-files", changes]
        let run = try Self.run(arguments + ["--ignore-unowned"])
        #expect(run.output == ["--skip", ".*"])
        #expect(run.errors == ["warning: no tests selected; 2 changed files belong to no target and were ignored: README.md, ../AR.md"])
        let ignoring = try Self.run(arguments + ["--ignore-unowned", "--format", "explain"])
        #expect(ignoring.output.last == "Ignored (no target): README.md, ../AR.md")
        // By default the README, inside the package, runs everything, and
        // both files are listed in the explanation, but not as ignored
        // (rows 31 and 85).
        let explained = try Self.run(arguments + ["--format", "explain"])
        #expect(explained.output.first == "Run all tests: README.md belongs to no target (unaffectedPaths in .affected-tests.json leaves it out).")
        #expect(explained.output.last == "No target: README.md, ../AR.md")
    }

    @Test func aPackagesMapThatLeadsOutOfItsRepositoryIsAnError() throws {
        let package = try Self.package(in: "pkg")
        defer {
            package.remove()
        }
        _ = try Shell.run(["git", "init", "-q"], in: package.path)
        try package.write(#"{"entries": [{"paths": ["../../outside"], "testTargets": ["CoreTests"]}]}"#, to: "pkg/.affected-tests.json")
        let run = try Self.run(package, changing: "golden/cases/hard.stdout")
        #expect(run.status == 1)
        #expect(run.output.isEmpty)
        #expect(run.errors == ["error: .affected-tests.json: the path \"../../outside\" leads out of \(package.path)"])
    }

    @Test func aPackageInNoRepositoryKeepsItsMapInsideIt() throws {
        let package = try Self.package(in: "pkg")
        defer {
            package.remove()
        }
        try package.write(#"{"entries": [{"paths": ["../golden"], "testTargets": ["CoreTests"]}]}"#, to: "pkg/.affected-tests.json")
        let run = try Self.run(package, changing: "pkg/Sources/Core/Core.swift")
        #expect(run.status == 1)
        #expect(run.errors == ["error: .affected-tests.json: the path \"../golden\" leads out of \(package.path(of: "pkg"))"])
    }

    @Test func explainNamesTheMapsPattern() throws {
        let package = try Self.package()
        defer {
            package.remove()
        }
        try package.write(#"{"entries": [{"paths": ["data/*.txt"], "testTargets": ["CoreTests"]}]}"#, to: ".affected-tests.json")
        let run = try Self.run(package, changing: "data/expected.txt", ["--format", "explain"])
        #expect(run.status == 0)
        #expect(run.output.contains { line in
            line.contains(#"data/expected.txt changed, which .affected-tests.json maps with "data/*.txt" to the whole target"#)
        })
    }

    @Test func aChangeToIgnoredFilesAloneWarnsOfThem() throws {
        let package = try Self.package()
        defer {
            package.remove()
        }
        let run = try Self.run(package, changing: "README.md", ["--ignore-unowned"])
        #expect(run.status == 0)
        #expect(run.output == ["--skip", ".*"])
        #expect(run.errors == ["warning: no tests selected; 1 changed file belongs to no target and was ignored: README.md"])
    }

    /// A changed file inside the package that no target owns runs every
    /// test, without a warning, unless the map names it in unaffectedPaths;
    /// --run-all-on-unowned, the default, changes nothing (row 31).
    @Test func aChangeToAnUnownedFileRunsEverythingByDefault() throws {
        let package = try Self.package()
        defer {
            package.remove()
        }
        let run = try Self.run(package, changing: "README.md")
        #expect(run.status == 0)
        #expect(run.output.isEmpty)
        #expect(run.errors.isEmpty)
        let flagged = try Self.run(package, changing: "README.md", ["--run-all-on-unowned"])
        #expect(flagged.output == run.output)
        #expect(flagged.errors == run.errors)
        try package.write(#"{"unaffectedPaths": ["*.md"]}"#, to: ".affected-tests.json")
        let declared = try Self.run(package, changing: "README.md")
        #expect(declared.output == ["--skip", ".*"])
        #expect(declared.errors.isEmpty)
    }

    /// In a git repository, --explain and --format json report a path of the
    /// map that matches no file; outside one, and in the other formats,
    /// nothing is listed (row 77).
    @Test func aPathOfTheMapThatMatchesNoFileIsReported() throws {
        let package = try Self.package()
        defer {
            package.remove()
        }
        try package.write(#"{"entries": [{"paths": ["dta/**", "Sources"], "testTargets": ["CoreTests"]}]}"#, to: ".affected-tests.json")
        let warning = #"Warning: in .affected-tests.json, the path "dta/**" matches no file"#
        let outside = try Self.run(package, changing: "Sources/Core/Core.swift", ["--format", "explain"])
        #expect(!outside.output.contains(warning))
        _ = try Shell.run(["git", "init", "-q"], in: package.path)
        _ = try Shell.run(["git", "add", "."], in: package.path)
        let explained = try Self.run(package, changing: "Sources/Core/Core.swift", ["--format", "explain"])
        #expect(explained.output.last == warning)
        let json = try Self.run(package, changing: "Sources/Core/Core.swift", ["--format", "json"])
        #expect(json.output.joined(separator: "\n").contains(#""unmatchedPaths" : ["#))
        let args = try Self.run(package, changing: "Sources/Core/Core.swift")
        #expect(args.errors.isEmpty)
    }

    /// --explain, --format explain and --format json warn of a test file
    /// that uses #filePath and that no entry of the map names; the other
    /// formats, and a map that names it, say nothing (row 83).
    @Test func aTestFileWithHiddenInputsIsReported() throws {
        let package = try Self.package()
        defer {
            package.remove()
        }
        try package.write("import Testing\nimport Core\n@Suite struct CoreTests {\n    @Test func core() { _ = URL(fileURLWithPath: #filePath) }\n}\n", to: "Tests/CoreTests/CoreTests.swift")
        let warning = "Warning: Tests/CoreTests/CoreTests.swift uses #filePath, and no entry of .affected-tests.json names it, so a change to a file it reads that way doesn't select it"
        let explained = try Self.run(package, changing: "Sources/Core/Core.swift", ["--format", "explain"])
        #expect(explained.output.last == warning)
        let json = try Self.run(package, changing: "Sources/Core/Core.swift", ["--format", "json"])
        #expect(json.output.joined(separator: "\n").contains(#""hiddenInputs" : ["#))
        let args = try Self.run(package, changing: "Sources/Core/Core.swift")
        #expect(args.errors.isEmpty)
        try package.write(#"{"entries": [{"paths": ["golden"], "testFiles": ["Tests/CoreTests/CoreTests.swift"]}]}"#, to: ".affected-tests.json")
        let mapped = try Self.run(package, changing: "Sources/Core/Core.swift", ["--format", "explain"])
        #expect(!mapped.output.contains(warning))
    }

    /// --timings adds the selected tests' time to --format explain, --format
    /// json and --explain, from every file given; the other formats don't
    /// read it, and a file that can't be read or holds no time is an error
    /// (row 84).
    @Test func timingsGiveTheSelectedTestsTime() throws {
        let package = try Self.package()
        defer {
            package.remove()
        }
        let swiftTesting = try package.write(#"<testcase classname="CoreTests.CoreTests" name="core()" time="1.5"/>"#, to: "t-swift-testing.xml")
        let xcTest = try package.write(#"<testcase classname="CoreTests.LegacyTests" name="testOld" time="0.5"/>"#, to: "t.xml")
        let timings = ["--timings", swiftTesting, "--timings", xcTest]
        let explained = try Self.run(package, changing: "Tests/CoreTests/CoreTests.swift", ["--format", "explain"] + timings)
        #expect(explained.output.contains("Test time selected: 1.50 of 2.00 s, summed over 2 timed tests"))
        let json = try Self.run(package, changing: "Tests/CoreTests/CoreTests.swift", ["--format", "json"] + timings)
        #expect(json.output.joined(separator: "\n").contains(#""testTime" : {"#))
        let alongside = try Self.run(package, changing: "Tests/CoreTests/CoreTests.swift", ["--explain"] + timings)
        #expect(alongside.errors.contains("Test time selected: 1.50 of 2.00 s, summed over 2 timed tests"))
        let args = try Self.run(package, changing: "Tests/CoreTests/CoreTests.swift", ["--timings", package.path(of: "missing.xml")])
        #expect(args.status == 0)
        let missing = try Self.run(package, changing: "Tests/CoreTests/CoreTests.swift", ["--format", "json", "--timings", package.path(of: "missing.xml")])
        #expect(missing.status == 1)
        #expect(missing.errors == ["error: cannot read \(package.path(of: "missing.xml"))"])
        let manifest = try package.write("// swift-tools-version:6.2\n", to: "Package.swift")
        let wrong = try Self.run(package, changing: "Tests/CoreTests/CoreTests.swift", ["--format", "explain", "--timings", manifest])
        #expect(wrong.errors == ["error: \(manifest) holds no test's time: --timings reads a file that `swift test --xunit-output` writes"])
    }

    /// The warning names an ignored file when other changes select some
    /// tests too, and leaves out one the map declares to affect no tests
    /// (row 76).
    @Test func aChangeToIgnoredFilesBesideOthersWarnsOfThemUnlessTheMapDeclaresThem() throws {
        let package = try Self.package()
        defer {
            package.remove()
        }
        let changes = try package.write("README.md\nnotes.txt\nTests/CoreTests/CoreTests.swift\n", to: "changes.txt")
        let arguments = ["--model", package.path(of: "model.json"), "--changed-files", changes, "--ignore-unowned"]
        let run = try Self.run(arguments)
        #expect(run.output == ["--filter", #"^CoreTests\.(?:CoreTests)/"#])
        #expect(run.errors == ["warning: 2 changed files belong to no target and were ignored: README.md, notes.txt"])
        try package.write(#"{"unaffectedPaths": ["*.md"]}"#, to: ".affected-tests.json")
        let declared = try Self.run(arguments)
        #expect(declared.errors == ["warning: 1 changed file belongs to no target and was ignored: notes.txt"])
        // By default, notes.txt, which the map doesn't name, runs everything.
        let byDefault = try Self.run(Array(arguments.dropLast()))
        #expect(byDefault.output.isEmpty)
        #expect(byDefault.errors.isEmpty)
    }

    @Test(arguments: [["--explain"], ["--format", "explain"]])
    func anExplanationListsTheIgnoredFilesInsteadOfAWarning(arguments: [String]) throws {
        let package = try Self.package()
        defer {
            package.remove()
        }
        let run = try Self.run(package, changing: "README.md", arguments)
        let lines = run.output + run.errors
        #expect(!lines.contains { line in
            line.hasPrefix("warning:")
        })
        #expect(lines.contains("No target: README.md"))
    }

    @Test func aManifestChangeRunsEverything() throws {
        let package = try Self.package()
        defer {
            package.remove()
        }
        let run = try Self.run(package, changing: "Package.swift")
        #expect(run.status == 0)
        #expect(run.output.isEmpty)
    }

    /// A team whose runs take long finds why in the warning, on every run
    /// (row 88).
    @Test func aProjectThatCantBeFollowedPreciselyIsWarnedOfOnEveryRun() throws {
        let package = try Self.package()
        defer {
            package.remove()
        }
        let model = try Project.Model(modelFile: Data(contentsOf: URL(fileURLWithPath: package.path(of: "model.json"))))
        let directory = package.path(of: "Other")
        let target = Project.Target(name: "Core", moduleName: "Core", kind: .library, directory: directory + "/Sources/Core", sources: [], dependencies: [])
        let other = Project.Unit(name: "Other", directory: directory, targets: [target])
        let json = try JSONEncoder().encode(Project.Model(root: model.root, units: [other]))
        _ = try package.write(String(decoding: json, as: UTF8.self), to: "model.json")
        let warning = "warning: the target name Core is in more than one unit (., Other), so which one a dependency names is unknown: a change that reaches it runs every test target that depends on Core whole"
        let source = try Self.run(package, changing: "Sources/Core/Core.swift")
        #expect(source.status == 0)
        #expect(source.output == ["--filter", #"^CoreTests\."#])
        #expect(source.errors == [warning])
        let test = try Self.run(package, changing: "Tests/CoreTests/CoreTests.swift")
        #expect(test.output == ["--filter", #"^CoreTests\.(?:CoreTests)/"#])
        #expect(test.errors == [warning])
    }

    @Test func regexWritesTheFilterAlone() throws {
        let package = try Self.package()
        defer {
            package.remove()
        }
        let run = try Self.run(package, changing: "Sources/Core/Core.swift", ["--format", "regex"])
        #expect(run.status == 0)
        #expect(run.output == [#"^CoreTests\.(?:CoreTests)/"#])
    }

    @Test func regexExitsWithThreeWhenNothingRuns() throws {
        let package = try Self.package()
        defer {
            package.remove()
        }
        let run = try Self.run(package, changing: "README.md", ["--format", "regex", "--ignore-unowned"])
        #expect(run.status == 3)
        #expect(run.output.isEmpty)
    }

    @Test func jsonWritesTheSelection() throws {
        let package = try Self.package()
        defer {
            package.remove()
        }
        let run = try Self.run(package, changing: "Sources/Core/Core.swift", ["--format", "json"])
        let json = run.output.joined(separator: "\n")
        let object = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
        #expect(object?["changedModules"] as? [String] == ["Core"])
        #expect(object?["filter"] as? String == #"^CoreTests\.(?:CoreTests)/"#)
        #expect(object?["testDeclarations"] as? [String: Int] == ["selected": 1, "total": 1])
    }

    @Test func explainWritesTheExplanation() throws {
        let package = try Self.package()
        defer {
            package.remove()
        }
        let run = try Self.run(package, changing: "Sources/Core/Core.swift", ["--format", "explain"])
        #expect(run.output.prefix(2) == ["Test declarations selected: 1 of 1", "Changed modules: Core"])
        #expect(run.errors.isEmpty)
    }

    @Test func explainAddsTheExplanationToTheErrors() throws {
        let package = try Self.package()
        defer {
            package.remove()
        }
        let run = try Self.run(package, changing: "Sources/Core/Core.swift", ["--explain"])
        #expect(run.output == ["--filter", #"^CoreTests\.(?:CoreTests)/"#])
        #expect(run.errors.prefix(2) == ["Test declarations selected: 1 of 1", "Changed modules: Core"])
    }

    @Test func changedFilesCanComeFromStandardInput() throws {
        let package = try Self.package()
        defer {
            package.remove()
        }
        let model = package.path(of: "model.json")
        let arguments = ["--model", model, "--changed-files", "-"]
        let run = try Self.run(arguments, input: "\n  Sources/Core/Core.swift  \n\n")
        #expect(run.output == ["--filter", #"^CoreTests\.(?:CoreTests)/"#])
    }

    @Test func standardInputThatCannotBeReadIsAnErrorNotACrash() throws {
        let package = try Self.package()
        defer {
            package.remove()
        }
        let directory = try TemporaryDirectory()
        defer {
            directory.remove()
        }
        let streams = try Streams(in: directory, input: "")
        // A handle opened only for writing fails every read, with the
        // "Bad file descriptor" that the plugin's closed input gives. The file
        // isn't empty: Foundation on macOS reads an empty file as no data
        // without a read.
        let path = try directory.write("Sources/Core/Core.swift\n", to: "write-only.txt")
        let unreadable = try FileHandle(forWritingTo: URL(fileURLWithPath: path))
        let console = Console(output: streams.output, error: streams.error, input: unreadable)
        let arguments = ["--model", package.path(of: "model.json"), "--changed-files", "-"]
        let status = Command.run(BuiltIn.scannerArguments + arguments, console: console)
        #expect(status == 1)
        #expect(try streams.written().isEmpty)
        let error = "error: cannot read standard input for --changed-files -; through the plugin, which gives the tool none, pass the list in a file"
        #expect(try streams.errors() == [error])
    }

    @Test func anEmptyStandardInputIsAnEmptyList() throws {
        let package = try Self.package()
        defer {
            package.remove()
        }
        let run = try Self.run(["--model", package.path(of: "model.json"), "--changed-files", "-"], input: "")
        #expect(run.status == 0)
        #expect(run.output == ["--skip", ".*"])
        #expect(run.errors.isEmpty)
    }

    @Test func anAbsoluteChangedFileIsTakenAsItIs() throws {
        let package = try Self.package()
        defer {
            package.remove()
        }
        let run = try Self.run(package, changing: package.path(of: "Sources/Core/Core.swift"))
        #expect(run.output == ["--filter", #"^CoreTests\.(?:CoreTests)/"#])
    }

    @Test func inGitARelativeChangedFileIsRelativeToTheTopLevel() throws {
        let repository = try Self.package(in: "tools/affected")
        defer {
            repository.remove()
        }
        _ = try Shell.run(["git", "init", "-q"], in: repository.path)
        let fromTheTop = try Self.run(repository, changing: "tools/affected/Sources/Core/Core.swift")
        let fromThePackage = try Self.run(repository, changing: "Sources/Core/Core.swift")
        #expect(fromTheTop.output == ["--filter", #"^CoreTests\.(?:CoreTests)/"#])
        #expect(fromThePackage.output == ["--skip", ".*"])
    }

    @Test func outsideGitARelativeChangedFileIsRelativeToThePackage() throws {
        let directory = try Self.package(in: "tools/affected")
        defer {
            directory.remove()
        }
        #expect(throws: ShellError.self) {
            try Git.topLevel(of: directory.path)
        }
        let run = try Self.run(directory, changing: "Sources/Core/Core.swift")
        #expect(run.output == ["--filter", #"^CoreTests\.(?:CoreTests)/"#])
    }

    @Test func aListThatMissesThePackageIsWarnedAbout() throws {
        let repository = try Self.package(in: "tools/affected")
        defer {
            repository.remove()
        }
        _ = try Shell.run(["git", "init", "-q"], in: repository.path)
        // The root as the model gives it, and the top level as git does.
        // - On macOS the two can differ in spelling, as /var and
        //   /private/var.
        let root = repository.path(of: "tools/affected")
        let top = try Git.topLevel(of: repository.path)
        let run = try Self.run(repository, changing: "Sources/Core/Core.swift\nREADME.md")
        #expect(run.status == 0)
        #expect(run.output == ["--skip", ".*"])
        #expect(run.errors == ["warning: no path in the --changed-files list (2 read) is inside the package at \(root); relative paths are read from \(top)"])
    }

    @Test func aListWithOnePathInsideThePackageIsNotWarnedAbout() throws {
        let repository = try Self.package(in: "tools/affected")
        defer {
            repository.remove()
        }
        _ = try Shell.run(["git", "init", "-q"], in: repository.path)
        let run = try Self.run(repository, changing: "README.md\ntools/affected/Sources/Core/Core.swift")
        #expect(run.status == 0)
        #expect(run.output == ["--filter", #"^CoreTests\.(?:CoreTests)/"#])
        // The ignored file's warning (row 76), not the list's.
        #expect(run.errors == ["warning: 1 changed file belongs to no target and was ignored: ../../README.md"])
    }

    @Test func aChangedFilesListThatCannotBeReadIsAnError() throws {
        let package = try Self.package()
        defer {
            package.remove()
        }
        let model = package.path(of: "model.json")
        let missing = package.path(of: "missing.txt")
        let run = try Self.run(["--model", model, "--changed-files", missing])
        #expect(run.status == 1)
        #expect(run.output.isEmpty)
        #expect(run.errors == ["error: cannot read \(missing)"])
    }

    @Test func anEmptyChangedFilesListMeansNothingChanged() throws {
        let package = try Self.package()
        defer {
            package.remove()
        }
        let model = package.path(of: "model.json")
        let changes = try package.write("", to: "changes.txt")
        let run = try Self.run(["--model", model, "--changed-files", changes])
        #expect(run.status == 0)
        #expect(run.output == ["--skip", ".*"])
        #expect(run.errors.isEmpty)
    }

    @Test func aModelThatCannotBeReadIsAnError() throws {
        let run = try Self.run(["--model", "/nonexistent/model.json", "--changed-files", "-"])
        #expect(run.status == 1)
        #expect(run.errors == ["error: cannot read /nonexistent/model.json"])
    }

    @Test func aModelThatIsNotJSONIsAnError() throws {
        let directory = try TemporaryDirectory()
        defer {
            directory.remove()
        }
        let model = try directory.write("not json", to: "model.json")
        let run = try Self.run(["--model", model, "--changed-files", "-"])
        #expect(run.status == 1)
        #expect(run.errors == ["error: \(model) is no package model: as the model the plugin writes, not JSON; as the output of `swift package describe --type json`, not JSON"])
    }

    @Test func aModelFileMayHoldWhatSwiftPackageDescribePrints() throws {
        let package = try Self.package()
        defer {
            package.remove()
        }
        let describe = """
            {"name": "Sample", "path": "\(package.path)", "targets": [
              {"name": "Core", "type": "library", "path": "Sources/Core", "sources": ["Core.swift"]},
              {"name": "CoreTests", "type": "test", "path": "Tests/CoreTests", "sources": ["CoreTests.swift"], "target_dependencies": ["Core"]}
            ]}
            """
        let model = try package.write(describe, to: "describe.json")
        let changes = try package.write("Sources/Core/Core.swift\n", to: "changes.txt")
        let run = try Self.run(["--model", model, "--changed-files", changes])
        #expect(run.output == ["--filter", #"^CoreTests\.(?:CoreTests)/"#])
        #expect(run.errors.isEmpty)
    }

    @Test func withoutAModelOrChangedFilesItAsksSwiftPMAndGit() throws {
        let package = try Self.package()
        defer {
            package.remove()
        }
        try package.write(Self.manifest, to: "Package.swift")
        let git = ["git", "-c", "user.name=Test", "-c", "user.email=test@example.invalid", "-c", "commit.gpgsign=false"]
        _ = try Shell.run(["git", "init", "-q"], in: package.path)
        _ = try Shell.run(["git", "add", "."], in: package.path)
        _ = try Shell.run(git + ["commit", "-q", "-m", "base"], in: package.path)
        try package.write("public let core = 2\n", to: "Sources/Core/Core.swift")
        let run = try Self.run(["--package-path", package.path])
        #expect(run.status == 0)
        #expect(run.output == ["--filter", #"^CoreTests\.(?:CoreTests)/"#])
    }

    @Test func consoleDefaultsToTheProcessStreams() {
        let console = Console()
        #expect(console.output.fileDescriptor == FileHandle.standardOutput.fileDescriptor)
        #expect(console.error.fileDescriptor == FileHandle.standardError.fileDescriptor)
        #expect(console.input.fileDescriptor == FileHandle.standardInput.fileDescriptor)
    }

    @Test func consoleWritesLinesAndReadsItsInput() throws {
        let directory = try TemporaryDirectory()
        defer {
            directory.remove()
        }
        let streams = try Streams(in: directory, input: "input")
        let console = Console(output: streams.output, error: streams.error, input: streams.input)
        console.write("a")
        console.write("b")
        console.writeError("c")
        #expect(try console.readInput() == Data("input".utf8))
        #expect(try streams.written() == ["a", "b"])
        #expect(try streams.errors() == ["c"])
    }

    /// Runs the command on the model in `package`'s `model.json`, with `file`
    /// changed, as the list of changed files gives it.
    static func run(_ package: TemporaryDirectory, changing file: String, _ arguments: [String] = []) throws -> Run {
        let model = package.path(of: "model.json")
        let changes = try package.write(file + "\n", to: "changes.txt")
        return try Self.run(["--model", model, "--changed-files", changes] + arguments)
    }

    /// Runs the command with `arguments`, after those that choose the scanner
    /// the tool is built with, and `input` as its standard input, on files in
    /// a directory of its own.
    static func run(_ arguments: [String], input: String = "") throws -> Run {
        let directory = try TemporaryDirectory()
        defer {
            directory.remove()
        }
        let streams = try Streams(in: directory, input: input)
        let console = Console(output: streams.output, error: streams.error, input: streams.input)
        let status = Command.run(BuiltIn.scannerArguments + arguments, console: console)
        return Run(status: status, output: try streams.written(), errors: try streams.errors())
    }

    /// A package with a library `Core` and a test target `CoreTests` that
    /// imports it, in a new directory or in `subdirectory` of it, and its
    /// model in the new directory's `model.json`.
    static func package(in subdirectory: String? = nil) throws -> TemporaryDirectory {
        let package = try TemporaryDirectory()
        let prefix = subdirectory.map { subdirectory in
            subdirectory + "/"
        } ?? ""
        let core = try package.write("public let core = 1\n", to: prefix + "Sources/Core/Core.swift")
        let test = try package.write("import Testing\nimport Core\n@Suite struct CoreTests {\n    @Test func core() {}\n}\n", to: prefix + "Tests/CoreTests/CoreTests.swift")
        let root = subdirectory.map(package.path(of:)) ?? package.path
        let unit = Project.Unit(
            directory: root,
            targets: [
                Project.Target(name: "Core", moduleName: "Core", kind: .library, directory: root + "/Sources/Core", sources: [core], dependencies: []),
                Project.Target(name: "CoreTests", moduleName: "CoreTests", kind: .test, directory: root + "/Tests/CoreTests", sources: [test], dependencies: ["Core"]),
            ]
        )
        let json = try JSONEncoder().encode(Project.Model(root: unit))
        _ = try package.write(String(decoding: json, as: UTF8.self), to: "model.json")
        return package
    }

    static let manifest = """
        // swift-tools-version:5.9
        import PackageDescription

        let package = Package(
            name: "Sample",
            targets: [
                .target(name: "Core"),
                .testTarget(name: "CoreTests", dependencies: ["Core"]),
            ]
        )
        """
}


/// What a run of the command left behind.
struct Run {
    init(status: Int32, output: [String], errors: [String]) {
        self.status = status
        self.output = output
        self.errors = errors
    }

    let status: Int32
    let output: [String]
    let errors: [String]
}


/// Files standing in for a process's three streams.
struct Streams {
    /// Files in `directory`, the input holding `input`.
    init(in directory: TemporaryDirectory, input: String) throws {
        self.outputPath = try directory.write("", to: "output.txt")
        self.errorPath = try directory.write("", to: "errors.txt")
        let inputPath = try directory.write(input, to: "input.txt")
        self.output = try FileHandle(forWritingTo: URL(fileURLWithPath: self.outputPath))
        self.error = try FileHandle(forWritingTo: URL(fileURLWithPath: self.errorPath))
        self.input = try FileHandle(forReadingFrom: URL(fileURLWithPath: inputPath))
    }

    /// The lines written to the output.
    func written() throws -> [String] {
        try Self.lines(atPath: self.outputPath)
    }

    /// The lines written to the errors.
    func errors() throws -> [String] {
        try Self.lines(atPath: self.errorPath)
    }

    /// The lines of the file at `path`, each ended by a newline.
    static func lines(atPath path: String) throws -> [String] {
        let text = try String(contentsOfFile: path, encoding: .utf8)
        let lines = text.components(separatedBy: "\n")
        return Array(lines.dropLast())
    }

    let outputPath: String
    let errorPath: String
    let output: FileHandle
    let error: FileHandle
    let input: FileHandle
}
