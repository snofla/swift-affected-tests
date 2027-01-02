import Foundation
import PackagePlugin

/// `swift package affected-tests [--base origin/main] [--format …]`
///
/// Hands SwiftPM's own view of the package to the `affected-tests` tool, so the
/// tool does not need to run `swift package describe` (which a plugin cannot do).
/// All arguments are forwarded to the tool.
@main
struct AffectedTestsPlugin: CommandPlugin {
    func performCommand(context: PluginContext, arguments: [String]) async throws {
        let modelURL = context.pluginWorkDirectoryURL.appending(path: "package-model.json")
        let model = self.model(of: context.package)
        let json = try JSONSerialization.data(withJSONObject: model, options: [.prettyPrinted, .sortedKeys])
        try json.write(to: modelURL)

        let tool = try context.tool(named: "affected-tests")
        let process = Process()
        process.executableURL = tool.url
        process.arguments = ["--package-path", context.package.directoryURL.path, "--model", modelURL.path] + arguments
        // The tool's standard error comes back through a pipe; its standard
        // output goes straight through.
        // - SwiftPM shows everything a plugin writes, to either stream, on
        //   its own standard output; only a diagnostic reaches its standard
        //   error. Item 20 of TODOs-Archive.md.
        let errors = Pipe()
        process.standardError = errors
        try process.run()
        let errorText = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        switch process.terminationStatus {
        case 0:
            Self.pass(errors: errorText)
        case 3, 4:
            // `--format regex` found nothing to run, or `--check` found a
            // problem, which its output lists (row 89).
            // - SwiftPM exits with 1 for any plugin that fails, whatever its
            //   status, so only this error's message tells it from an error.
            Self.pass(errors: errorText)
            throw ExitCode(process.terminationStatus)
        case let status:
            Self.report(errors: errorText)
            throw ExitCode(status)
        }
    }

    /// Passes on what the tool wrote to standard error when it succeeded: each
    /// `warning: ` line as a warning diagnostic, which reaches SwiftPM's
    /// standard error, and the rest, what `--explain` wrote, where it was
    /// before, which is SwiftPM's standard output after the result.
    /// - A warning written to the plugin's standard error would reach
    ///   SwiftPM's standard output too, and a script reading the result would
    ///   take it for part of it. Item 22 of TODOs-Archive.md.
    static func pass(errors text: String) {
        let prefix = "warning: "
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        let warnings = lines.filter { line in
            line.hasPrefix(prefix)
        }
        let rest = lines.filter { line in
            !line.hasPrefix(prefix)
        }
        for warning in warnings {
            Diagnostics.warning(String(warning.dropFirst(prefix.count)))
        }
        FileHandle.standardError.write(Data(rest.joined(separator: "\n").utf8))
    }

    /// Reports what the tool wrote to standard error when it failed as one
    /// diagnostic, without the `error: ` it begins with, which SwiftPM adds.
    /// A failure with no message, such as a crash, is reported as one too.
    static func report(errors text: String) {
        let message = Self.message(fromErrors: text)
        guard !message.isEmpty else {
            return Diagnostics.error("affected-tests failed without a message")
        }
        Diagnostics.error(message)
    }

    /// The tool's error message: `text` without surrounding whitespace and
    /// without a leading `error: `. It can span several lines, such as a
    /// failing git command's own message.
    static func message(fromErrors text: String) -> String {
        let message = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefix = "error: "
        guard message.hasPrefix(prefix) else {
            return message
        }
        return String(message.dropFirst(prefix.count))
    }

    /// Same shape as `Project.Model` in AffectedTestsCore: the package as the
    /// root, and each package it depends on by path, directly or not, as a
    /// unit (row 88).
    func model(of package: Package) -> [String: Any] {
        let localPackages = Self.localPackages(of: package)
        let localProducts = Set(localPackages.flatMap(\.products).map(\.id))
        let packageProducts = Self.packageProducts(of: package)
        let units = localPackages.map { local in
            [
                "kind": "package",
                "name": local.displayName,
                "directory": local.directoryURL.path,
                // SwiftPM lists no test targets of a dependency.
                "targets": self.targets(of: local, localProducts: localProducts, packageProducts: packageProducts),
            ] as [String: Any]
        }
        return [
            "root": package.directoryURL.path,
            "targets": self.targets(of: package, localProducts: localProducts, packageProducts: packageProducts),
            // The package's products, whose affected ones the JSON lists
            // (row 98).
            "products": package.products.map { product in
                ["name": product.name, "targets": product.targets.map(\.name)] as [String: Any]
            },
            "units": units,
            // SwiftPM's context shows no plugin target, and no target's use
            // of a plugin (row 32).
            "pluginsUnlisted": true,
        ]
    }

