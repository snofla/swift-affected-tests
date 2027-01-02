@testable import AffectedTestsCLI
@testable import AffectedTestsCore
import Foundation
import TestSupport
import Testing

/// What the command compares a changed `Package.resolved` with, to select
/// the targets its moved pins reach (row 33), in a git repository that holds
/// `CommandTests`' package, whose `Core` uses the product `Kit` of
/// swift-kit.
@Suite struct PinsCommandTests {
    static let filter = ["--filter", #"^CoreTests\.(?:CoreTests)/"#]
    static let resolved = "Package.resolved"

    @Test func aMovedPinSelectsTheTargetsThatUseItsPackage() throws {
        let package = try Self.repository()
        defer {
            package.remove()
        }
        try package.write(Self.pins(kit: "1.1.0"), to: Self.resolved)
        let run = try Self.run(package)
        #expect(run.status == 0)
        #expect(run.output == Self.filter)
        #expect(run.errors.isEmpty)
        let explained = try Self.run(package, ["--format", "explain"])
        #expect(explained.output.contains("Changed pins in Package.resolved: swift-kit (Core)"))
    }

    /// `--changed-files` names no version to compare with, unless `--base`
    /// does.
    @Test func changedFilesCompareOnlyWithABase() throws {
        let package = try Self.repository()
        defer {
            package.remove()
        }
        try package.write(Self.pins(kit: "1.1.0"), to: Self.resolved)
        let changes = try package.write(Self.resolved + "\n", to: "changes.txt")
        let alone = try Self.run(package, ["--changed-files", changes, "--format", "explain"])
        #expect(alone.output.first == "Run all tests: Package.resolved changed, and --changed-files gives no version of it to compare with, which --base would.")
        let withABase = try Self.run(package, ["--changed-files", changes, "--base", "base"])
        #expect(withABase.output == Self.filter)
    }

    @Test func aVersionWhosePinsCantBeReadRunsEverything() throws {
        let package = try Self.repository()
        defer {
            package.remove()
        }
        try package.write("not JSON", to: Self.resolved)
        let run = try Self.run(package, ["--format", "explain"])
        #expect(run.output.first == "Run all tests: Package.resolved changed, and it holds no pins that can be read.")
    }

    /// A deleted `Package.resolved` holds no pins, so each of its pins
    /// moved, and swift-kit depends on swift-log.
    @Test func aDeletedFileMovesEveryPin() throws {
        let package = try Self.repository(reaches: ["swift-log"])
        defer {
            package.remove()
        }
        try FileManager.default.removeItem(atPath: package.path(of: Self.resolved))
        let run = try Self.run(package, ["--format", "explain"])
        #expect(run.output.contains("Changed pins in Package.resolved: swift-kit (Core), swift-log (Core)"))
    }

    /// A `Package.resolved` that the change adds holds every pin it has
    /// as added.
    @Test func anAddedFileAddsEveryPin() throws {
        let package = try Self.package(reaches: ["swift-log"])
        defer {
            package.remove()
        }
        let pins = try String(contentsOfFile: package.path(of: Self.resolved), encoding: .utf8)
        try FileManager.default.removeItem(atPath: package.path(of: Self.resolved))
        try Self.initialize(package)
        try package.write(pins, to: Self.resolved)
        let run = try Self.run(package, ["--format", "explain"])
        #expect(run.output.contains("Changed pins in Package.resolved: swift-kit (Core), swift-log (Core)"))
    }

    @Test func outsideARepositoryThereIsNothingToCompareWith() throws {
        let package = try Self.package(reaches: [])
        defer {
            package.remove()
        }
        let run = try CommandTests.run(package, changing: Self.resolved, ["--base", "base", "--format", "explain"])
        #expect(run.output.first == "Run all tests: Package.resolved changed, and the package is in no git repository, which would give its version to compare with.")
    }

    /// A pin whose reach is unknown warns on every run, with `--explain`
    /// too, as an ambiguous dependency does.
    @Test func aPinWhoseReachIsUnknownWarns() throws {
        let package = try Self.repository(reaches: nil)
        defer {
            package.remove()
        }
        try package.write(Self.pins(kit: "1.0.0", log: "1.1.0"), to: Self.resolved)
        let warning = Self.warning(package: "swift-log")
        let run = try Self.run(package)
        #expect(run.output == ["--filter", #"^CoreTests\."#])
        #expect(run.errors == [warning])
        #expect(try Self.run(package, ["--explain"]).errors.last == warning)
    }

    /// Without `--model`, the project comes from `describe`, which gives a
    /// product's name alone, and not what its package depends on: a moved
    /// pin runs the subgraph of the targets that use another package's
    /// products, even the one that names it (row 96).
    @Test func withoutAModelAMovedPinRunsTheSubgraph() throws {
        let package = try TemporaryDirectory()
        defer {
            package.remove()
        }
        try package.write(Self.remoteManifest, to: "Package.swift")
        try package.write("public let core = 1\n", to: "Sources/Core/Core.swift")
        try package.write("import Testing\nimport Core\n@Suite struct CoreTests {\n    @Test func core() {}\n}\n", to: "Tests/CoreTests/CoreTests.swift")
        try package.write(Self.pins(kit: "1.0.0"), to: Self.resolved)
        try Self.initialize(package)
        try package.write(Self.pins(kit: "1.1.0"), to: Self.resolved)
        let run = try CommandTests.run(["--package-path", package.path])
        #expect(run.output == ["--filter", #"^CoreTests\."#])
        #expect(run.errors == [Self.warning(package: "swift-kit")])
    }

    /// A product whose package is unknown, as in a model from `describe
    /// --type json`, has no reach either; a change to no file but the
    /// others compares nothing.
    @Test func aProductWhosePackageIsUnknownRunsTheSubgraph() throws {
        let package = try Self.repository(products: [.init(name: "Kit", package: nil)])
        defer {
            package.remove()
        }
        try package.write(Self.pins(kit: "1.1.0"), to: Self.resolved)
        let run = try Self.run(package)
        #expect(run.output == ["--filter", #"^CoreTests\."#])
        #expect(run.errors == [Self.warning(package: "swift-kit")])
        let options = try Self.options(["--package-path", package.path])
        let project = try Project.Model(modelFile: try #require(FileManager.default.contents(atPath: package.path(of: "model.json"))))
        #expect(Command.resolvedChange(options, root: project.root, changedFiles: []) == nil)
    }

    /// The warning for a moved pin of `package`, whose reach is unknown, in
    /// a package whose one target that uses another package's products is
    /// `Core`.
    static func warning(package: String) -> String {
        "warning: Package.resolved changed the pin of \(package), and the model doesn't give what packages depend on, so which of the targets that use another package's products it reaches is unknown: the test targets that depend on Core run whole"
    }

    /// The options that `arguments` parse to.
    static func options(_ arguments: [String]) throws -> Options {
        guard case .run(let options) = try Options.parse(BuiltIn.scannerArguments + arguments) else {
            throw CommandError("\(arguments) parse to no run")
        }
        return options
    }

    /// Runs the command on the model in `package`'s `model.json`, asking git
    /// what changed, unless `arguments` list the changed files.
    static func run(_ package: TemporaryDirectory, _ arguments: [String] = []) throws -> Run {
        try TriviaOnlyCommandTests.run(package, arguments)
    }

    /// `package(reaches:products:)` in a git repository, committed and
    /// tagged `base`.
    static func repository(reaches: [String]? = [], products: [Project.Target.PackageProduct]? = nil) throws -> TemporaryDirectory {
        let package = try Self.package(reaches: reaches, products: products)
        try Self.initialize(package)
        return package
    }

    /// A git repository in `package`, with everything committed, tagged
    /// `base`.
    static func initialize(_ package: TemporaryDirectory) throws {
        _ = try Shell.run(["git", "init", "-q"], in: package.path)
        try TriviaOnlyCommandTests.commit(package)
        _ = try Shell.run(["git", "tag", "base"], in: package.path)
    }

    /// `CommandTests`' package, whose `Core` uses `products`, or the product
    /// `Kit` of swift-kit, which depends on `reaches`, with the pins of
    /// swift-kit and swift-log.
    static func package(reaches: [String]?, products: [Project.Target.PackageProduct]? = nil) throws -> TemporaryDirectory {
        let package = try CommandTests.package()
        let data = try #require(FileManager.default.contents(atPath: package.path(of: "model.json")))
        let model = try Project.Model(modelFile: data)
        let used = products ?? [.init(name: "Kit", package: "swift-kit", reaches: reaches)]
        let targets = model.root.targets.map { target in
            target.name == "Core" ? target.with(packageProducts: used) : target
        }
        let json = try JSONEncoder().encode(Project.Model(root: Project.Unit(directory: model.root.directory, targets: targets)))
        try package.write(String(decoding: json, as: UTF8.self), to: "model.json")
        try package.write(Self.pins(kit: "1.0.0"), to: Self.resolved)
        return package
    }

    /// A manifest whose target `Core` uses the product `Kit` of swift-kit,
    /// a package from a URL, and whose `CoreTests` tests `Core`.
    static let remoteManifest = """
        // swift-tools-version:5.9
        import PackageDescription

        let package = Package(
            name: "Remote",
            dependencies: [.package(url: "https://example.com/team/swift-kit.git", from: "1.0.0")],
            targets: [
                .testTarget(name: "CoreTests", dependencies: ["Core"]),
                .target(name: "Core", dependencies: [.product(name: "Kit", package: "swift-kit")]),
            ]
        )
        """

    /// A `Package.resolved` with swift-kit at `kit` and swift-log at `log`.
    static func pins(kit: String, log: String = "1.0.0") -> String {
        PinFixtures.resolved([("swift-kit", kit), ("swift-log", log)])
    }
}
