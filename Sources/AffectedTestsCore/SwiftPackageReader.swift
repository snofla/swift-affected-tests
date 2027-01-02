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
                    guard try container.decode(String.self, forKey: .type) == "fileSystem" else {
                        self = .other
                        return
                    }
                    self = .local(path: try container.decode(String.self, forKey: .path))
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

        /// - Parameter describe: what `swift package describe --type json`
        ///   writes for a package's folder; SwiftPM's own when nil.
        public init(describe: (@Sendable (String) throws -> Data)? = nil) {
            self.describe = describe ?? Self.describeOutput(at:)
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
                return Unit(name: local.name, directory: Paths.normalize(local.path), targets: targets)
            }
            let rootUnit = Unit(directory: rootDirectory, targets: root.targets(products: productTargets))
            return Model(root: rootUnit, units: units, ambiguities: ambiguities)
        }

        /// The unit of one package from the output of `swift package describe
        /// --type json`, without the packages it depends on: a dependency on
        /// one of their products names no target.
        static func unit(describeJSON data: Data) throws -> Unit {
            let describe = try Describe(data)
            return Unit(directory: Paths.normalize(describe.path), targets: describe.targets(products: [:]))
        }

        /// The JSON that `swift package describe --type json` writes for the
        /// package at `path`.
        static func describeOutput(at path: String) throws -> Data {
            let output = try Shell.run(["swift", "package", "describe", "--type", "json"], in: path)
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
