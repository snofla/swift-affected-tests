import Foundation

/// The parts of a SwiftPM package that test selection needs.
public struct PackageModel: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case library, executable, test, macro, plugin, snippet, other
    }

    public struct Target: Codable, Equatable, Sendable {
        public init(
            name: String,
            moduleName: String,
            kind: Kind,
            directory: String,
            sources: [String],
            dependencies: [String],
            isInDynamicLibrary: Bool = false
        ) {
            self.name = name
            self.moduleName = moduleName
            self.kind = kind
            self.directory = directory
            self.sources = sources
            self.dependencies = dependencies
            self.isInDynamicLibrary = isInDynamicLibrary
        }

        /// Target name as written in Package.swift.
        public let name: String
        /// Module name (c99name), as used in `import` and in test identifiers.
        public let moduleName: String
        public let kind: Kind
        /// Absolute path of the target directory.
        public let directory: String
        /// Absolute paths of the target's source files.
        public let sources: [String]
        /// Names of the targets this target depends on: in its own package,
        /// and the targets of the products it uses from a local package.
        /// SwiftPM requires a target's name to be unique among the packages
        /// of a build, so a name tells the target.
        public let dependencies: [String]
        /// True when a dynamic library product of the package holds the
        /// target, which a test may load from the build folder.
        public let isInDynamicLibrary: Bool

        /// True when a test can run the target's code as a program of its
        /// own, without importing it: an executable target, or one in a
        /// dynamic library (row 54).
        public var runsOnItsOwn: Bool {
            self.kind == .executable || self.isInDynamicLibrary
        }
    }

    /// A package that the package depends on with `.package(path:)`,
    /// directly or through another local package (row 88).
    public struct LocalPackage: Codable, Equatable, Sendable {
        public init(name: String, directory: String, targets: [Target]) {
            self.name = name
            self.directory = directory
            self.targets = targets
        }

        public let name: String
        /// Absolute path of the folder that holds its `Package.swift`.
        public let directory: String
        /// Its targets, without its test targets, which a build of the
        /// package that depends on it doesn't run.
        public let targets: [Target]
    }

    public init(root: String, targets: [Target], localPackages: [LocalPackage] = []) {
        self.root = root
        self.targets = targets
        self.localPackages = localPackages
    }

    /// The same model with every path standardised and symlinks resolved.
    public func normalized() -> PackageModel {
        let localPackages = self.localPackages.map { package in
            LocalPackage(
                name: package.name,
                directory: Paths.normalize(package.directory),
                targets: package.targets.map(\.normalized)
            )
        }
        let root = Paths.normalize(self.root)
        return PackageModel(root: root, targets: self.targets.map(\.normalized), localPackages: localPackages)
    }

    /// The target named `name`, in the package or in a local package.
    public func target(named name: String) -> Target? {
        self.allTargets.first { target in
            target.name == name
        }
    }

    /// The package's targets, then those of its local packages.
    public var allTargets: [Target] {
        self.targets + self.localPackages.flatMap(\.targets)
    }

    /// True when `path` is the package root or lies inside it, once both are
    /// normalized.
    public func contains(_ path: String) -> Bool {
        let root = Paths.normalize(self.root)
        let file = Paths.normalize(path)
        return Paths.isInside(file, root)
    }

    /// Absolute path of the package root.
    public let root: String
    public let targets: [Target]
    /// The packages it depends on by path, directly or not, each once.
    public let localPackages: [LocalPackage]
}


extension PackageModel.Target {
    /// The same target with its directory and sources standardised, and
    /// symlinks resolved.
    var normalized: Self {
        Self(
            name: self.name,
            moduleName: self.moduleName,
            kind: self.kind,
            directory: Paths.normalize(self.directory),
            sources: self.sources.map(Paths.normalize),
            dependencies: self.dependencies,
            isInDynamicLibrary: self.isInDynamicLibrary
        )
    }
}


extension PackageModel {
    private enum CodingKeys: String, CodingKey {
        case root, targets, localPackages
    }

    /// Reads a model as `--model` gives it; `localPackages` may be left out,
    /// as models written before row 88 do.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            root: try container.decode(String.self, forKey: .root),
            targets: try container.decode([Target].self, forKey: .targets),
            localPackages: try container.decodeIfPresent([LocalPackage].self, forKey: .localPackages) ?? []
        )
    }
}


// MARK: - `swift package describe --type json`

