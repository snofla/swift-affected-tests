@testable import AffectedTestsCore
import Foundation
import TestSupport
import Testing

/// The paths of a package's `.affected-tests.json`: what they match, and
/// which they refuse (row 53).
@Suite struct PathPatternTests {
    @Test func aPatternMatchesThePathItNames() throws {
        let pattern = try self.pattern("hard.txt")
        #expect(pattern.matches("/repo/pkg/hard.txt"))
        #expect(!pattern.matches("/repo/pkg/hard.txt2"))
        #expect(pattern.text == "hard.txt")
    }

    @Test func aPatternMatchesEverythingInADirectoryItNames() throws {
        let pattern = try self.pattern("Sources/analyze")
        #expect(pattern.matches("/repo/pkg/Sources/analyze/main.swift"))
        #expect(!pattern.matches("/repo/pkg/Sources/analyzer/main.swift"))
        #expect(!pattern.matches("/repo/pkg/Sources"))
    }

    @Test func aStarMatchesWithinOneName() throws {
        let pattern = try self.pattern("golden/*.stdout")
        #expect(pattern.matches("/repo/pkg/golden/hard.stdout"))
        #expect(pattern.matches("/repo/pkg/golden/.stdout"))
        #expect(!pattern.matches("/repo/pkg/golden/cases/hard.stdout"))
        #expect(!pattern.matches("/repo/pkg/golden/hard.stderr"))
    }

    @Test func aQuestionMarkMatchesOneCharacter() throws {
        let pattern = try self.pattern("v?.txt")
        #expect(pattern.matches("/repo/pkg/v1.txt"))
        #expect(!pattern.matches("/repo/pkg/v10.txt"))
        #expect(!pattern.matches("/repo/pkg/v.txt"))
    }

    @Test func twoStarsMatchAnyNumberOfNames() throws {
        let pattern = try self.pattern("../golden/**/*.stdout")
        #expect(pattern.matches("/repo/golden/hard.stdout"))
        #expect(pattern.matches("/repo/golden/cases/deep/hard.stdout"))
        #expect(!pattern.matches("/repo/pkg/golden/hard.stdout"))
        #expect(!pattern.matches("/repo/golden"))
    }

    @Test func twoStarsAtTheEndMatchADirectoryAndEverythingInIt() throws {
        let pattern = try self.pattern("../samples/**")
        #expect(pattern.matches("/repo/samples"))
        #expect(pattern.matches("/repo/samples/a/b.txt"))
        #expect(!pattern.matches("/repo/samplesX/b.txt"))
    }

    @Test func aPatternMayLeaveThePackageButNotTheRepository() throws {
        #expect(try self.pattern("../samples").matches("/repo/samples/a.txt"))
        #expect(try self.pattern("../pkg2/../samples").matches("/repo/samples/a.txt"))
        #expect(throws: TestMapError("the path \"../../etc/passwd\" leads out of /repo")) {
            try self.pattern("../../etc/passwd")
        }
        #expect(throws: TestMapError("the path \"../\" leads out of /repo/pkg")) {
            try PathPattern("../", root: "/repo/pkg", boundary: "/repo/pkg")
        }
    }

    // The literal part of a pattern is read with its symlinks resolved, so
    // a link in the repository can't lead a pattern out of it.
    @Test func aSymlinkOutOfTheRepositoryIsRefused() throws {
        let outside = try TemporaryDirectory()
        let repository = try TemporaryDirectory()
        defer {
            outside.remove()
            repository.remove()
        }
        try FileManager.default.createDirectory(atPath: repository.path(of: "pkg"), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: repository.path(of: "pkg/escape"), withDestinationPath: outside.path)
        let root = repository.path(of: "pkg")
        #expect(throws: TestMapError("the path \"escape/**\" leads out of \(repository.path)")) {
            try PathPattern("escape/**", root: root, boundary: repository.path)
        }
        try FileManager.default.createDirectory(atPath: repository.path(of: "golden"), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: repository.path(of: "pkg/inside"), withDestinationPath: repository.path(of: "golden"))
        let inside = try PathPattern("inside", root: root, boundary: repository.path)
        #expect(inside.matches(repository.path(of: "golden/a.txt")))
    }

    @Test(arguments: [
        ("", "the path \"\" isn't relative to the package"),
        ("/etc/passwd", "the path \"/etc/passwd\" isn't relative to the package"),
        ("**/../../x", "the path \"**/../../x\" holds . or .. after a wildcard"),
        ("golden/*/./x", "the path \"golden/*/./x\" holds . or .. after a wildcard"),
    ])
    func aPatternThatIsAbsoluteEmptyOrUnclearIsRefused(text: String, reason: String) {
        #expect(throws: TestMapError(reason)) {
            try self.pattern(text)
        }
    }

    /// A pattern of the package `/repo/pkg`, in the repository `/repo`.
    func pattern(_ text: String) throws -> PathPattern {
        try PathPattern(text, root: "/repo/pkg", boundary: "/repo")
    }
}
