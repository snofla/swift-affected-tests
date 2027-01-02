import Foundation

/// The pins of a `Package.resolved`: the version, branch or revision that
/// each package the build uses resolved to, by the package's identity (row
/// 33). Reads the versions 1 to 3 that SwiftPM writes.
public struct ResolvedPins: Equatable, Sendable {
    /// A `Package.resolved` the pins can't be read from.
    public struct Error: Swift.Error, Equatable, Sendable, CustomStringConvertible {
        public init(_ description: String) {
            self.description = description
        }

        public let description: String
    }

    /// What a change to the root's `Package.resolved` changed, as the
    /// selector takes it.
    public enum Change: Equatable, Sendable {
        /// The identities of the pins it added, removed or moved, sorted.
        case packages([String])
        /// What it changed can't be told, for `reason`, which reads after
        /// "Package.resolved changed, and": every test runs.
        case unknown(reason: String)
    }

    /// The file's JSON.
    private struct File: Decodable {
        struct Pin: Decodable {
            let identity: String?
            let repositoryURL: String?
            let state: [String: String?]
        }

        struct Object: Decodable {
            let pins: [Pin]
        }

        let version: Int
        let pins: [Pin]?
        let object: Object?
    }

    public init(states: [String: [String: String?]]) {
        self.states = states
    }

    /// The pins of a `Package.resolved`'s JSON: `pins` with each `identity`
    /// from version 2 on, and `object.pins` with each `repositoryURL` in
    /// version 1, whose identity is the URL's last name without `.git`,
    /// in lower case, as SwiftPM takes it.
    /// - Throws: `ResolvedPins.Error` for a file that isn't JSON, or one of
    ///   another version.
    public init(json: Data) throws {
        let file: File
        do {
            file = try JSONDecoder().decode(File.self, from: json)
        } catch {
            throw Error("it holds no pins that can be read")
        }
        guard (1...3).contains(file.version), let pins = file.version == 1 ? file.object?.pins : file.pins else {
            throw Error("its version \(file.version) isn't one that can be read")
        }
        let states = try pins.reduce(into: [String: [String: String?]]()) { states, pin in
            guard let identity = pin.identity ?? pin.repositoryURL.map(Self.identity(ofURL:)) else {
                throw Error("a pin in it names no package")
            }
            states[identity] = pin.state
        }
        self.init(states: states)
    }

    /// The identity SwiftPM gives the package at `url`: its last name,
    /// without `.git`, in lower case.
    static func identity(ofURL url: String) -> String {
        let trimmed = url.hasSuffix("/") ? String(url.dropLast()) : url
        let name = trimmed.lastIndex(of: "/").map { slash in
            String(trimmed[trimmed.index(after: slash)...])
        } ?? trimmed
        let bare = name.hasSuffix(".git") ? String(name.dropLast(4)) : name
        return bare.lowercased()
    }

    /// The identities of the pins that `other` adds, removes or moves,
    /// sorted.
    public func changedPackages(to other: ResolvedPins) -> [String] {
        let identities = Set(self.states.keys).union(other.states.keys)
        return identities.filter { identity in
            self.states[identity] != other.states[identity]
        }.sorted()
    }

    /// The pins of a file that holds no pins, or doesn't exist.
    public static let none = Self(states: [:])

    /// Each pin's state, by the package's identity: its `revision`, and its
    /// `version` or `branch`.
    public let states: [String: [String: String?]]
}
