@testable import AffectedTestsCLI
@testable import AffectedTestsCore
import Foundation
import TestSupport
import Testing

/// What the command selects for a change to a build-tool plugin's tool, in
/// a model that doesn't list plugins, as the plugin writes it (row 32): in a
/// package whose `Core` uses the plugin `GenPlugin`, which runs `Gen`, and
/// whose `Other` uses none.
@Suite struct PluginsCommandTests {
    /// Without `--read-manifests`, every test target runs whole, and a
    /// warning names the option.
    @Test func withoutTheOptionEveryTestTargetRunsWhole() throws {
        let package = try Self.package()
        defer {
            package.remove()
        }
        let run = try CommandTests.run(package, changing: "Sources/Gen/main.swift", ["--package-path", package.path])
        #expect(run.status == 0)
        #expect(run.output == ["--filter", #"^CoreTests\.|^OtherTests\."#])
        #expect(run.errors == [
            "warning: Sources/Gen/main.swift may be a build-tool plugin's or its tool's, and the model doesn't list which targets use plugins, which --read-manifests reads: every test target runs whole",
        ])
    }

    /// With it, `swift package dump-package` lists the plugin and its use,
    /// and the change selects the tests of the target that uses it.
    @Test func withTheOptionTheManifestNamesThePlugin() throws {
        let package = try Self.package()
        defer {
            package.remove()
        }
        let run = try CommandTests.run(package, changing: "Sources/Gen/main.swift", ["--package-path", package.path, "--read-manifests"])
        #expect(run.output == ["--filter", #"^CoreTests\.(?:CoreTests)/"#])
        #expect(run.errors.isEmpty)
    }

    /// When `dump-package` fails, a warning says so and the model is kept;
    /// without the option, or in a model that lists plugins, it doesn't run.
    @Test func aFailingDumpPackageKeepsTheModel() throws {
        let directory = try TemporaryDirectory()
        defer {
            directory.remove()
        }
        let streams = try Streams(in: directory, input: "")
        let console = Console(output: streams.output, error: streams.error, input: streams.input)
        let failing = Project.SwiftPackageReader { _ in
            throw CocoaError(.fileNoSuchFile)
        } dumpPackage: { _ in
            throw CocoaError(.fileReadCorruptFile)
        }
        let unlisted = Project.Model(root: Project.Unit(directory: directory.path, targets: []), pluginsUnlisted: true)
        let listed = Project.Model(root: Project.Unit(directory: directory.path, targets: []))
        let reading = try PinsCommandTests.options(["--read-manifests"])
        #expect(Command.listingPlugins(reading, in: unlisted, reader: failing, console: console) == unlisted)
        #expect(Command.listingPlugins(reading, in: listed, reader: failing, console: console) == listed)
        #expect(Command.listingPlugins(try PinsCommandTests.options([]), in: unlisted, reader: failing, console: console) == unlisted)
        let errors = try streams.errors()
        #expect(errors.count == 1)
        #expect(errors.first?.hasPrefix("warning: --read-manifests couldn't read the plugins with swift package dump-package (") == true)
        #expect(errors.first?.hasSuffix("), so a change that may be a plugin's runs every test target whole") == true)
    }

    /// The package, with its model as the plugin writes it: `Gen`, `Core`,
    /// `Other` and their tests, and no plugin.
    static func package() throws -> TemporaryDirectory {
        let package = try TemporaryDirectory()
        try package.write(Self.manifest, to: "Package.swift")
        let gen = try package.write("print(1)\n", to: "Sources/Gen/main.swift")
        let core = try package.write("public let core = 1\n", to: "Sources/Core/Core.swift")
        let other = try package.write("public let other = 1\n", to: "Sources/Other/Other.swift")
        try package.write("// the plugin\n", to: "Plugins/GenPlugin/plugin.swift")
        let coreTests = try package.write("import Testing\nimport Core\n@Suite struct CoreTests {\n    @Test func core() {}\n}\n", to: "Tests/CoreTests/CoreTests.swift")
        let otherTests = try package.write("import Testing\nimport Other\n@Suite struct OtherTests {\n    @Test func other() {}\n}\n", to: "Tests/OtherTests/OtherTests.swift")
        let root = package.path
        let targets = [
            Project.Target(name: "Gen", moduleName: "Gen", kind: .executable, directory: root + "/Sources/Gen", sources: [gen], dependencies: []),
            Project.Target(name: "Core", moduleName: "Core", kind: .library, directory: root + "/Sources/Core", sources: [core], dependencies: []),
            Project.Target(name: "Other", moduleName: "Other", kind: .library, directory: root + "/Sources/Other", sources: [other], dependencies: []),
            Project.Target(name: "CoreTests", moduleName: "CoreTests", kind: .test, directory: root + "/Tests/CoreTests", sources: [coreTests], dependencies: ["Core"]),
            Project.Target(name: "OtherTests", moduleName: "OtherTests", kind: .test, directory: root + "/Tests/OtherTests", sources: [otherTests], dependencies: ["Other"]),
        ]
        let model = Project.Model(root: Project.Unit(directory: root, targets: targets), pluginsUnlisted: true)
        try package.write(String(decoding: try JSONEncoder().encode(model), as: UTF8.self), to: "model.json")
        return package
    }

    static let manifest = """
        // swift-tools-version:5.9
        import PackageDescription

        let package = Package(
            name: "Plugins",
            targets: [
                .executableTarget(name: "Gen"),
                .plugin(name: "GenPlugin", capability: .buildTool(), dependencies: ["Gen"]),
                .target(name: "Core", plugins: ["GenPlugin"]),
                .target(name: "Other"),
                .testTarget(name: "CoreTests", dependencies: ["Core"]),
                .testTarget(name: "OtherTests", dependencies: ["Other"]),
            ]
        )
        """
}
