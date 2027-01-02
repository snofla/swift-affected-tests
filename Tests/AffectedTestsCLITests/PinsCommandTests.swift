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
        let warning = "warning: Package.resolved changed the pin of swift-log, whose products no target uses, so which of the targets that use another package's products it reaches is unknown: the test targets that depend on Core run whole"
        let run = try Self.run(package)
        #expect(run.output == ["--filter", #"^CoreTests\."#])
        #expect(run.errors == [warning])
        #expect(try Self.run(package, ["--explain"]).errors.last == warning)
    }

    /// Without `--model`, the project comes from `describe`, which gives
    /// the product's name alone, and `dump-package` names its package, only
    /// when `Package.resolved` changed.
    @Test func withoutAModelDumpPackageNamesThePackages() throws {
        let package = try TemporaryDirectory()
        defer {
            package.remove()
        }
        try package.write(PinFixtures.remoteManifest(tests: #".testTarget(name: "CoreTests", dependencies: ["Core"]), "#), to: "Package.swift")
        try package.write("public let core = 1\n", to: "Sources/Core/Core.swift")
        try package.write("import Testing\nimport Core\n@Suite struct CoreTests {\n    @Test func core() {}\n}\n", to: "Tests/CoreTests/CoreTests.swift")
        try package.write(Self.pins(kit: "1.0.0"), to: Self.resolved)
        try Self.initialize(package)
        try package.write(Self.pins(kit: "1.1.0"), to: Self.resolved)
        let run = try CommandTests.run(["--package-path", package.path])
        #expect(run.output == Self.filter)
    }

    /// `dump-package` failing is an unknown change, and a model from
    /// `--model` keeps its packages, which the plugin writes.
    @Test func aFailingDumpPackageIsAnUnknownChange() throws {
        let package = try Self.repository(products: [.init(name: "Kit", package: nil)])
        defer {
            package.remove()
        }
        try package.write(Self.pins(kit: "1.1.0"), to: Self.resolved)
        let project = try Project.Model(modelFile: try #require(FileManager.default.contents(atPath: package.path(of: "model.json"))))
        let failing = Project.SwiftPackageReader { _ in
            throw CocoaError(.fileNoSuchFile)
        } dumpPackage: { _ in
            throw CocoaError(.fileNoSuchFile)
        }
        let changed = [package.path(of: Self.resolved)]
        let described = try Self.options(["--package-path", package.path])
        let failed = Command.resolvedChange(described, project: project, changedFiles: changed, reader: failing)
        #expect(failed.change == .unknown(reason: "swift package dump-package, which names the package of each product, failed"))
        let modelled = try Self.options(["--package-path", package.path, "--model", "model.json"])
        let kept = Command.resolvedChange(modelled, project: project, changedFiles: changed, reader: failing)
        #expect(kept.change == .packages(["swift-kit"]))
        #expect(kept.project == project)
        #expect(Command.resolvedChange(described, project: project, changedFiles: [], reader: failing).change == nil)
        let run = try Self.run(package, ["--format", "explain"])
        #expect(run.output.first == "Run all tests: Package.resolved changed, and the package of Kit, which Core uses, is unknown.")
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

    /// A `Package.resolved` with swift-kit at `kit` and swift-log at `log`.
    static func pins(kit: String, log: String = "1.0.0") -> String {
        PinFixtures.resolved([("swift-kit", kit), ("swift-log", log)])
    }
}
