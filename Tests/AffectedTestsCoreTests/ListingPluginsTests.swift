@testable import AffectedTestsCore
import Foundation
import TestSupport
import Testing

/// The plugin targets and their uses that a model written by the plugin
/// doesn't list, read from `swift package dump-package` in each unit's
/// folder with `--read-manifests` (row 32).
@Suite struct ListingPluginsTests {
    /// A plugin of the package's own, with its tool, and one of a local
    /// package, in a folder of its own; a plugin of a package from a
    /// registry is none.
    @Test func dumpPackageListsThePluginsAndTheirUses() throws {
        let model = try Self.reader(dumping: Self.dumps).listingPlugins(of: Self.model)
        #expect(!model.pluginsUnlisted)
        let plugin = try #require(model.target(named: "GenPlugin"))
        #expect(plugin.kind == .plugin)
        #expect(plugin.directory == "/repo/A/Plugins/GenPlugin")
        #expect(plugin.dependencies == ["Gen"])
        #expect(model.target(named: "Core")?.dependencies == ["GenPlugin"])
        #expect(model.target(named: "Other")?.dependencies == ["DepPlugin"])
        #expect(model.target(named: "CoreTests")?.dependencies == ["Core"])
        let depPlugin = try #require(model.units.first?.target(named: "DepPlugin"))
        #expect(depPlugin.directory == "/repo/B/Tools/DepPlugin")
        #expect(depPlugin.dependencies == ["DepGen"])
        let selection = Selector(project: model) { _ in nil }.select(changedFiles: ["/repo/B/Sources/DepGen/main.swift"])
        #expect(selection.affectedModules == ["DepGen", "DepPlugin", "Other"])
        #expect(selection.pluginFiles == nil)
    }

    /// A folder where `dump-package` fails fails the read, and so does a
    /// dependency of no kind.
    @Test func aFailingOrMalformedDumpFailsTheRead() throws {
        let other = try #require(Self.dumps["/repo/B"])
        #expect(throws: CocoaError.self) {
            try Self.reader(dumping: [:]).listingPlugins(of: Self.model)
        }
        let target = #"{"targets": [{"name": "Core", "type": "regular", "dependencies": [{}]}], "products": [], "dependencies": []}"#
        #expect(throws: DecodingError.self) {
            try Self.reader(dumping: ["/repo/A": target, "/repo/B": other]).listingPlugins(of: Self.model)
        }
        let package = #"{"targets": [], "products": [], "dependencies": [{}]}"#
        #expect(throws: DecodingError.self) {
            try Self.reader(dumping: ["/repo/A": package, "/repo/B": other]).listingPlugins(of: Self.model)
        }
    }

    /// Runs `swift package dump-package` on a package of its own, offline:
    /// it reads the manifest alone, without resolving.
    @Test func dumpPackageReadsAManifestWithSwiftPM() throws {
        let directory = try TemporaryDirectory()
        defer {
            directory.remove()
        }
        try directory.write(Self.manifest, to: "Package.swift")
        let core = Project.Target(name: "Core", moduleName: "Core", kind: .library, directory: directory.path(of: "Sources/Core"), sources: [], dependencies: [])
        let model = Project.Model(root: Project.Unit(directory: directory.path, targets: [core]), pluginsUnlisted: true)
        let listed = try Project.SwiftPackageReader().listingPlugins(of: model)
        #expect(listed.target(named: "Core")?.dependencies == ["GenPlugin"])
        #expect(listed.target(named: "GenPlugin")?.dependencies == ["Gen"])
    }

    /// A reader whose `dump-package` writes `dumps` in each folder.
    static func reader(dumping dumps: [String: String]) -> Project.SwiftPackageReader {
        Project.SwiftPackageReader(
            describe: { _ in
                throw CocoaError(.fileNoSuchFile)
            },
            dumpPackage: { directory in
                guard let json = dumps[directory] else {
                    throw CocoaError(.fileNoSuchFile)
                }
                return Data(json.utf8)
            }
        )
    }

    /// A as the plugin writes it, which depends on B by path: no plugin
    /// target, and no use of one.
    static let model = Project.Model(
        root: Project.Unit(directory: "/repo/A", targets: [
            .init(name: "Gen", moduleName: "Gen", kind: .executable, directory: "/repo/A/Sources/Gen", sources: [], dependencies: []),
            .init(name: "Core", moduleName: "Core", kind: .library, directory: "/repo/A/Sources/Core", sources: [], dependencies: []),
            .init(name: "Other", moduleName: "Other", kind: .library, directory: "/repo/A/Sources/Other", sources: [], dependencies: []),
            .init(name: "CoreTests", moduleName: "CoreTests", kind: .test, directory: "/repo/A/Tests/CoreTests", sources: [], dependencies: ["Core"]),
        ]),
        units: [
            Project.Unit(name: "B", directory: "/repo/B", targets: [
                .init(name: "DepGen", moduleName: "DepGen", kind: .executable, directory: "/repo/B/Sources/DepGen", sources: [], dependencies: []),
            ]),
        ],
        pluginsUnlisted: true
    )

    /// What `dump-package` writes for A and B, as measured with Swift 6.2
    /// on Linux and macOS: a plugin use by name alone, by name and package,
    /// and of a package from a registry; a tool by name, and by `.target`.
    static let dumps = [
        "/repo/A": """
            {"targets": [
               {"name": "Gen", "type": "executable", "path": null, "dependencies": []},
               {"name": "GenPlugin", "type": "plugin", "path": null, "dependencies": [{"byName": ["Gen", null]}]},
               {"name": "Core", "type": "regular", "path": null, "dependencies": [], "pluginUsages": [{"plugin": ["GenPlugin", null]}]},
               {"name": "Other", "type": "regular", "path": null, "dependencies": [],
                "pluginUsages": [{"plugin": ["DepPlugin", "b"]}, {"plugin": ["Lint", "swift-lint"]}]},
               {"name": "CoreTests", "type": "test", "path": null, "dependencies": [{"byName": ["Core", null]}]}
             ],
             "products": [],
             "dependencies": [
               {"fileSystem": [{"identity": "b", "path": "/repo/B"}]},
               {"registry": [{"identity": "swift-lint"}]}
             ]}
            """,
        "/repo/B": """
            {"targets": [
               {"name": "DepGen", "type": "executable", "path": null, "dependencies": []},
               {"name": "DepPlugin", "type": "plugin", "path": "Tools/DepPlugin", "dependencies": [{"target": ["DepGen", null]}]}
             ],
             "products": [{"name": "DepPlugin", "targets": ["DepPlugin"], "type": {"plugin": null}}],
             "dependencies": []}
            """,
    ]

    /// A manifest whose `Core` uses the build-tool plugin `GenPlugin`, which
    /// runs the executable `Gen`.
    static let manifest = """
        // swift-tools-version:5.9
        import PackageDescription

        let package = Package(
            name: "Plugins",
            targets: [
                .executableTarget(name: "Gen"),
                .plugin(name: "GenPlugin", capability: .buildTool(), dependencies: ["Gen"]),
                .target(name: "Core", plugins: ["GenPlugin"]),
            ]
        )
        """
}
