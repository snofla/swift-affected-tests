@testable import AffectedTestsCore
import Foundation
import TestSupport
import Testing

@Suite struct PathsTests {
    @Test(arguments: [
        ("/pkg", "Sources/A.swift", "/pkg/Sources/A.swift"),
        ("/pkg/", "Sources/A.swift", "/pkg/Sources/A.swift"),
        ("/pkg", "/elsewhere/A.swift", "/elsewhere/A.swift"),
    ])
    func joinAppendsARelativePathAndKeepsAnAbsoluteOne(base: String, relative: String, expected: String) {
        #expect(Paths.join(base, relative) == expected)
    }

    @Test(arguments: [
        ("/repo/swift/README.md", "/repo/swift", "README.md"),
        ("/repo/swift/Sources/A.swift", "/repo/swift/", "Sources/A.swift"),
        ("/repo/AR.md", "/repo/swift", "../AR.md"),
        ("/repo/docs/guide.md", "/repo/swift", "../docs/guide.md"),
        ("/other/x.md", "/repo/swift", "../../other/x.md"),
        ("/repo/swift/../AR.md", "/repo/swift", "../AR.md"),
        ("/repo/swift", "/repo/swift", "."),
        ("/repo", "/repo/swift", ".."),
    ])
    func relativeNamesAPathFromADirectoryWithUpLevels(path: String, directory: String, expected: String) {
        #expect(Paths.relative(path, to: directory) == expected)
    }

    @Test(arguments: [
        ("Sources/../Tests/./A.swift", "/pkg", "/pkg/Tests/A.swift"),
        ("/elsewhere/./A.swift", "/pkg", "/elsewhere/A.swift"),
    ])
    func resolveJoinsAndNormalizes(relative: String, base: String, expected: String) {
        #expect(Paths.resolve(relative, against: base) == expected)
    }

    @Test(arguments: [
        ("/pkg/Sources/../Tests/./A.swift", "/pkg/Tests/A.swift"),
        ("/pkg/Sources/", "/pkg/Sources"),
        ("/", "/"),
    ])
    func normalizeStandardizesAPathThatDoesNotExist(path: String, expected: String) {
        #expect(Paths.normalize(path) == expected)
    }

    @Test func normalizeDropsATrailingSlashFromADirectoryThatExists() throws {
        let directory = try TemporaryDirectory()
        defer {
            directory.remove()
        }
        let real = Paths.normalize(directory.path)
        #expect(!real.hasSuffix("/"))
        #expect(Paths.normalize(directory.path + "/") == real)
    }

    @Test func normalizeResolvesSymlinks() throws {
        let directory = try TemporaryDirectory()
        defer {
            directory.remove()
        }
        let file = try directory.write("", to: "real/A.swift")
        try FileManager.default.createSymbolicLink(atPath: directory.path(of: "link"), withDestinationPath: directory.path(of: "real"))
        #expect(Paths.normalize(directory.path(of: "link/A.swift")) == file)
    }

    @Test func normalizeKeepsTheNameOfADeletedFileUnderItsResolvedDirectory() throws {
        let directory = try TemporaryDirectory()
        defer {
            directory.remove()
        }
        try directory.write("", to: "real/Kept.swift")
        try FileManager.default.createSymbolicLink(atPath: directory.path(of: "link"), withDestinationPath: directory.path(of: "real"))
        let normalized = Paths.normalize(directory.path(of: "link/Gone/Deleted.swift"))
        #expect(normalized == directory.path(of: "real/Gone/Deleted.swift"))
    }

    @Test(arguments: [
        ("/pkg/Sources/A.swift", "/pkg", true),
        ("/pkg", "/pkg", true),
        ("/pkg/A.swift", "/pkg/", true),
        ("/pkg2/A.swift", "/pkg", false),
        ("/A.swift", "/pkg", false),
    ])
    func isInsideTellsAPathInADirectoryFromOneBesideIt(path: String, directory: String, expected: Bool) {
        #expect(Paths.isInside(path, directory) == expected)
    }
}
// Probe of row 72: a change to this file alone.