extension PackageModel {
    /// Builds a model of one package from the output of `swift package
    /// describe --type json`, without its local packages, which need a
    /// describe each: `describe(packageAt:)` reads them.
    public init(describeJSON data: Data) throws {
        let describe = try Describe(data)
        self.init(root: Paths.normalize(describe.path), targets: describe.targets(products: [:]))
    }

    /// Builds the model of the package at `path`, and of each local package
    /// it depends on, from `describe`, which gives the output of `swift
    /// package describe --type json` for a package's folder (row 88).
    /// - A product of a local package is looked up by its name, which is all
    ///   that `describe` gives; when two local packages have a product of
    ///   that name, a target depends on the targets of both.
    static func describe(packageAt path: String, with describe: (String) throws -> Data) throws -> PackageModel {
        let root = try Describe(describe(path))
        var seen = Set([Paths.normalize(root.path)])
        var queue = root.localDependencies
        var locals = [Describe]()
        while !queue.isEmpty {
            let directory = queue.removeFirst()
            guard seen.insert(directory).inserted else {
                continue
            }
            let local = try Describe(describe(directory))
            locals.append(local)
            queue += local.localDependencies
        }
        let products = locals.flatMap { local in
            local.products ?? []
        }
        let productTargets = Dictionary(grouping: products, by: \.name).mapValues { products in
            products.flatMap(\.targets)
        }
        let localPackages = locals.map { local in
            let targets = local.targets(products: productTargets).filter { target in
                target.kind != .test
            }
            return LocalPackage(name: local.name, directory: Paths.normalize(local.path), targets: targets)
        }
        return PackageModel(
            root: Paths.normalize(root.path),
            targets: root.targets(products: productTargets),
            localPackages: localPackages
        )
    }
}


extension PackageModel {
    /// The model in a file that `--model` names: the tool's own model, as the
    /// plugin writes it, or the output of `swift package describe --type
    /// json` (row 59).
    /// - Throws: `ModelFileError`, which says what each format found wrong,
    ///   when the file is neither.
    public init(modelFile data: Data) throws {
        let asModel: DecodingError
        do {
            self = try JSONDecoder().decode(Self.self, from: data)
            return
        } catch let error as DecodingError {
            asModel = error
        }
        do {
            self = try Self(describeJSON: Self.json(inDescribeOutput: String(decoding: data, as: UTF8.self)))
        } catch let error as DecodingError {
            throw ModelFileError(asModel: Self.reason(asModel), asDescribe: Self.reason(error))
        }
    }

    /// What a decoding error found wrong, and where: `no "root"`,
    /// `no "name" at targets[0]`, `root: ` and the decoder's words, or
    /// `not JSON`.
    static func reason(_ error: DecodingError) -> String {
        if case .keyNotFound(let key, let context) = error {
            let path = Self.path(context.codingPath)
            return "no \"\(key.stringValue)\"" + (path.isEmpty ? "" : " at \(path)")
        }
        if case .typeMismatch(_, let context) = error {
            return Self.located(context)
        }
        if case .valueNotFound(_, let context) = error {
            return Self.located(context)
        }
        if case .dataCorrupted(let context) = error, !context.codingPath.isEmpty {
            return Self.located(context)
        }
        // Data that isn't JSON is corrupted at no path.
        return "not JSON"
    }

    /// The decoder's words, without their full stop, after the place they are
    /// about when there is one.
    static func located(_ context: DecodingError.Context) -> String {
        let path = Self.path(context.codingPath)
        let words = context.debugDescription.trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return path.isEmpty ? words : "\(path): \(words)"
    }

    /// `targets[0].kind` for a coding path, or nothing for none.
    static func path(_ keys: [any CodingKey]) -> String {
        let components = keys.map { key in
            key.intValue.map { index in
                "[\(index)]"
            } ?? "." + key.stringValue
        }
        return String(components.joined().drop { character in
            character == "."
        })
    }
}


/// A file that `--model` names holds neither format it reads.
public struct ModelFileError: Error, Equatable, Sendable {
    public init(asModel: String, asDescribe: String) {
        self.asModel = asModel
        self.asDescribe = asDescribe
    }

    /// What is wrong with the file as the tool's own model.
    public let asModel: String
    /// What is wrong with it as the output of `swift package describe`.
    public let asDescribe: String
}


extension PackageModel {
    private struct Describe: Decodable {
        struct Target: Decodable {
            let name: String
            let c99name: String?
            let type: String
            let path: String
            let sources: [String]?
            let target_dependencies: [String]?
            let product_dependencies: [String]?
        }

