@testable import AffectedTestsCLI
@testable import AffectedTestsCore
import Foundation
import TestSupport
import Testing

/// `affected-tests --check`: the project the command reads, checked whatever
/// changed, written as text or JSON, with the exit status (row 89).
@Suite struct CheckCommandTests {
    @Test func aProjectWithoutProblemsPasses() throws {
        let package = try CommandTests.package()
        defer {
            package.remove()
        }
        let model = package.path(of: "model.json")
        let run = try CommandTests.run(["--model", model, "--check"])
        #expect(run.status == 0)
        #expect(run.output == [
            "Project, read with the model in \(model):",
            "  . (package \(Self.name(of: package))): Core, CoreTests",
            "Ambiguous dependencies: none",
            "Paths of .affected-tests.json that match no file: none",
            "Names in xcTestCases of .affected-tests.json that match no class or extension: none",
            "Tags in alwaysRunTags and neverSkipTags of .affected-tests.json that mark no suite or test: none",
            "Test files with hidden inputs (#filePath or #file, themselves or through another file), which no entry of .affected-tests.json names: none; a test that reads a file by a path relative to the package's folder isn't seen",
            "Check passed: the build graph is read for sure, and everything .affected-tests.json names exists.",
        ])
        #expect(run.errors.isEmpty)
    }

    /// An ambiguity fails the check, with 4, and the output lists it; the
    /// warning every other run writes is left out.
    @Test func anAmbiguityFailsTheCheck() throws {
        let package = try Self.ambiguousPackage()
        defer {
            package.remove()
        }
        let run = try CommandTests.run(["--model", package.path(of: "model.json"), "--check"])
        #expect(run.status == 4)
        #expect(run.output.contains("  Core: the target name Core is in more than one unit (., Other), so which one a dependency names is unknown"))
        #expect(run.output.contains("    test targets that run whole when a change reaches it: CoreTests"))
        #expect(run.output.last == "Check failed: 1 ambiguous dependency.")
        #expect(run.errors.isEmpty)
    }

    @Test func jsonWritesTheCheck() throws {
        let package = try Self.ambiguousPackage()
        defer {
            package.remove()
        }
        let run = try CommandTests.run(["--model", package.path(of: "model.json"), "--check", "--format", "json"])
        #expect(run.status == 4)
        let json = run.output.joined(separator: "\n")
        #expect(json.contains(#""passed" : false"#))
        let check = try JSONDecoder().decode(Check.self, from: Data(json.utf8))
        #expect(check.ambiguities.map(\.target) == ["Core"])
        #expect(check.ambiguities.first?.testTargets == ["CoreTests"])
    }

    /// The map's paths are checked against the files git tracks; outside git
    /// they aren't, and the check says so.
    @Test func aPathOfTheMapThatMatchesNoFileFailsTheCheckInGit() throws {
        let package = try CommandTests.package()
        defer {
            package.remove()
        }
        try package.write(#"{"entries": [{"paths": ["dta/**", "Sources"], "testTargets": ["CoreTests"]}]}"#, to: ".affected-tests.json")
        let arguments = ["--model", package.path(of: "model.json"), "--check"]
        let outside = try CommandTests.run(arguments)
        #expect(outside.status == 0)
        #expect(outside.output.contains("Paths of .affected-tests.json that match no file: not checked, since the package is in no git repository"))
        _ = try Shell.run(["git", "init", "-q"], in: package.path)
        _ = try Shell.run(["git", "add", "."], in: package.path)
        let inGit = try CommandTests.run(arguments)
        #expect(inGit.status == 4)
        #expect(inGit.output.contains(#"  "dta/**""#))
        #expect(inGit.output.last == "Check failed: 1 path that matches no file.")
    }

    @Test func aNameOfXCTestCasesThatMatchesNothingFailsTheCheck() throws {
        let package = try CommandTests.package()
        defer {
            package.remove()
        }
        try package.write(#"{"entries": [], "xcTestCases": ["Missing*"]}"#, to: ".affected-tests.json")
        let run = try CommandTests.run(["--model", package.path(of: "model.json"), "--check"])
        #expect(run.status == 4)
        #expect(run.output.contains(#"  "Missing*""#))
        #expect(run.output.last == "Check failed: 1 xcTestCases name that matches nothing.")
    }

    /// A test file with hidden inputs is listed, and passes, with each
    /// scanner the tool is built with.
    @Test(arguments: Options.builtInScanners)
    func hiddenInputsAreListed(scanner: String) throws {
        let package = try CommandTests.package()
        defer {
            package.remove()
        }
        try package.write("import Testing\nimport Core\n@Suite struct CoreTests {\n    @Test func core() { _ = URL(fileURLWithPath: #filePath) }\n}\n", to: "Tests/CoreTests/CoreTests.swift")
        let run = try CommandTests.run(["--model", package.path(of: "model.json"), "--check", "--scanner", scanner])
        #expect(run.status == 0)
        #expect(run.output.contains("  Tests/CoreTests/CoreTests.swift: #filePath"))
    }

    /// Without --model the project is read with `swift package describe`.
    @Test func theSourceNamesWhatReadTheProject() throws {
        let described = try Options.parse(BuiltIn.scannerArguments + ["--check"])
        let modelled = try Options.parse(BuiltIn.scannerArguments + ["--check", "--model", "m.json"])
        guard case .run(let fromDescribe) = described, case .run(let fromModel) = modelled else {
            Issue.record("--check didn't parse as a run")
            return
        }
        #expect(Command.source(fromDescribe) == "swift package describe")
        #expect(Command.source(fromModel) == "the model in m.json")
    }

    /// The name the package's unit has: the model leaves it out, so it is its
    /// folder's.
    static func name(of package: TemporaryDirectory) -> String {
        URL(fileURLWithPath: package.path).lastPathComponent
    }

    /// The package of `CommandTests.package()`, with a unit `Other` that has
    /// a target `Core` too.
    static func ambiguousPackage() throws -> TemporaryDirectory {
        let package = try CommandTests.package()
        let model = try Project.Model(modelFile: Data(contentsOf: URL(fileURLWithPath: package.path(of: "model.json"))))
        let directory = package.path(of: "Other")
        let target = Project.Target(name: "Core", moduleName: "Core", kind: .library, directory: directory + "/Sources/Core", sources: [], dependencies: [])
        let other = Project.Unit(name: "Other", directory: directory, targets: [target])
        let json = try JSONEncoder().encode(Project.Model(root: model.root, units: [other]))
        _ = try package.write(String(decoding: json, as: UTF8.self), to: "model.json")
        return package
    }
}
