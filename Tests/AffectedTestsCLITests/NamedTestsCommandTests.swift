import AffectedTestsCLI
import Foundation
import TestSupport
import Testing

/// An entry of the map that names a suite or a test, through the command
/// (row 66), in `CommandTests`' package, whose `CoreTests` declares
/// `CoreTests/core()`.
@Suite struct NamedTestsCommandTests {
    @Test func aNamedTestRunsAlone() throws {
        let package = try Self.package(naming: "CoreTests.CoreTests/core()")
        defer {
            package.remove()
        }
        let run = try CommandTests.run(package, changing: "data/a.txt")
        #expect(run.status == 0)
        #expect(run.output == ["--filter", #"^CoreTests\.(?:CoreTests/core\(\))(?:/|$)"#])
        #expect(run.errors.isEmpty)
    }

    /// `--explain` names the entry's pattern, beside the test.
    @Test func theExplanationNamesThePattern() throws {
        let package = try Self.package(naming: "CoreTests.CoreTests/core()")
        defer {
            package.remove()
        }
        let run = try CommandTests.run(package, changing: "data/a.txt", ["--format", "explain"])
        #expect(run.output.contains("CoreTests: CoreTests/core()"))
        #expect(run.output.contains(#"  - CoreTests.CoreTests/core(): data/a.txt changed, which .affected-tests.json maps with "data" to it"#))
    }

    /// A name the target doesn't declare is an error, whatever changed, and
    /// with `--check` too.
    @Test func aNameTheTargetDoesNotDeclareIsAnError() throws {
        let package = try Self.package(naming: "CoreTests.CoreTests/kore()")
        defer {
            package.remove()
        }
        let error = #"error: .affected-tests.json: tests: "CoreTests.CoreTests/kore()" is no suite or test that CoreTests declares; name it as swift test list does"#
        let run = try CommandTests.run(package, changing: "Sources/Core/Core.swift")
        #expect(run.status == 1)
        #expect(run.output.isEmpty)
        #expect(run.errors == [error])
        let check = try CommandTests.run(["--model", package.path(of: "model.json"), "--check"])
        #expect(check.status == 1)
        #expect(check.errors == [error])
    }

    /// `CommandTests`' package, with a map that maps `data` to `name`.
    static func package(naming name: String) throws -> TemporaryDirectory {
        let package = try CommandTests.package()
        try package.write(#"{"entries": [{"paths": ["data"], "tests": ["\#(name)"]}]}"#, to: ".affected-tests.json")
        return package
    }
}
