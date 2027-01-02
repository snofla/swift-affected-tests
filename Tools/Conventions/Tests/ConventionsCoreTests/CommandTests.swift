@testable import ConventionsCore
import Foundation
import Testing

@Suite struct CommandTests {
    @Test func checksTheSwiftFilesInAFolderAndExitsOneOnViolations() throws {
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

    @Test func exitsZeroWithoutViolations() throws {
        let folder = try Self.folder(with: ["A.swift": "let a = 1\n"])
        let run = try Self.run(["\(folder)/A.swift"])
        #expect(run.status == 0)
        #expect(run.output == "conventions: no violations in 1 file\n")
    }

    /// With --only, the other files are read for what they declare, but
    /// not checked: `g` is a member that only B.swift's struct declares,
    /// and B.swift's own force unwrap isn't reported.
    @Test func checksOnlyTheFilesItIsToldToWithEveryFileIndexed() throws {
        let folder = try Self.folder(with: [
            "Sources/Core/A.swift": "extension A {\n    func f() {\n        g()\n    }\n}\n",
            "Sources/Core/B.swift": "struct A {\n    func g() {}\n}\n\n\nlet c = d!\n",
        ])
        let run = try Self.run(["--only=\(folder)/Sources/Core/A.swift", folder])
        #expect(run.status == 1)
        #expect(run.output == "\(folder)/Sources/Core/A.swift:3:9: [SelfQualification] write self.g: a member is always qualified\nconventions: 1 violation in 1 file\n")
        let both = try Self.run(["--only=\(folder)/Sources/", folder])
        #expect(both.output.hasSuffix("conventions: 2 violations in 2 files\n"))
        let none = try Self.run(["--only=\(folder)/Sources/Core/B.swift", "\(folder)/Sources/Core/A.swift"])
        #expect(none.status == 0)
        #expect(none.output == "conventions: no violations in 0 files\n")
    }

    @Test func countsViolationsInTheSummary() {
        #expect(Command.summary(violations: 2, files: 3) == "conventions: 2 violations in 3 files")
    }

    @Test func exitsTwoWithoutPathsOrWithAMissingOne() throws {
        let none = try Self.run([])
        #expect(none.status == 2)
        #expect(none.errors.hasPrefix("conventions: no paths to check\n\nUSAGE: conventions"))
        let missing = try Self.run(["/no/such/path"])
        #expect(missing.status == 2)
        #expect(missing.errors == "conventions: no such file or directory: /no/such/path\n")
        let onlyOnly = try Self.run(["--only=/tmp"])
        #expect(onlyOnly.status == 2)
        #expect(onlyOnly.errors.hasPrefix("conventions: no paths to check\n"))
        let missingOnly = try Self.run(["--only=/no/such/file.swift", "/tmp"])
        #expect(missingOnly.status == 2)
        #expect(missingOnly.errors == "conventions: no such file or directory: /no/such/file.swift\n")
    }

    @Test func printsItsUsageAndItsRules() throws {
        let help = try Self.run(["--help"])
        #expect(help.status == 0)
        #expect(help.output.hasPrefix("USAGE: conventions [--only=<path> ...] <path> ..."))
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
