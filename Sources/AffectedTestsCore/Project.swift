import Foundation

/// A project, as test selection sees it: units, each a set of targets with
/// a description of its own, which depend on each other (row 88).
///
/// - `Model`: the units of a project, and the one whose tests are selected.
/// - `Unit`: a set of targets with its own description, of a `Unit.Kind`.
/// - `Reader`: reads a project from its root's folder, one reader for each
///   kind of root: `SwiftPackageReader` for a Swift package.
public enum Project {
    /// The units of a project. The root is the unit whose tests are
    /// selected; the others are those it depends on, directly or through
    /// another unit: their targets join the graph that a change is followed
    /// through, and their tests are not run.
    public struct Model: Equatable, Sendable {
        public init(root: Unit, units: [Unit] = []) {
            self.root = root
            self.units = units
        }

        /// A project of one package, with nothing it depends on.
        public init(package: PackageModel) {
            self.init(root: Unit(package: package))
        }

        /// The target named `name`, in any unit.
        public func target(named name: String) -> PackageModel.Target? {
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
            Model(root: self.root.normalized(), units: self.units.map { $0.normalized() })
        }

        /// The unit whose tests are selected.
        public let root: Unit
        /// The units the root depends on, directly or not, each once.
        public let units: [Unit]

        /// The root, as the package model that the map and the command read.
        public var package: PackageModel {
            PackageModel(root: self.root.directory, targets: self.root.targets)
        }

        /// The targets of the root, then those of the other units.
        public var allTargets: [PackageModel.Target] {
            self.root.targets + self.units.flatMap(\.targets)
        }
    }


    /// A part of a project with its own description and its own targets.
    public struct Unit: Codable, Equatable, Sendable {
        /// What describes a unit, and so how its files are told apart.
        public enum Kind: String, Codable, Sendable {
            /// A Swift package, described by its `Package.swift`.
            case package
        }

        public init(kind: Kind = .package, name: String, directory: String, targets: [PackageModel.Target]) {
            self.kind = kind
            self.name = name
            self.directory = directory
            self.targets = targets
        }

        /// The package as a unit, named for its folder.
        public init(package: PackageModel) {
            let name = URL(fileURLWithPath: package.root).lastPathComponent
            self.init(name: name, directory: package.root, targets: package.targets)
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
                targets: self.targets.map(\.normalized)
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
        public let targets: [PackageModel.Target]
    }


    /// Reads the project whose root unit is in a folder. Each kind of unit
    /// has a reader of its own.
    public protocol Reader: Sendable {
        func project(at path: String) throws -> Model
    }


    /// Reads a Swift package and the packages it depends on with
    /// `.package(path:)`, directly or not, with `swift package describe
    /// --type json` in each one's folder, which reads only its manifest:
    /// 0.3 s each, offline, writing nothing (measured in row 88).
    public struct SwiftPackageReader: Reader {
        /// - Parameter describe: what `swift package describe --type json`
        ///   writes for a package's folder; SwiftPM's own when nil.
        public init(describe: (@Sendable (String) throws -> Data)? = nil) {
            self.describe = describe ?? PackageModel.describeOutput(at:)
        }

        /// The package at `path` as the root, and each local package it
        /// depends on as a unit, in the order they are found.
        /// - A dependency on a product of a local package is one on the
        ///   product's targets. The product is looked up by its name, which
        ///   is all that `describe` gives: when two local packages have a
        ///   product of that name, a target depends on the targets of both.
        public func project(at path: String) throws -> Model {
            let root = try PackageModel.Describe(self.describe(path))
            var seen = Set([Paths.normalize(root.path)])
            var queue = root.localDependencies
            var locals = [PackageModel.Describe]()
            while !queue.isEmpty {
                let directory = queue.removeFirst()
                guard seen.insert(directory).inserted else {
                    continue
                }
                let local = try PackageModel.Describe(self.describe(directory))
                locals.append(local)
                queue += local.localDependencies
            }
            let products = locals.flatMap { local in
                local.products ?? []
            }
            let productTargets = Dictionary(grouping: products, by: \.name).mapValues { products in
                products.flatMap(\.targets)
            }
            let units = locals.map { local in
                let targets = local.targets(products: productTargets).filter { target in
                    target.kind != .test
                }
                return Unit(name: local.name, directory: Paths.normalize(local.path), targets: targets)
            }
            let package = PackageModel(root: Paths.normalize(root.path), targets: root.targets(products: productTargets))
            return Model(root: Unit(package: package), units: units)
        }

        let describe: @Sendable (String) throws -> Data
    }
}


// MARK: - The model file

extension Project.Model: Codable {
    private enum CodingKeys: String, CodingKey {
        case root, targets, units
    }

    /// Reads a project as `--model` gives it: the root package's model, as
    /// `PackageModel` writes it, and the other units beside it, which a
    /// model written before row 88 leaves out.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let package = PackageModel(
            root: try container.decode(String.self, forKey: .root),
            targets: try container.decode([PackageModel.Target].self, forKey: .targets)
        )
        let units = try container.decodeIfPresent([Project.Unit].self, forKey: .units) ?? []
        self.init(root: Project.Unit(package: package), units: units)
    }

    /// The project in a file that `--model` names: the tool's own model, as
    /// the plugin writes it, or the output of `swift package describe --type
    /// json`, which gives the package alone (row 59).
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
            let describe = PackageModel.json(inDescribeOutput: String(decoding: data, as: UTF8.self))
            self.init(package: try PackageModel(describeJSON: describe))
        } catch let error as DecodingError {
            throw ModelFileError(asModel: PackageModel.reason(asModel), asDescribe: PackageModel.reason(error))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(self.root.directory, forKey: .root)
        try container.encode(self.root.targets, forKey: .targets)
        try container.encode(self.units, forKey: .units)
    }
}