    /// The products of the packages other than local ones that `package`
    /// depends on, directly or not, by their IDs, each in the shape of
    /// `Project.Target.PackageProduct` in AffectedTestsCore: the identity of
    /// its package, which `Package.resolved` names its pin by, and those of
    /// the packages that package depends on, directly or not (row 33). A
    /// product that two such packages have gets no package.
    static func packageProducts(of package: Package) -> [Product.ID: [String: Any]] {
        let packages = Self.packages(reachedFrom: package.dependencies.map(\.package))
        let remote = packages.filter { package in
            if case .local = package.origin {
                return false
            }
            return true
        }
        let products = remote.flatMap { package in
            package.products.map { product in
                (id: product.id, name: product.name, package: package)
            }
        }
        let byID = Dictionary(grouping: products, by: \.id)
        return byID.mapValues { products in
            let product = products[0]
            guard products.count == 1 else {
                return ["name": product.name]
            }
            let reached = Self.packages(reachedFrom: product.package.dependencies.map(\.package))
            return ["name": product.name, "package": product.package.id, "reaches": reached.map(\.id).sorted()]
        }
    }

    /// `packages`, and the packages they depend on, directly or not, each
    /// once.
    static func packages(reachedFrom packages: [Package]) -> [Package] {
        var found = [Package]()
        var seen = Set<Package.ID>()
        var queue = packages
        while !queue.isEmpty {
            let next = queue.removeFirst()
            guard seen.insert(next.id).inserted else {
                continue
            }
            found.append(next)
            queue += next.dependencies.map(\.package)
        }
        return found
    }

    /// The packages that `package` depends on by path, directly or through
    /// another, each once, in the order they are found.
    static func localPackages(of package: Package) -> [Package] {
        var found = [Package]()
        var seen = Set<Package.ID>()
        var queue = package.dependencies.map(\.package)
        while !queue.isEmpty {
            let next = queue.removeFirst()
            guard case .local = next.origin, seen.insert(next.id).inserted else {
                continue
            }
            found.append(next)
            queue += next.dependencies.map(\.package)
        }
        return found
    }

    /// The package's targets, in the shape of `Project.Target`.
    func targets(
        of package: Package,
        localProducts: Set<Product.ID>,
        packageProducts: [Product.ID: [String: Any]]
    ) -> [[String: Any]] {
        let dynamicLibraries = package.products.filter { product in
            (product as? LibraryProduct)?.kind == .dynamic
        }
        let dynamicTargets = Set(dynamicLibraries.flatMap(\.targets).map(\.name))
        return package.targets.compactMap { target in
            self.model(
                of: target,
                isInDynamicLibrary: dynamicTargets.contains(target.name),
                localProducts: localProducts,
                packageProducts: packageProducts
            )
        }
    }

    /// Same shape as `Project.Target` in AffectedTestsCore, or nil for a
    /// target that isn't a source module, such as a binary or system-library
    /// target, which the model leaves out.
    func model(
        of target: any Target,
        isInDynamicLibrary: Bool,
        localProducts: Set<Product.ID>,
        packageProducts: [Product.ID: [String: Any]]
    ) -> [String: Any]? {
        guard let module = target as? SourceModuleTarget else {
            return nil
        }
        let kind = switch module.kind {
        case .test:
            "test"
        case .executable:
            "executable"
        case .snippet:
            "snippet"
        case .macro:
            "macro"
        default:
            "library"
        }
        let dependencies = target.dependencies.flatMap { dependency in
            Self.targetNames(of: dependency, localProducts: localProducts)
        }
        let sources = module.sourceFiles.map { file in
            file.url.path
        }
        // A product of a package other than a local one; the context shows
        // no plugin that the target uses.
        let products = target.dependencies.compactMap { dependency -> [String: Any]? in
            guard case .product(let product) = dependency, !localProducts.contains(product.id) else {
                return nil
            }
            return packageProducts[product.id] ?? ["name": product.name]
        }
        return [
            "name": target.name,
            "moduleName": module.moduleName,
            "kind": kind,
            "directory": target.directoryURL.path,
            "sources": sources,
            "dependencies": dependencies,
            "isInDynamicLibrary": isInDynamicLibrary,
            "packageProducts": products,
        ]
    }

    /// The name of the target a dependency names, or the names of the
    /// targets of a product of a local package; none for any other product.
    static func targetNames(of dependency: TargetDependency, localProducts: Set<Product.ID>) -> [String] {
        switch dependency {
        case .target(let target):
            [target.name]
        case .product(let product) where localProducts.contains(product.id):
            product.targets.map(\.name)
        case .product:
            []
        @unknown default:
            []
        }
    }
}


extension AffectedTestsPlugin {
    struct ExitCode: Error, CustomStringConvertible {
        init(_ status: Int32) {
            self.status = status
        }

        let status: Int32

        var description: String {
            if self.status == 3 {
                "no affected tests"
            } else {
                "affected-tests failed with exit code \(self.status)"
            }
        }
    }
}