        /// A package it depends on: `type` is `fileSystem`, with a `path`,
        /// for one it depends on by path.
        struct Dependency: Decodable {
            let type: String
            let path: String?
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

        let path: String
        let targets: [Target]
        let products: [Product]?
        let dependencies: [Dependency]?
        // After the path and the targets, so that a file that is no
        // package model says first that it has neither.
        let name: String

        /// The normalized folders of the packages it depends on by path.
        var localDependencies: [String] {
            let dependencies = self.dependencies ?? []
            return dependencies.compactMap { dependency in
                dependency.type == "fileSystem" ? dependency.path.map(Paths.normalize) : nil
            }
        }

        /// Its targets, with the targets of the products they use, which
        /// `products` gives by the product's name.
        func targets(products: [String: [String]]) -> [PackageModel.Target] {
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
                return PackageModel.Target(
                    name: target.name,
                    moduleName: moduleName,
                    kind: PackageModel.Kind(describeType: target.type),
                    directory: directory,
                    sources: sources,
                    dependencies: (target.target_dependencies ?? []) + productTargets,
                    isInDynamicLibrary: dynamicTargets.contains(target.name)
                )
            }
        }
    }
}


extension PackageModel.Target {
    private enum CodingKeys: String, CodingKey {
        case name, moduleName, kind, directory, sources, dependencies, isInDynamicLibrary
    }

    /// Reads a target as `--model` gives it; `isInDynamicLibrary` may be
    /// left out, as models written before row 54 do.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            name: try container.decode(String.self, forKey: .name),
            moduleName: try container.decode(String.self, forKey: .moduleName),
            kind: try container.decode(PackageModel.Kind.self, forKey: .kind),
            directory: try container.decode(String.self, forKey: .directory),
            sources: try container.decode([String].self, forKey: .sources),
            dependencies: try container.decode([String].self, forKey: .dependencies),
            isInDynamicLibrary: try container.decodeIfPresent(Bool.self, forKey: .isInDynamicLibrary) ?? false
        )
    }
}


extension PackageModel.Kind {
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


// MARK: - Paths

enum Paths {
    /// `relative` joined to `base` and normalized; an absolute `relative` is
    /// only normalized.
    static func resolve(_ relative: String, against base: String) -> String {
        let joined = Self.join(base, relative)
        return Self.normalize(joined)
    }

    static func join(_ base: String, _ relative: String) -> String {
        guard !relative.hasPrefix("/") else {
            return relative
        }
        let separator = base.hasSuffix("/") ? "" : "/"
        return base + separator + relative
    }

    /// Standardises a path and resolves symlinks, so that paths from git and
    /// from SwiftPM compare equal (e.g. /tmp vs /private/tmp on macOS).
    static func normalize(_ path: String) -> String {
        // Resolves symlinks in the longest prefix that exists, and appends the
        // rest unchanged.
        // - A deleted file keeps its path this way.
        var existing = URL(fileURLWithPath: path).standardizedFileURL
        var tail: [String] = []
        while !FileManager.default.fileExists(atPath: existing.path), existing.pathComponents.count > 1 {
            tail.insert(existing.lastPathComponent, at: 0)
            existing.deleteLastPathComponent()
        }
        let resolved = tail.reduce(existing.resolvingSymlinksInPath()) { url, component in
            url.appendingPathComponent(component)
        }
        // `path` has no trailing `/`: URL drops it.
        return resolved.path
    }

    /// The absolute `path` relative to the absolute `directory`, with `..`
    /// for each level of `directory` it lies outside: `README.md` inside it,
    /// `../AR.md` beside it, and `.` for `directory` itself (row 58).
    static func relative(_ path: String, to directory: String) -> String {
        let pathComponents = URL(fileURLWithPath: path).standardizedFileURL.pathComponents
        let directoryComponents = URL(fileURLWithPath: directory).standardizedFileURL.pathComponents
        let pairs = zip(pathComponents, directoryComponents).prefix { pair in
            pair.0 == pair.1
        }
        let up = Array(repeating: "..", count: directoryComponents.count - pairs.count)
        let components = up + pathComponents.dropFirst(pairs.count)
        return components.isEmpty ? "." : components.joined(separator: "/")
    }

    /// True when `path` is `directory` or lies inside it.
    static func isInside(_ path: String, _ directory: String) -> Bool {
        let prefix = directory.hasSuffix("/") ? directory : directory + "/"
        return path == directory || path.hasPrefix(prefix)
    }
}
