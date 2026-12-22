import Foundation

/// The tests that paths affect beyond what the package's targets show, as a
/// package declares them in `.affected-tests.json` at its root (row 53):
///
/// ```json
/// {
///   "entries": [
///     { "paths": ["../golden/**"], "testFiles": ["Tests/KitTests/OutputTests.swift"] },
///     { "paths": ["Sources/analyze"], "testTargets": ["Drawing*Tests"] }
///   ]
/// }
/// ```
///
/// A path is a pattern relative to the package's root, and may lead out of
/// the package with `..`, but never out of the git repository that holds it,
/// or out of the package when it is in none. A test file is a pattern too,
/// which stays inside the package, and a test target's name is one, with
/// `*` and `?`.
public struct TestMap: Equatable, Sendable {
    /// One entry of the map: the paths it covers, and the tests a change to
    /// one of them selects.
    public struct Entry: Equatable, Sendable {
        public init(patterns: [PathPattern], tests: [Test]) {
            self.patterns = patterns
            self.tests = tests
        }

        /// True when one of the entry's patterns matches `path`.
        public func matches(_ path: String) -> Bool {
            self.pattern(matching: path) != nil
        }

        /// The entry's first pattern that matches `path`, or nil when none
        /// does.
        public func pattern(matching path: String) -> PathPattern? {
            self.patterns.first { pattern in
                pattern.matches(path)
            }
        }

        public let patterns: [PathPattern]
        public let tests: [Test]
    }

    /// An entry that matches a path, and its pattern that does.
    public struct Match: Equatable, Sendable {
        public init(entry: Entry, pattern: PathPattern) {
            self.entry = entry
            self.pattern = pattern
        }

        public let entry: Entry
        public let pattern: PathPattern
    }

    /// Tests an entry selects: a whole test target, or one test file in it.
    public struct Test: Equatable, Sendable {
        public init(target: String, file: String?) {
            self.target = target
            self.file = file
        }

        /// The name of the test target.
        public let target: String
        /// The test file's absolute path, or nil for the whole target.
        public let file: String?
    }

    public init(entries: [Entry]) {
        self.entries = entries
    }

    /// The map in `json`, its paths relative to `model`'s root.
    /// - Parameter boundary: the directory no path may lead out of, such as
    ///   the git repository's top level.
    /// - Throws: `TestMapError` when the JSON isn't a map, a path leads out
    ///   of `boundary`, or a test pattern matches no test target or test file.
    public init(json: Data, model: PackageModel, boundary: String) throws {
        let file: File
        do {
            file = try JSONDecoder().decode(File.self, from: json)
        } catch {
            throw TestMapError("it isn't a map of paths to tests: \(error)")
        }
        let context = Context(model: model.normalized(), boundary: Paths.normalize(boundary))
        self.entries = try file.entries.enumerated().map { index, entry in
            try context.entry(entry, number: index + 1)
        }
    }

    /// The map in the package's `.affected-tests.json`, or an empty map when
    /// the package has none.
    public static func load(for model: PackageModel, boundary: String) throws -> TestMap {
        let path = Paths.join(model.root, Self.fileName)
        guard let data = FileManager.default.contents(atPath: path) else {
            return Self.empty
        }
        return try TestMap(json: data, model: model, boundary: boundary)
    }

    /// The entries whose patterns match `path`, an absolute, normalized path,
    /// each with its first pattern that does.
    public func matches(of path: String) -> [Match] {
        self.entries.compactMap { entry in
            entry.pattern(matching: path).map { pattern in
                Match(entry: entry, pattern: pattern)
            }
        }
    }

    /// True when an entry's patterns match `path`, an absolute path.
    public func covers(_ path: String) -> Bool {
        !self.matches(of: Paths.normalize(path)).isEmpty
    }

    /// The name of the file a package declares its map in.
    public static let fileName = ".affected-tests.json"

    /// A map with no entries, which selects nothing.
    public static let empty = TestMap(entries: [])

    public let entries: [Entry]
}


/// A pattern of paths, relative to a package's root, as `.gitignore`
/// writes them: `*` matches any characters within one name, `?` one
/// character, and `**` any number of names. A pattern matches a path that it
/// spells out, and everything inside it: `Sources/analyze` matches
/// `Sources/analyze/main.swift`.
public struct PathPattern: Equatable, Sendable {
    /// The pattern `text`, relative to `root`.
    /// - Throws: `TestMapError` when `text` is empty or absolute, leads out
    ///   of `boundary`, or holds `.` or `..` after a wildcard, which leaves
    ///   where it leads unknown.
    public init(_ text: String, root: String, boundary: String) throws {
        guard !text.isEmpty, !text.hasPrefix("/") else {
            throw TestMapError("the path \"\(text)\" isn't relative to the package")
        }
        let names = text.split(separator: "/").map(String.init)
        let literal = names.prefix { name in
            !Self.isWildcard(name)
        }
        let rest = names.dropFirst(literal.count)
        guard !rest.contains(where: Self.isDotName) else {
            throw TestMapError("the path \"\(text)\" holds . or .. after a wildcard")
        }
        let base = Self.standardized(Paths.join(root, literal.joined(separator: "/")))
        let limit = Paths.normalize(boundary)
        guard Paths.isInside(base, limit) else {
            throw TestMapError("the path \"\(text)\" leads out of \(limit)")
        }
        self.text = text
        self.names = Self.names(of: base) + rest
    }

    /// True when the pattern matches `path`, an absolute, normalized path, or
    /// a directory that holds it.
    public func matches(_ path: String) -> Bool {
        Self.matches(ArraySlice(self.names), ArraySlice(Self.names(of: path)))
    }

