import Foundation

extension Project {
    /// Reads a Swift package and the packages it depends on with
    /// `.package(path:)`, directly or not, with `swift package describe
    /// --type json` in each one's folder, which reads only its manifest:
    /// 0.3 s each, offline, writing nothing (measured in row 88).
    public struct SwiftPackageReader: Reader {
        /// What `swift package describe --type json` writes, as far as a unit
        /// needs it.
        struct Describe: Decodable {
            struct Target: Decodable {
                let name: String
                let c99name: String?
                let type: String
                let path: String
                let sources: [String]?
                let target_dependencies: [String]?
                let product_dependencies: [String]?
            }

            /// A package it depends on: by path, which `type` `fileSystem`
            /// says, with its `path`, or another way, such as from a URL.
            enum Dependency: Decodable {
                case local(path: String)
                case other

                private enum CodingKeys: String, CodingKey {
                    case type, path
                }

                init(from decoder: any Decoder) throws {
                    let container = try decoder.container(keyedBy: CodingKeys.self)
                    let type = try container.decode(String.self, forKey: .type)
                    self = if type == "fileSystem" {
                        .local(path: try container.decode(String.self, forKey: .path))
                    } else {
                        .other
                    }
                }
            }

            /// A product: its `type` is `{"library": ["dynamic"]}` for a
            /// dynamic library, `{"executable": null}` for an executable.
            struct Product: Decodable {
                var isDynamicLibrary: Bool {
                    let library = self.type["library"] ?? nil
                    return library?.contains("dynamic") ?? false
                }

                let name: String
                let targets: [String]
                let type: [String: [String]?]
            }

            init(_ data: Data) throws {
                self = try JSONDecoder().decode(Self.self, from: data)
            }

            /// Its targets, with the targets of the products they use, which
            /// `products` gives by the product's name.
            func targets(products: [String: [String]]) -> [Project.Target] {
                let root = Paths.normalize(self.path)
                let dynamicLibraries = (self.products ?? []).filter(\.isDynamicLibrary)
                let dynamicTargets = Set(dynamicLibraries.flatMap(\.targets))
                return self.targets.map { target in
                    let directory = Paths.resolve(target.path, against: root)
                    let moduleName = target.c99name ?? target.name.replacingOccurrences(of: "-", with: "_")
                    let sourcePaths = target.sources ?? []
                    let sources = sourcePaths.map { source in
                        Paths.resolve(source, against: directory)
                    }
                    let productDependencies = target.product_dependencies ?? []
                    let productTargets = productDependencies.flatMap { product in
                        products[product] ?? []
                    }
                    // `describe` names a product by its name alone; a plugin
                    // that the target uses is among them (row 33).
                    let packageProducts = productDependencies.filter { product in
                        products[product] == nil
                    }
                    return Project.Target(
                        name: target.name,
                        moduleName: moduleName,
                        kind: Project.Target.Kind(describeType: target.type),
                        directory: directory,
                        sources: sources,
                        dependencies: (target.target_dependencies ?? []) + productTargets,
                        isInDynamicLibrary: dynamicTargets.contains(target.name),
                        packageProducts: packageProducts.map { name in
                            Project.Target.PackageProduct(name: name, package: nil)
                        }
                    )
                }
            }

            let path: String
            let targets: [Target]
            let products: [Product]?
            let dependencies: [Dependency]?
            // After the path and the targets, so that a file that is no
            // project model says first that it has neither.
            let name: String

            /// Its products, as a unit holds them (row 98).
            var unitProducts: [Project.Unit.Product] {
                (self.products ?? []).map { product in
                    Project.Unit.Product(name: product.name, targets: product.targets)
                }
            }

            /// The normalized folders of the packages it depends on by path.
            var localDependencies: [String] {
                let dependencies = self.dependencies ?? []
                return dependencies.compactMap { dependency in
                    guard case .local(let path) = dependency else {
                        return nil
                    }
                    return Paths.normalize(path)
                }
            }
        }

        /// What `swift package dump-package` writes, as far as a model that
        /// doesn't list plugins needs it (row 32): each plugin target, with
        /// what it depends on, the plugins each target uses, the products,
        /// and the local packages. Unlike the plugin's context, it shows
        /// them, as the manifest does.
        struct DumpPackage: Decodable {
            struct Target: Decodable {
                let name: String
                let type: String
                let path: String?
                let dependencies: [Dependency]
                let pluginUsages: [Dependency]?
            }

            struct Product: Decodable {
                let name: String
                let targets: [String]
            }

            /// A target's dependency or plugin: `{"product": [name, package,
            /// …]}`, `{"plugin": [name, package]}`, `{"byName": [name, …]}`
            /// or `{"target": [name, …]}`.
            enum Dependency: Decodable {
                case named(String)
                case product(name: String, package: String?)

