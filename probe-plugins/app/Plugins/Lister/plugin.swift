import PackagePlugin
@main struct Lister: CommandPlugin {
    func performCommand(context: PluginContext, arguments: [String]) async throws {
        for package in [context.package] + context.package.dependencies.map(\.package) {
            print("package \(package.id): products \(package.products.map { "\($0.name) \(type(of: $0))" })")
            for target in package.targets {
                let deps = target.dependencies.map { dep -> String in
                    switch dep {
                    case .target(let t): return "target \(t.name)"
                    case .product(let p): return "product \(p.name)"
                    @unknown default: return "?"
                    }
                }
                print("  \(target.name) \(type(of: target)) deps \(deps)")
            }
        }
    }
}