    /// The pattern as written.
    public let text: String
    /// The names of the absolute pattern, its literal part normalized.
    let names: [String]
}


/// Why a `.affected-tests.json` can't be read, as `error: <message>` reports
/// it.
public struct TestMapError: Error, Equatable, CustomStringConvertible {
    init(_ reason: String) {
        self.reason = reason
    }

    public var description: String {
        "\(TestMap.fileName): \(self.reason)"
    }

    let reason: String
}


extension TestMap {
    /// The map as its file spells it.
    struct File: Decodable {
        let entries: [FileEntry]
    }

    /// An entry as the file spells it.
    struct FileEntry: Decodable {
        let paths: [String]
        let testTargets: [String]?
        let testFiles: [String]?
    }

    /// What an entry of the file is read against.
    struct Context {
        init(model: PackageModel, boundary: String) {
            self.model = model
            self.boundary = boundary
        }

        /// The entry that `entry` spells, the `number`th of the file.
        func entry(_ entry: FileEntry, number: Int) throws -> Entry {
            let targets = entry.testTargets ?? []
            let files = entry.testFiles ?? []
            guard !entry.paths.isEmpty, !targets.isEmpty || !files.isEmpty else {
                throw TestMapError("entry \(number) needs paths, and testTargets or testFiles")
            }
            let patterns = try entry.paths.map { path in
                try PathPattern(path, root: self.model.root, boundary: self.boundary)
            }
            let wholeTargets = try targets.flatMap(self.testTargets(matching:))
            let testFiles = try files.flatMap(self.testFiles(matching:))
            let tests = (wholeTargets + testFiles).reduce(into: [Test]()) { tests, test in
                if !tests.contains(test) {
                    tests.append(test)
                }
            }
            return Entry(patterns: patterns, tests: tests)
        }

        /// The whole test targets whose names `pattern` matches, where `*`
        /// matches any characters and `?` one.
        func testTargets(matching pattern: String) throws -> [Test] {
            let targets = self.model.targets.filter { target in
                target.kind == .test && PathPattern.matches(name: target.name, ArraySlice(pattern))
            }
            guard !targets.isEmpty else {
                throw TestMapError("\"\(pattern)\" matches no test target")
            }
            return targets.map { target in
                Test(target: target.name, file: nil)
            }
        }

        /// The Swift sources of test targets that `pattern`, a path pattern
        /// relative to the package that stays inside it, matches.
        func testFiles(matching pattern: String) throws -> [Test] {
            let pathPattern = try PathPattern(pattern, root: self.model.root, boundary: self.model.root)
            let testTargets = self.model.targets.filter { target in
                target.kind == .test
            }
            let tests = testTargets.flatMap { target in
                self.testFiles(of: target, matching: pathPattern)
            }
            guard !tests.isEmpty else {
                throw TestMapError("\"\(pattern)\" matches no Swift file of a test target")
            }
            return tests
        }

        /// The Swift sources of `target` that `pattern` matches.
        func testFiles(of target: PackageModel.Target, matching pattern: PathPattern) -> [Test] {
            let files = target.sources.filter { file in
                file.hasSuffix(".swift") && pattern.matches(file)
            }
            return files.map { file in
                Test(target: target.name, file: file)
            }
        }

        let model: PackageModel
        let boundary: String
    }
}


extension PathPattern {
    /// True when `name` holds a wildcard.
    static func isWildcard(_ name: String) -> Bool {
        name.contains("*") || name.contains("?")
    }

    /// True for `.` and `..`.
    static func isDotName(_ name: String) -> Bool {
        name == "." || name == ".."
    }

    /// `path` with `.` and `..` resolved, and its symlinks as
    /// `Paths.normalize(_:)` resolves them.
    static func standardized(_ path: String) -> String {
        let lexical = URL(fileURLWithPath: path).standardizedFileURL.path
        return Paths.normalize(lexical)
    }

    /// The names an absolute path is made of.
    static func names(of path: String) -> [String] {
        path.split(separator: "/").map(String.init)
    }

    /// True when `pattern` matches the start of `path`: all of it, or the
    /// directory names it begins with.
    static func matches(_ pattern: ArraySlice<String>, _ path: ArraySlice<String>) -> Bool {
        switch (pattern.first, path.first) {
        case (nil, _):
            true
        case ("**"?, nil):
            Self.matches(pattern.dropFirst(), path)
        case ("**"?, _?):
            Self.matches(pattern.dropFirst(), path) || Self.matches(pattern, path.dropFirst())
        case (_?, nil):
            false
        case (let first?, let name?):
            Self.matches(name: name, ArraySlice(first)) && Self.matches(pattern.dropFirst(), path.dropFirst())
        }
    }

    /// True when `pattern`, one name of a pattern, matches all of `name`.
    static func matches(name: String, _ pattern: ArraySlice<Character>) -> Bool {
        Self.matches(ArraySlice(name), pattern)
    }

    /// True when `pattern` matches all of `characters`.
    static func matches(_ characters: ArraySlice<Character>, _ pattern: ArraySlice<Character>) -> Bool {
        switch (pattern.first, characters.first) {
        case (nil, _):
            characters.isEmpty
        case ("*"?, _):
            Self.matches(characters, pattern.dropFirst())
                || (!characters.isEmpty && Self.matches(characters.dropFirst(), pattern))
        case (_?, nil):
            false
        case ("?"?, _?):
            Self.matches(characters.dropFirst(), pattern.dropFirst())
        case (let expected?, let character?):
            expected == character && Self.matches(characters.dropFirst(), pattern.dropFirst())
        }
    }
}
