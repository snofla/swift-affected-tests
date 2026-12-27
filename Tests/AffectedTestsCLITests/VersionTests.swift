import AffectedTestsCLI
import Foundation
import Testing

/// The package's version: what `--version` prints, that CHANGELOG.md names it
/// as its newest release, and that the examples of installing it name it.
/// Items 28, 47 and 86 of TODOs-Archive.md.
@Suite struct VersionTests {
    @Test func versionPrintsTheVersion() throws {
        let run = try CommandTests.run(["--version"])
        #expect(run.status == 0)
        #expect(run.output == [Version.current])
        #expect(run.errors.isEmpty)
    }

    @Test func theVersionIsASemanticVersionWithoutAV() {
        #expect(Version.current.wholeMatch(of: /[0-9]+\.[0-9]+\.[0-9]+/) != nil)
    }

    @Test func theChangelogsNewestReleaseIsTheVersion() throws {
        let text = try Self.text(of: "CHANGELOG.md")
        let newest = text.split(separator: "\n").first { line in
            line.hasPrefix("## ")
        }
        #expect(newest == "## \(Version.current)")
    }

    /// The release pull request sets the version in the examples of
    /// Documentation/installing.md too: how to install a release, and how to
    /// depend on this package.
    @Test func theInstallingExamplesNameTheVersion() throws {
        let lines = try Self.text(of: "Documentation/installing.md").split(separator: "\n")
        let install = lines.filter { line in
            line.hasPrefix("VERSION=")
        }
        let dependency = lines.compactMap { line in
            line.firstMatch(
                of: /\.package\(url: "https:\/\/github\.com\/snofla\/swift-affected-tests\.git", from: "([^"]*)"\)/
            )?.output.1
        }
        #expect(install == ["VERSION=\(Version.current)"])
        #expect(dependency == [Substring(Version.current)])
    }

    /// swift-affected-tests-plugin is tagged with a release only after the
    /// release, so the README may name an earlier version of it, but never a
    /// later one, which wouldn't resolve.
    @Test func theReadmeNamesNoLaterPluginRelease() throws {
        let text = try Self.text(of: "README.md")
        let plugin = text.firstMatch(
            of: /\.package\(url: "https:\/\/github\.com\/snofla\/swift-affected-tests-plugin\.git", from: "([0-9]+)\.([0-9]+)\.([0-9]+)"\)/
        )
        let named = try #require(plugin).output
        let version = Version.current.split(separator: ".").compactMap { Int($0) }
        let pluginVersion = [named.1, named.2, named.3].compactMap { Int($0) }
        #expect(pluginVersion.lexicographicallyPrecedes(version) || pluginVersion == version)
    }

    /// The text of a file at the package's root.
    private static func text(of file: String) throws -> String {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(file)
        return try String(contentsOf: url, encoding: .utf8)
    }
}