                private enum CodingKeys: String, CodingKey {
                    case product, plugin, byName, target
                }

                init(from decoder: any Decoder) throws {
                    let container = try decoder.container(keyedBy: CodingKeys.self)
                    guard let key = container.allKeys.first else {
                        throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "a dependency of no kind"))
                    }
                    var values = try container.nestedUnkeyedContainer(forKey: key)
                    let name = try values.decode(String.self)
                    self = switch key {
                    case .byName, .target:
                        .named(name)
                    case .product, .plugin:
                        .product(name: name, package: try values.decodeIfPresent(String.self))
                    }
                }
            }

            /// A package it depends on; a local one, `{"fileSystem": [{"identity":
            /// …, "path": …}]}`, with its folder.
            struct PackageDependency: Decodable {
                struct Details: Decodable {
                    let identity: String
                    let path: String?
                }

                private enum CodingKeys: String, CodingKey {
                    case sourceControl, registry, fileSystem
                }

                init(from decoder: any Decoder) throws {
                    let container = try decoder.container(keyedBy: CodingKeys.self)
                    guard let key = container.allKeys.first else {
                        throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "a dependency of no kind"))
                    }
                    var values = try container.nestedUnkeyedContainer(forKey: key)
                    let details = try values.decode(Details.self)
                    self.identity = details.identity
                    self.localPath = key == .fileSystem ? details.path : nil
                }

                let identity: String
                /// The folder of a local package; nil for any other.
                let localPath: String?
            }

            init(_ data: Data) throws {
                self = try JSONDecoder().decode(Self.self, from: data)
            }

            let targets: [Target]
            let products: [Product]
            let dependencies: [PackageDependency]
        }

        /// - Parameters:
        ///   - describe: what `swift package describe --type json` writes for
        ///     a package's folder; SwiftPM's own when nil.
        ///   - dumpPackage: what `swift package dump-package` writes for a
        ///     package's folder; SwiftPM's own when nil.
        public init(
            describe: (@Sendable (String) throws -> Data)? = nil,
            dumpPackage: (@Sendable (String) throws -> Data)? = nil
        ) {
            self.describe = describe ?? Self.describeOutput(at:)
            self.dumpPackage = dumpPackage ?? Self.dumpPackageOutput(at:)
        }

        /// The package at `path` as the root, and each local package it
        /// depends on as a unit, in the order they are found.
        /// - A dependency on a product of a local package is one on the
        ///   product's targets. The product is looked up by its name, which
        ///   is all that `describe` gives: when two local packages have a
        ///   product of that name, the target depends on the targets of all of
        ///   them, and the project says so in its `ambiguities`.
        public func project(at path: String) throws -> Model {
            let root = try Describe(self.describe(path))
            var seen = Set([Paths.normalize(root.path)])
            var queue = root.localDependencies
            var locals = [Describe]()
            while !queue.isEmpty {
                let directory = queue.removeFirst()
                guard seen.insert(directory).inserted else {
                    continue
                }
                let local = try Describe(self.describe(directory))
                locals.append(local)
                queue += local.localDependencies
            }
            let products = locals.flatMap { local in
                (local.products ?? []).map { product in
                    (product: product, directory: Paths.normalize(local.path))
                }
            }
            let byName = Dictionary(grouping: products, by: \.product.name)
            let productTargets = byName.mapValues { products in
                products.flatMap(\.product.targets)
            }
            let rootDirectory = Paths.normalize(root.path)
            // A local package's test targets are left out of its unit.
            let described = root.targets + locals.flatMap { local in
                local.targets.filter { target in
                    target.type != "test"
                }
            }
            let ambiguities = described.flatMap { target in
                (target.product_dependencies ?? []).compactMap { name -> Ambiguity? in
                    // A product of a package fetched from a URL is in none.
                    guard let products = byName[name], Set(products.map(\.directory)).count > 1 else {
                        return nil
                    }
                    let packages = Set(products.map(\.directory)).sorted().map { folder in
                        Paths.relative(folder, to: rootDirectory)
                    }
                    let reason = "the product \(name), which \(target.name) uses, is in more than one local package (\(packages.joined(separator: ", "))), so which one it uses is unknown"
                    return Ambiguity(target: target.name, candidates: products.flatMap(\.product.targets), reason: reason)
                }
            }
            let units = locals.map { local in
                let targets = local.targets(products: productTargets).filter { target in
                    target.kind != .test
                }
                return Unit(name: local.name, directory: Paths.normalize(local.path), targets: targets, products: local.unitProducts)
            }
            let rootUnit = Unit(directory: rootDirectory, targets: root.targets(products: productTargets), products: root.unitProducts)
            return Model(root: rootUnit, units: units, ambiguities: ambiguities)
        }

        /// `model` with the plugin targets of each unit and the targets' uses
        /// of them, which it doesn't list, from `swift package dump-package`
        /// in the folder of each unit, which reads only the manifest (row
        /// 32). A plugin target's folder is its `path`, or `Plugins/` and its
        /// name; it depends on what its manifest names, as a target that
        /// uses it depends on it. A plugin of a package other than a local
        /// one is none: no change can be in it, and its pin has the packages'.
        public func listingPlugins(of model: Model) throws -> Model {
            let units = [model.root] + model.units
            let dumps = try units.map { unit in
                try DumpPackage(self.dumpPackage(unit.directory))
            }
            let byFolder = zip(units, dumps).reduce(into: [String: DumpPackage]()) { byFolder, unit in
                byFolder[Paths.normalize(unit.0.directory)] = unit.1
            }
            let listed = zip(units, dumps).map { unit, dump in
                let uses = Self.targets(using: dump, in: byFolder)
                let plugins = dump.targets.filter { target in
                    target.type == "plugin"
                }.map { plugin in
                    Project.Target(
                        name: plugin.name,
                        moduleName: plugin.name,
                        kind: .plugin,
                        directory: Paths.resolve(plugin.path ?? "Plugins/\(plugin.name)", against: unit.directory),
                        sources: [],
                        dependencies: plugin.dependencies.flatMap(uses)
                    )
                }
                let targets = unit.targets.map { target in
                    let used = dump.targets.first { $0.name == target.name }?.pluginUsages ?? []
                    return used.isEmpty ? target : target.with(dependencies: target.dependencies + used.flatMap(uses))
                }
                return Unit(kind: unit.kind, name: unit.name, directory: unit.directory, targets: targets + plugins, products: unit.products)
            }
            return Model(root: listed[0], units: Array(listed.dropFirst()), ambiguities: model.ambiguities)
        }

        /// What `dump`'s manifest means by a dependency or a plugin use: the
        /// names of the targets it is, in `dump`'s package or in a local
        /// package's, whose dumps `byFolder` holds. A name alone is a target
        /// of the package's own, or else a product of the package of that
        /// name.
        static func targets(
            using dump: DumpPackage,
            in byFolder: [String: DumpPackage]
        ) -> (DumpPackage.Dependency) -> [String] {
            let own = Set(dump.targets.map(\.name))
            return { use in
                let (name, package) = switch use {
                case .named(let name):
                    (name, name)
                case .product(let name, let package):
                    (name, package ?? name)
                }
                let isOwn = own.contains(name) && package == name
                guard !isOwn else {
                    return [name]
                }
                let local = dump.dependencies.first { dependency in
                    dependency.identity == package.lowercased()
                }?.localPath
                let products = local.flatMap { byFolder[Paths.normalize($0)]?.products } ?? []
                return products.first { $0.name == name }?.targets ?? []
            }
        }

        /// The unit of one package from the output of `swift package describe
        /// --type json`, without the packages it depends on: a dependency on
        /// one of their products names no target.
        static func unit(describeJSON data: Data) throws -> Unit {
            let describe = try Describe(data)
            return Unit(directory: Paths.normalize(describe.path), targets: describe.targets(products: [:]), products: describe.unitProducts)
        }

        /// The JSON that `swift package describe --type json` writes for the
        /// package at `path`.
        static func describeOutput(at path: String) throws -> Data {
            let output = try Shell.run(["swift", "package", "describe", "--type", "json"], in: path)
            return Self.json(inDescribeOutput: output)
        }

        /// The JSON that `swift package dump-package` writes for the package
        /// at `path`, from inside the plugin (row 32): with the lock of its
        /// build folder ignored, which the plugin's SwiftPM holds, and
        /// without SwiftPM's sandbox of the manifest, which can't start inside
        /// the plugin's on macOS ("sandbox_apply: Operation not permitted"),
        /// whose sandbox still holds it.
        static func dumpPackageOutput(at path: String) throws -> Data {
            let output = try Shell.run(["swift", "package", "--ignore-lock", "--disable-sandbox", "dump-package"], in: path)
            return Self.json(inDescribeOutput: output)
        }

        /// The JSON in what `swift package describe` printed: from its first
        /// `{`, or all of it when it has none, which then fails to decode.
        /// - Older toolchains may print warnings before the JSON.
        static func json(inDescribeOutput output: String) -> Data {
            let start = output.firstIndex(of: "{") ?? output.startIndex
            return Data(output[start...].utf8)
        }

        let describe: @Sendable (String) throws -> Data
        let dumpPackage: @Sendable (String) throws -> Data
    }
}


extension Project.Target.Kind {
    /// The kind of a target as `swift package describe` names it.
    init(describeType: String) {
        self = switch describeType {
        case "library", "regular":
            .library
        case "executable":
            .executable
        case "test":
            .test
        case "macro":
            .macro
        case "plugin":
            .plugin
        case "snippet":
            .snippet
        default:
            .other
        }
    }
}
