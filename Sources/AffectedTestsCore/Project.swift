import Foundation

/// A project, as test selection sees it: units, each a set of targets with
/// a description of its own, which depend on each other (row 88).
///
/// - `Model`: the units of a project, and the one whose tests are selected.
/// - `Unit`: a set of targets with its own description, of a `Unit.Kind`.
/// - `Target`: a target of a unit, of a `Target.Kind`.
/// - `Ambiguity`: a dependency whose target can't be told for sure.
/// - `Reader`: reads a project from its root's folder, one reader for each
///   kind of root: `SwiftPackageReader` for a Swift package.
/// - `ModelFileError`: a file that `--model` names holds no project.
public enum Project {
    /// The units of a project. The root is the unit whose tests are
    /// selected; the others are those it depends on, directly or through
    /// another unit: their targets join the graph that a change is followed
    /// through, and their tests are not run.
    public struct Model: Equatable, Sendable {
        /// - Parameters:
        ///   - ambiguities: the dependencies the reader couldn't tell for
        ///     sure.
        ///   - pluginsUnlisted: true when the model lists neither the
        ///     package's plugins nor which targets use them.
        public init(root: Unit, units: [Unit] = [], ambiguities: [Ambiguity] = [], pluginsUnlisted: Bool = false) {
            self.root = root
            self.units = units
            self.ambiguities = ambiguities
            self.pluginsUnlisted = pluginsUnlisted
        }

        /// The target named `name`, in any unit.
        public func target(named name: String) -> Target? {
            self.allTargets.first { target in
                target.name == name
            }
        }

        /// The unit other than the root whose folder holds `path`: the
        /// deepest, when one unit's folder is inside another's.
        public func unit(containing path: String) -> Unit? {
            let containing = self.units.filter { unit in
                Paths.isInside(path, unit.directory)
            }
            return containing.max { $0.directory.count < $1.directory.count }
        }

        /// The same project with every path standardised and symlinks
        /// resolved.
        public func normalized() -> Model {
            Model(
                root: self.root.normalized(),
                units: self.units.map { $0.normalized() },
                ambiguities: self.ambiguities,
                pluginsUnlisted: self.pluginsUnlisted
            )
        }

        /// The unit whose tests are selected.
        public let root: Unit
        /// The units the root depends on, directly or not, each once.
        public let units: [Unit]
        /// The dependencies the reader couldn't tell for sure, such as one on
        /// a product name that two local packages have.
        public let ambiguities: [Ambiguity]
        /// True when the model lists neither the package's plugins nor which
        /// targets use them, as the plugin's doesn't: SwiftPM's context shows
        /// neither (row 32). A change that may be a build-tool plugin's, or
        /// its tool's, then reaches every target.
        public let pluginsUnlisted: Bool

        /// The targets of the root, then those of the other units.
        public var allTargets: [Target] {
            self.root.targets + self.units.flatMap(\.targets)
        }

        /// Every dependency of the project that can't be told for sure: those
        /// its reader found, and one on a target name that two units have,
        /// which module aliases allow. A change that reaches one runs every
        /// test that depends on it, which the Maintainer prefers to a guess
        /// (row 88).
        public var allAmbiguities: [Ambiguity] {
            let units = [self.root] + self.units
            let owners = units.flatMap { unit in
                unit.targets.map { target in
                    (name: target.name, directory: unit.directory)
                }
            }
            let shared = Dictionary(grouping: owners, by: \.name).filter { _, owners in
                owners.count > 1
            }
            let sharedNames = shared.keys.sorted().compactMap { name in
                shared[name].map { owners in
                    let folders = owners.map { owner in
                        Paths.relative(owner.directory, to: self.root.directory)
                    }
                    let reason = "the target name \(name) is in more than one unit (\(folders.joined(separator: ", "))), so which one a dependency names is unknown"
                    return Ambiguity(target: name, candidates: [name], reason: reason)
                }
            }
            return self.ambiguities + sharedNames
        }
    }


    /// A part of a project with its own description and its own targets.
    public struct Unit: Equatable, Sendable {
        /// What describes a unit, and so how its files are told apart.
        public enum Kind: String, Codable, Sendable {
            /// A Swift package, described by its `Package.swift`.
            case package
        }

