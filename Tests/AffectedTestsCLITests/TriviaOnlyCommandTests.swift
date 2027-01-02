@testable import AffectedTestsCore
import AffectedTestsCLI
import Foundation
import TestSupport
import Testing

/// What the command compares a changed Swift file with, to leave it out when
/// its change touches only comments and white space (row 62), in a git
/// repository that holds `CommandTests`' package.
@Suite struct TriviaOnlyCommandTests {
    @Test func anUncommittedChangeToACommentIsLeftOut() throws {
        let package = try Self.repository()
        defer {
            package.remove()
        }
        try package.write("// The core.\npublic let core = 1\n", to: "Sources/Core/Core.swift")
        let run = try Self.run(package)
        #expect(run.status == 0)
        #expect(run.output == Self.nothing)
        #expect(run.errors == [Self.warning])
    }

    @Test func anUncommittedChangeToCodeCounts() throws {
        let package = try Self.repository()
        defer {
            package.remove()
        }
        try package.write("public let core = 2\n", to: "Sources/Core/Core.swift")
        let run = try Self.run(package)
        #expect(run.output == Self.filter)
        #expect(run.errors.isEmpty)
    }

    /// With `--base` and without `--include-uncommitted`, only commits
    /// count: HEAD's version is compared with the merge base's, and an
    /// uncommitted change to its code is not.
    @Test func withABaseACommittedChangeIsComparedAtHead() throws {
        let package = try Self.repository()
        defer {
            package.remove()
        }
        try package.write("public  let core = 1 // The core.\n", to: "Sources/Core/Core.swift")
        try Self.commit(package)
        try package.write("public let core = 2\n", to: "Sources/Core/Core.swift")
        let committed = try Self.run(package, ["--base", "base"])
        #expect(committed.output == Self.nothing)
        #expect(committed.errors == [Self.warning])
        let uncommitted = try Self.run(package, ["--base", "base", "--include-uncommitted"])
        #expect(uncommitted.output == Self.filter)
    }

    @Test func theExplanationListsTheFileWithoutTheWarning() throws {
        let package = try Self.repository()
        defer {
            package.remove()
        }
        try package.write("/* The core. */ public let core = 1\n", to: "Sources/Core/Core.swift")
        let run = try Self.run(package, ["--format", "explain"])
        #expect(run.output.contains("Left out (comments and white space only): Sources/Core/Core.swift"))
        #expect(run.errors.isEmpty)
    }

    /// A file that the merge base doesn't have is new, and counts.
    @Test func aNewFileCounts() throws {
        let package = try Self.repository()
        defer {
            package.remove()
        }
        let added = try package.write("// Only a comment.\n", to: "Sources/Core/Added.swift")
        let run = try Self.run(package, ["--changed-files", try package.write(added + "\n", to: "changes.txt"), "--base", "base"])
        #expect(run.output == Self.filter)
        #expect(run.errors.isEmpty)
    }

    /// `--changed-files` names no base, so every file it lists counts,
    /// unless `--base` names one.
    @Test func changedFilesCompareOnlyWithABase() throws {
        let package = try Self.repository()
        defer {
            package.remove()
        }
        try package.write("// The core.\npublic let core = 1\n", to: "Sources/Core/Core.swift")
        let changes = try package.write("Sources/Core/Core.swift\n", to: "changes.txt")
        let alone = try Self.run(package, ["--changed-files", changes])
        #expect(alone.output == Self.filter)
        let withABase = try Self.run(package, ["--changed-files", changes, "--base", "base"])
        #expect(withABase.output == Self.nothing)
        #expect(withABase.errors == [Self.warning])
    }

    /// Outside a git repository there is nothing to compare with.
    @Test func outsideARepositoryEveryChangeCounts() throws {
        let package = try CommandTests.package()
        defer {
            package.remove()
        }
        try package.write("// The core.\npublic let core = 1\n", to: "Sources/Core/Core.swift")
        let run = try CommandTests.run(package, changing: "Sources/Core/Core.swift", ["--base", "base"])
        #expect(run.output == Self.filter)
    }

    /// Reads a file in the working tree of `Git`'s helpers: a path outside it
    /// has no contents at a revision.
    @Test func aPathOutsideTheWorkingTreeHasNoContents() throws {
        let package = try Self.repository()
        defer {
            package.remove()
        }
        #expect(Git.contents(of: package.path(of: "Sources/Core/Core.swift"), at: "base", inTopLevel: package.path) == "public let core = 1\n")
        #expect(Git.contents(of: "/elsewhere/Core.swift", at: "base", inTopLevel: package.path) == nil)
    }

    /// A path that reaches the working tree through a symlink is read in it:
    /// on macOS, a normalized path is under /var, where git's top level is
    /// under /private/var.
    @Test func aPathThroughASymlinkIsReadInTheWorkingTree() throws {
        let package = try Self.repository()
        let links = try TemporaryDirectory()
        defer {
            package.remove()
            links.remove()
        }
        let link = links.path(of: "package")
        try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: package.path)
        let top = try Git.topLevel(of: package.path)
        #expect(Git.contents(of: link + "/Sources/Core/Core.swift", at: "base", inTopLevel: top) == "public let core = 1\n")
    }

    /// Runs the command on the model in `package`'s `model.json`, asking git
    /// what changed, unless `arguments` list the changed files.
    static func run(_ package: TemporaryDirectory, _ arguments: [String] = []) throws -> Run {
        try CommandTests.run(["--model", package.path(of: "model.json"), "--package-path", package.path] + arguments)
    }

    /// `CommandTests`' package in a git repository, committed with its model
    /// and tagged `base`.
    static func repository() throws -> TemporaryDirectory {
        let package = try CommandTests.package()
        _ = try Shell.run(["git", "init", "-q"], in: package.path)
        try Self.commit(package)
        _ = try Shell.run(["git", "tag", "base"], in: package.path)
        return package
    }

    /// Commits everything in `package`.
    static func commit(_ package: TemporaryDirectory) throws {
        let git = ["git", "-c", "user.name=Test", "-c", "user.email=test@example.invalid", "-c", "commit.gpgsign=false"]
        _ = try Shell.run(["git", "add", "."], in: package.path)
        _ = try Shell.run(git + ["commit", "-q", "-m", "change"], in: package.path)
    }

    static let filter = ["--filter", #"^CoreTests\.(?:CoreTests)/"#]
    static let nothing = ["--skip", ".*"]
    static let warning = "warning: no tests selected; 1 changed Swift file changes only comments and white space and was left out: Sources/Core/Core.swift"
}
