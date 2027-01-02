@testable import ConventionsCore
import Foundation
import Testing

@Suite struct CommandTests {
    @Test func checksTheSwiftFilesInAFolderAndExitsOneOnFindings() throws {
        let folder = try Self.folder(with: [
            "Sources/A.swift": "let a = b!\n",
            "Sources/B.swift": "let c = 1\n",
            "Sources/notes.md": "let d = e!\n",
            ".build/C.swift": "let f = g!\n",
        ])
        let run = try Self.run([folder])
        #expect(run.status == 1)
        #expect(run.output == "\(folder)/Sources/A.swift:1:10: [ForceUnwrap] no force unwrap: throw, return nil, or name the missing case with guard let\nconventions: 1 violation in 2 files\n")
        #expect(run.errors.isEmpty)
    }

    @Test func exitsZeroWithoutFindings() throws {
        let folder = try Self.folder(with: ["A.swift": "let a = 1\n"])
        let run = try Self.run(["\(folder)/A.swift"])
        #expect(run.status == 0)
        #expect(run.output == "conventions: no violations in 1 file\n")
    }

    @Test func countsFindingsInTheSummary() {
        #expect(Command.summary(violations: 2, files: 3) == "conventions: 2 violations in 3 files")
    }

    @Test func exitsTwoWithoutPathsOrWithAMissingOne() throws {
        let none = try Self.run([])
        #expect(none.status == 2)
        #expect(none.errors.hasPrefix("conventions: no paths to check\n\nUSAGE: conventions"))
        let missing = try Self.run(["/no/such/path"])
        #expect(missing.status == 2)
        #expect(missing.errors == "conventions: no such file or directory: /no/such/path\n")
    }

    @Test func printsItsUsageAndItsRules() throws {
        let help = try Self.run(["--help"])
        #expect(help.status == 0)
        #expect(help.output.hasPrefix("USAGE: conventions <path> ..."))
        let list = try Self.run(["--list"])
        #expect(list.status == 0)
        #expect(list.output.hasPrefix("Layout\n  Tabs: Four spaces, no tabs, no trailing whitespace\n"))
        #expect(list.output.contains("\n\nQualification\n  SelfQualification: A member is always qualified\n"))
    }

    /// A new folder under the temporary directory, with the files.
    static func folder(with files: [String: String]) throws -> String {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("conventions-\(UUID().uuidString)").path
        for (path, text) in files {
            let url = URL(fileURLWithPath: "\(folder)/\(path)")
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: url, atomically: true, encoding: .utf8)
        }
        return folder
    }

    /// Runs the command, with its output and errors in temporary files.
    static func run(_ arguments: [String]) throws -> (status: Int32, output: String, errors: String) {
        let folder = try Self.folder(with: ["output": "", "errors": ""])
        let output = try FileHandle(forWritingTo: URL(fileURLWithPath: "\(folder)/output"))
        let errors = try FileHandle(forWritingTo: URL(fileURLWithPath: "\(folder)/errors"))
        let status = Command.run(arguments, output: output, errors: errors)
        try output.close()
        try errors.close()
        let written = try String(contentsOfFile: "\(folder)/output", encoding: .utf8)
        let failed = try String(contentsOfFile: "\(folder)/errors", encoding: .utf8)
        return (status, written, failed)
    }
}