        /// A product of the unit, which something outside it can use: an
        /// app's project links a library, a build runs an executable (row
        /// 98).
        public struct Product: Codable, Equatable, Sendable {
            public init(name: String, targets: [String]) {
                self.name = name
                self.targets = targets
            }

            public let name: String
            /// The names of the unit's targets that make it up.
            public let targets: [String]
        }

        /// - Parameters:
        ///   - name: the unit's name; its folder's when nil.
        ///   - products: its products, in the order its description lists
        ///     them.
        public init(kind: Kind = .package, name: String? = nil, directory: String, targets: [Target], products: [Product] = []) {
            self.kind = kind
            self.name = name ?? URL(fileURLWithPath: directory).lastPathComponent
            self.directory = directory
            self.targets = targets
            self.products = products
        }

        /// The target named `name`, in this unit.
        public func target(named name: String) -> Target? {
            self.targets.first { target in
                target.name == name
            }
        }

        /// True when `path` is the unit's folder or lies inside it, once both
        /// are normalized.
        public func contains(_ path: String) -> Bool {
            Paths.isInside(Paths.normalize(path), Paths.normalize(self.directory))
        }

        /// True for a file that describes the unit, whose change can change
        /// any of its targets: a package's `Package.swift`, or a versioned
        /// manifest such as `Package@swift-6.0.swift`.
        public func isDescription(_ file: String) -> Bool {
            switch self.kind {
            case .package:
                Self.isManifest(Paths.relative(file, to: self.directory))
            }
        }

        /// True for the unit's file of resolved versions, whose pins a change
        /// may move: a package's `Package.resolved` (row 33).
        public func isResolvedFile(_ file: String) -> Bool {
            switch self.kind {
            case .package:
                Paths.normalize(file) == Paths.resolve("Package.resolved", against: Paths.normalize(self.directory))
            }
        }

        /// True for a file that a build of the unit writes: a package's, in
        /// `.build/` or `.swiftpm/`.
        public func isBuildOutput(_ file: String) -> Bool {
            switch self.kind {
            case .package:
                [".build", ".swiftpm"].contains { directory in
                    Paths.isInside(file, Paths.join(self.directory, directory))
                }
            }
        }

        /// The same unit with every path standardised and symlinks resolved.
        public func normalized() -> Unit {
            Unit(
                kind: self.kind,
                name: self.name,
                directory: Paths.normalize(self.directory),
                targets: self.targets.map { $0.normalized() },
                products: self.products
            )
        }

        /// True for `Package.swift` or a versioned manifest, as a path
        /// relative to the package's folder.
        static func isManifest(_ relative: String) -> Bool {
            relative == "Package.swift"
                || (relative.hasPrefix("Package@swift-") && relative.hasSuffix(".swift") && !relative.contains("/"))
        }

        public let kind: Kind
        public let name: String
        /// Absolute path of the folder that holds its description.
        public let directory: String
        /// Its targets; a unit other than the root has no test targets,
        /// which a build of the root doesn't run.
        public let targets: [Target]
        /// Its products, in the order its description lists them; a model
        /// written before row 98 has none.
        public let products: [Product]
    }


    /// A dependency whose target can't be told for sure: `target` depends on
    /// one of `candidates`, or on several, and the graph follows all of them.
    /// A change that reaches a candidate runs every test that depends on
    /// `target`, whole (row 88).
    public struct Ambiguity: Equatable, Sendable {
        public init(target: String, candidates: [String], reason: String) {
            self.target = target
            self.candidates = candidates
            self.reason = reason
        }

        /// The target whose dependency is ambiguous.
        public let target: String
        /// The targets it may depend on.
        public let candidates: [String]
        /// Why, as the warning and the explanation say it.
        public let reason: String
    }


    /// A target of a unit: a module, its files, and what it depends on.
    public struct Target: Codable, Equatable, Sendable {
        public enum Kind: String, Codable, Sendable {
            case library, executable, test, macro, plugin, snippet, other
        }

        /// A product that the target uses of a package other than a local
        /// one, or a plugin, which `describe` lists among the products
        /// (row 33).
        public struct PackageProduct: Codable, Equatable, Sendable {
            public init(name: String, package: String?, reaches: [String]? = nil) {
                self.name = name
                self.package = package
                self.reaches = reaches
            }

