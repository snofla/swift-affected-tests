@testable import AffectedTestsCore
import Foundation
import Testing

/// What a change that may be a build-tool plugin's, or its tool's, selects
/// in a model that doesn't list plugins, as the plugin's doesn't (row 32):
/// SwiftPM's context shows no plugin target, and no target's use of one, so
/// every test target runs whole, with a warning, in `SelectorTests`'
/// package layout, whose `App` is an executable.
@Suite struct PluginSelectionTests {
    /// An executable target may be a plugin's tool.
    @Test func aChangedExecutableRunsEveryTestTargetWhole() {
        let selection = Self.select(["/pkg/Sources/App/main.swift"])
        let reason = "Sources/App/main.swift may be a build-tool plugin's or its tool's, and the model doesn't list which targets use plugins"
        #expect(selection.runAllReason == nil)
        #expect(selection.changedModules == ["App"])
        #expect(selection.pluginFiles == ["Sources/App/main.swift"])
        #expect(selection.testTargets.map(\.target) == ["CoreTests", "FeatureTests"])
        #expect(selection.testTargets.map(\.all) == [true, true])
        #expect(selection.testTargets[0].reasons == ["\(reason); running the whole target"])
        #expect(selection.pluginsWarning == "warning: \(reason), which --read-manifests reads: every test target runs whole")
    }

    /// A file in a unit's `Plugins` folder, which no target owns in such a
    /// model, is a plugin target's, in the root and in a local package; it
    /// neither runs every test nor is ignored.
    @Test func aFileInAPluginsFolderRunsEveryTestTargetWhole() {
        let unit = Project.Unit(directory: "/B", targets: [])
        let selection = Self.select(["/pkg/Plugins/Gen/plugin.swift", "/B/Plugins/Lint/plugin.swift"], units: [unit])
        #expect(selection.runAllReason == nil)
        #expect(selection.ignoredFiles == [])
        #expect(selection.pluginFiles == ["Plugins/Gen/plugin.swift", "../B/Plugins/Lint/plugin.swift"])
        #expect(selection.testTargets.map(\.all) == [true, true])
        #expect(selection.pluginsWarning?.hasPrefix("warning: Plugins/Gen/plugin.swift, ../B/Plugins/Lint/plugin.swift may each be a build-tool plugin's") == true)
    }

    /// A model that lists plugins, as `describe` does, selects as before;
    /// and when every test runs anyway, there is no warning.
    @Test func aModelThatListsPluginsSelectsAsBefore() {
        let listed = Self.select(["/pkg/Sources/App/main.swift", "/pkg/Plugins/Gen/plugin.swift"], unlisted: false)
        #expect(listed.pluginFiles == nil)
        #expect(listed.runAllReason == "Plugins/Gen/plugin.swift belongs to no target (unaffectedPaths in .affected-tests.json leaves it out)")
        let everything = Self.select(["/pkg/Sources/App/main.swift", "/pkg/Package.swift"])
        #expect(everything.runAllReason == "Package.swift changed")
        #expect(everything.pluginFiles == nil)
        #expect(everything.pluginsWarning == nil)
    }

    /// What `select` selects with `files` changed in `SelectorTests`'
    /// package, and `units` beside it, in a model that doesn't list plugins
    /// unless `unlisted` is false.
    static func select(_ files: [String], units: [Project.Unit] = [], unlisted: Bool = true) -> Selection {
        let model = Project.Model(root: SelectorTests.unit, units: units, pluginsUnlisted: unlisted)
        let selector = Selector(project: model) { path in
            SelectorTests.files[path].map(TokenScanner.scan)
        }
        return selector.select(changedFiles: files)
    }
}
