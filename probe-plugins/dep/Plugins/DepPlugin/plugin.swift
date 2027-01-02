import PackagePlugin
@main struct DepPlugin: BuildToolPlugin {
    func createBuildCommands(context: PluginContext, target: Target) throws -> [Command] {
        let out = context.pluginWorkDirectoryURL.appending(path: "Generated.swift")
        return [.buildCommand(displayName: "gen", executable: try context.tool(named: "DepGen").url, arguments: [out.path], outputFiles: [out])]
    }
}