            /// The product's name.
            public let name: String
            /// The identity of its package, as `Package.resolved` names the
            /// package's pin; nil where the model doesn't say.
            public let package: String?
            /// The identities of the packages that its package depends on,
            /// directly or not, as the plugin's context gives them; nil where
            /// the model doesn't say.
            public let reaches: [String]?
        }

        private enum CodingKeys: String, CodingKey {
            case name, moduleName, kind, directory, sources, dependencies, isInDynamicLibrary, packageProducts
        }

        public init(
            name: String,
            moduleName: String,
            kind: Kind,
            directory: String,
            sources: [String],
            dependencies: [String],
            isInDynamicLibrary: Bool = false,
            packageProducts: [PackageProduct] = []
        ) {
            self.name = name
            self.moduleName = moduleName
            self.kind = kind
            self.directory = directory
            self.sources = sources
            self.dependencies = dependencies
            self.isInDynamicLibrary = isInDynamicLibrary
            self.packageProducts = packageProducts
        }

        /// Reads a target as `--model` gives it; `isInDynamicLibrary` may be
        /// left out, as models written before row 54 do, and
        /// `packageProducts`, as those written before row 33 do.
        public init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            self.init(
                name: try container.decode(String.self, forKey: .name),
                moduleName: try container.decode(String.self, forKey: .moduleName),
                kind: try container.decode(Kind.self, forKey: .kind),
                directory: try container.decode(String.self, forKey: .directory),
                sources: try container.decode([String].self, forKey: .sources),
                dependencies: try container.decode([String].self, forKey: .dependencies),
                isInDynamicLibrary: try container.decodeIfPresent(Bool.self, forKey: .isInDynamicLibrary) ?? false,
                packageProducts: try container.decodeIfPresent([PackageProduct].self, forKey: .packageProducts) ?? []
            )
        }

        /// Writes the target as `--model` reads it, with `packageProducts`
        /// only when there are any.
        public func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(self.name, forKey: .name)
            try container.encode(self.moduleName, forKey: .moduleName)
            try container.encode(self.kind, forKey: .kind)
            try container.encode(self.directory, forKey: .directory)
            try container.encode(self.sources, forKey: .sources)
            try container.encode(self.dependencies, forKey: .dependencies)
            try container.encode(self.isInDynamicLibrary, forKey: .isInDynamicLibrary)
            if !self.packageProducts.isEmpty {
                try container.encode(self.packageProducts, forKey: .packageProducts)
            }
        }

        /// The same target with `dependencies` in place of its own.
        public func with(dependencies: [String]) -> Target {
            Target(
                name: self.name,
                moduleName: self.moduleName,
                kind: self.kind,
                directory: self.directory,
                sources: self.sources,
                dependencies: dependencies,
                isInDynamicLibrary: self.isInDynamicLibrary,
                packageProducts: self.packageProducts
            )
        }

        /// The same target with `packageProducts` in place of its own.
        public func with(packageProducts: [PackageProduct]) -> Target {
            Target(
                name: self.name,
                moduleName: self.moduleName,
                kind: self.kind,
                directory: self.directory,
                sources: self.sources,
                dependencies: self.dependencies,
                isInDynamicLibrary: self.isInDynamicLibrary,
                packageProducts: packageProducts
            )
        }

        /// The same target with its directory and sources standardised, and
        /// symlinks resolved.
        public func normalized() -> Target {
            Target(
                name: self.name,
                moduleName: self.moduleName,
                kind: self.kind,
                directory: Paths.normalize(self.directory),
                sources: self.sources.map(Paths.normalize),
                dependencies: self.dependencies,
                isInDynamicLibrary: self.isInDynamicLibrary,
                packageProducts: self.packageProducts
            )
        }

        /// Target name as written in its unit's description.
        public let name: String
        /// Module name (c99name), as used in `import` and in test identifiers.
        public let moduleName: String
        public let kind: Kind
        /// Absolute path of the target directory.
        public let directory: String
        /// Absolute paths of the target's source files.
        public let sources: [String]
        /// Names of the targets this target depends on: in its own unit, and
        /// the targets of the products it uses from another unit (row 88).
        /// SwiftPM requires a target's name to be unique among the packages
        /// of a build, so a name tells the target.
        public let dependencies: [String]
        /// True when a dynamic library product of the package holds the
        /// target, which a test may load from the build folder.
        public let isInDynamicLibrary: Bool
        /// The products it uses of packages other than local ones, which a
        /// changed pin in `Package.resolved` reaches (row 33).
        public let packageProducts: [PackageProduct]

        /// True when a test can run the target's code as a program of its
        /// own, without importing it: an executable target, or one in a
        /// dynamic library (row 54).
        public var runsOnItsOwn: Bool {
            self.kind == .executable || self.isInDynamicLibrary
        }
    }


    /// Reads the project whose root unit is in a folder. Each kind of unit
    /// has a reader of its own.
    public protocol Reader: Sendable {
        func project(at path: String) throws -> Model
    }


    /// A file that `--model` names holds neither format it reads.
    public struct ModelFileError: Error, Equatable, Sendable {
        public init(asModel: String, asDescribe: String) {
            self.asModel = asModel
            self.asDescribe = asDescribe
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

        /// What is wrong with the file as the tool's own model.
        public let asModel: String
        /// What is wrong with it as the output of `swift package describe`.
        public let asDescribe: String
    }
}


