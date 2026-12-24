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
        /// Names of targets in this package that this target depends on.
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

    public init(root: String, targets: [Target]) {
        self.root = root
        self.targets = targets
    }

    /// The same model with every path standardised and symlinks resolved.
    public func normalized() -> PackageModel {
        let targets = self.targets.map { target in
            let directory = Paths.normalize(target.directory)
            let sources = target.sources.map(Paths.normalize)
            return Target(
                name: target.name,
                moduleName: target.moduleName,
                kind: target.kind,
                directory: directory,
                sources: sources,
                dependencies: target.dependencies,
                isInDynamicLibrary: target.isInDynamicLibrary
            )
        }
        let root = Paths.normalize(self.root)
        return PackageModel(root: root, targets: targets)
    }

    public func target(named name: String) -> Target? {
        self.targets.first { target in
            target.name == name
        }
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
}


// MARK: - `swift package describe --type json`

extension PackageModel {
    /// Builds a model from the output of `swift package describe --type json`.
    public init(describeJSON data: Data) throws {
        let describe = try JSONDecoder().decode(Describe.self, from: data)
        let root = Paths.normalize(describe.path)
        let dynamicLibraries = (describe.products ?? []).filter(\.isDynamicLibrary)
        let dynamicTargets = Set(dynamicLibraries.flatMap(\.targets))
        self.root = root
        self.targets = describe.targets.map { target in
            let directory = Paths.resolve(target.path, against: root)
            let moduleName = target.c99name ?? target.name.replacingOccurrences(of: "-", with: "_")
            let sourcePaths = target.sources ?? []
            let sources = sourcePaths.map { source in
                Paths.resolve(source, against: directory)
            }
            return Target(
                name: target.name,
                moduleName: moduleName,
                kind: Kind(describeType: target.type),
                directory: directory,
                sources: sources,
                dependencies: target.target_dependencies ?? [],
                isInDynamicLibrary: dynamicTargets.contains(target.name)
            )
        }
    }
}


extension PackageModel {
    /// The model in a file that `--model` names: the tool's own model, as the
    /// plugin writes it, or the output of `swift package describe --type
    /// json`. Nil when it is neither (row 59).
    public init?(modelFile data: Data) {
        if let model = try? JSONDecoder().decode(Self.self, from: data) {
            self = model
        } else if let model = try? Self(describeJSON: Self.json(inDescribeOutput: String(decoding: data, as: UTF8.self))) {
            self = model
        } else {
            return nil
        }
    }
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
        }

        /// A product: its `type` is `{"library": ["dynamic"]}` for a
        /// dynamic library, `{"executable": null}` for an executable.
        struct Product: Decodable {
            var isDynamicLibrary: Bool {
                let library = self.type["library"] ?? nil
                return library?.contains("dynamic") ?? false
            }

            let targets: [String]
            let type: [String: [String]?]
        }

        let path: String
        let targets: [Target]
        let products: [Product]?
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
