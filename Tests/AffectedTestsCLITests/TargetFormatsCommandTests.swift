import AffectedTestsCLI
import Foundation
import TestSupport
import Testing

/// `--format targets` and `--format targets-json` through the command (row
/// 56), in `CommandTests`' package, whose only test target is `CoreTests`.
@Suite struct TargetFormatsCommandTests {
    @Test func eachSelectedTargetIsALine() throws {
        let package = try CommandTests.package()
        defer {
            package.remove()
        }
        let lines = try CommandTests.run(package, changing: "Tests/CoreTests/CoreTests.swift", ["--format", "targets"])
        #expect(lines.status == 0)
        #expect(lines.output == [#"CoreTests\#t^CoreTests\.(?:CoreTests)/"#])
        let json = try CommandTests.run(package, changing: "Tests/CoreTests/CoreTests.swift", ["--format", "targets-json"])
        #expect(json.status == 0)
        #expect(json.output == [#"{"all":false,"filter":"^CoreTests\\.(?:CoreTests)/","target":"CoreTests"}"#])
    }

    @Test func whenEveryTestRunsEveryTestTargetIsALine() throws {
        let package = try CommandTests.package()
        defer {
            package.remove()
        }
        let run = try CommandTests.run(package, changing: "Package.swift", ["--format", "targets"])
        #expect(run.status == 0)
        #expect(run.output == [#"CoreTests\#t^CoreTests\."#])
    }

    /// Nothing to run prints nothing, and exits 0: every test target is a
    /// line when everything runs, so nothing can only mean none.
    @Test(arguments: ["targets", "targets-json"])
    func whenNothingRunsNothingIsPrinted(format: String) throws {
        let package = try CommandTests.package()
        defer {
            package.remove()
        }
        let run = try CommandTests.run(package, changing: "notes.txt", ["--format", format, "--ignore-unowned"])
        #expect(run.status == 0)
        #expect(run.output.isEmpty)
    }
}