// MARK: - The model file

extension Project.Unit: Codable {
    private enum CodingKeys: String, CodingKey {
        case kind, name, directory, targets, products
    }

    /// Reads a unit as the model file gives it, with `products`, which a
    /// model written before row 98 leaves out.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            kind: try container.decode(Kind.self, forKey: .kind),
            name: try container.decode(String.self, forKey: .name),
            directory: try container.decode(String.self, forKey: .directory),
            targets: try container.decode([Project.Target].self, forKey: .targets),
            products: try container.decodeIfPresent([Product].self, forKey: .products) ?? []
        )
    }

    /// Writes the unit as the model file holds it, with `products` only
    /// when it has any.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(self.kind, forKey: .kind)
        try container.encode(self.name, forKey: .name)
        try container.encode(self.directory, forKey: .directory)
        try container.encode(self.targets, forKey: .targets)
        if !self.products.isEmpty {
            try container.encode(self.products, forKey: .products)
        }
    }
}


extension Project.Model: Codable {
    private enum CodingKeys: String, CodingKey {
        case root, targets, products, units, pluginsUnlisted
    }

    /// Reads a project as `--model` gives it: the root unit's folder,
    /// targets and products, and the other units beside them, which a model
    /// written before row 88 leaves out, as one written before row 98 leaves
    /// out the products. The file holds no ambiguities: the plugin, which
    /// writes it, knows which package each product comes from.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let root = Project.Unit(
            directory: try container.decode(String.self, forKey: .root),
            targets: try container.decode([Project.Target].self, forKey: .targets),
            products: try container.decodeIfPresent([Project.Unit.Product].self, forKey: .products) ?? []
        )
        let units = try container.decodeIfPresent([Project.Unit].self, forKey: .units) ?? []
        let unlisted = try container.decodeIfPresent(Bool.self, forKey: .pluginsUnlisted) ?? false
        self.init(root: root, units: units, pluginsUnlisted: unlisted)
    }

    /// The project in a file that `--model` names: the tool's own model, as
    /// the plugin writes it, or the output of `swift package describe --type
    /// json`, which gives the package alone (row 59).
    /// - Throws: `Project.ModelFileError`, which says what each format found
    ///   wrong, when the file is neither.
    public init(modelFile data: Data) throws {
        let asModel: DecodingError
        do {
            self = try JSONDecoder().decode(Self.self, from: data)
            return
        } catch let error as DecodingError {
            asModel = error
        }
        do {
            let describe = Project.SwiftPackageReader.json(inDescribeOutput: String(decoding: data, as: UTF8.self))
            self.init(root: try Project.SwiftPackageReader.unit(describeJSON: describe))
        } catch let error as DecodingError {
            throw Project.ModelFileError(
                asModel: Project.ModelFileError.reason(asModel),
                asDescribe: Project.ModelFileError.reason(error)
            )
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(self.root.directory, forKey: .root)
        try container.encode(self.root.targets, forKey: .targets)
        if !self.root.products.isEmpty {
            try container.encode(self.root.products, forKey: .products)
        }
        try container.encode(self.units, forKey: .units)
        if self.pluginsUnlisted {
            try container.encode(true, forKey: .pluginsUnlisted)
        }
    }
}
