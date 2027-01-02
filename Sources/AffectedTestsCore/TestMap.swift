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
///
/// `xcTestCases`, beside `entries`, names the classes that are XCTest test
/// cases beyond what a file shows, as `XCTestCases` reads them (row 71):
/// `"xcTestCases": ["BaseTestCase", "*Tests"]`. `unaffectedPaths` names
/// files that no target owns and that affect no tests, such as a README,
/// in paths as an entry writes them (row 76): `"unaffectedPaths":
/// ["*.md", ".github"]`. `alwaysRunTags` and `neverSkipTags` name Swift
/// Testing tags, as `.tags(...)` writes them without the leading dot (row
/// 38): `"alwaysRunTags": ["smoke"]`. The tests an always-run tag marks
/// join every selection that runs something; those a never-skip tag marks
/// also run when nothing else is selected.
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

    /// Tests an entry selects: a whole test target, one test file in it, or
    /// one suite or test that it declares (row 66).
    public struct Test: Equatable, Sendable {
        public init(target: String, file: String?, name: String? = nil) {
            self.target = target
            self.file = file
            self.name = name
        }

        /// The name of the test target.
        public let target: String
        /// The test file's absolute path, or nil for the whole target or a
        /// named test.
        public let file: String?
        /// The suite's or the test's name within the target's module, as
        /// `swift test list` names it, such as `OutputTests/hardCase()`, or
        /// nil for the whole target or a test file.
        public let name: String?
    }

    public init(
        entries: [Entry],
        xcTestCases: XCTestCases = .none,
        unaffectedPaths: [PathPattern] = [],
        alwaysRunTags: [String] = [],
        neverSkipTags: [String] = []
    ) {
        self.entries = entries
        self.xcTestCases = xcTestCases
        self.unaffectedPaths = unaffectedPaths
        self.alwaysRunTags = alwaysRunTags
        self.neverSkipTags = neverSkipTags
    }

    /// The map in `json`, its paths relative to `unit`'s folder.
    /// - Parameter boundary: the directory no path may lead out of, such as
    ///   the git repository's top level.
    /// - Throws: `TestMapError` when the JSON isn't a map, holds a value of
    ///   the wrong type or a key the
    ///   map doesn't know, a path leads out of `boundary`, a test pattern
    ///   matches no test target or test file, a name in `xcTestCases` is no
    ///   class name, or one in `alwaysRunTags` or `neverSkipTags` no tag
    ///   name.
    public init(json: Data, unit: Project.Unit, boundary: String) throws {
        let file: File
        do {
            file = try JSONDecoder().decode(File.self, from: json)
        } catch let error as DecodingError {
            throw TestMapError(Self.reason(for: error))
        }
        let context = Context(unit: unit.normalized(), boundary: Paths.normalize(boundary))
        self.entries = try (file.entries ?? []).enumerated().map { index, entry in
            try context.entry(entry, number: index + 1)
        }
        let names = file.xcTestCases ?? []
        for name in names where !Self.isClassNamePattern(name) {
            throw TestMapError("xcTestCases: \"\(name)\" is no class name; use letters, digits, _, * and ?, and only the last part of a qualified name")
        }
        self.xcTestCases = XCTestCases(names)
        self.unaffectedPaths = try (file.unaffectedPaths ?? []).map { path in
            try PathPattern(path, root: context.unit.directory, boundary: context.boundary)
        }
        self.alwaysRunTags = try Self.tags(file.alwaysRunTags ?? [], key: File.CodingKeys.alwaysRunTags.rawValue)
        self.neverSkipTags = try Self.tags(file.neverSkipTags ?? [], key: File.CodingKeys.neverSkipTags.rawValue)
    }

    /// Throws at the first of `found` that `known` doesn't list: a misspelt
    /// `entries` would otherwise leave the map empty, unnoticed.
    static func check(_ found: [AnyKey], known: [String], where place: String) throws {
        let unknown = found.map(\.stringValue).sorted().first { key in
            !known.contains(key)
        }
        if let unknown {
            throw TestMapError("\(place) holds the unknown key \"\(unknown)\"; its keys are \(Self.listed(known))")
        }
    }

    /// What a decoding error says about the map, in the map's own words
    /// rather than the decoder's (row 81): that the file isn't JSON, or what
    /// the map must hold where it holds something else.
    static func reason(for error: DecodingError) -> String {
        switch error {
        case .dataCorrupted(let context) where context.codingPath.isEmpty:
            Self.invalidJSON(context.underlyingError)
        case .keyNotFound(_, let context):
            // Only an entry's paths is required.
            "entry \(Self.entryNumber(context.codingPath)) needs paths, and testTargets, testFiles or tests"
        case .typeMismatch(_, let context), .valueNotFound(_, let context), .dataCorrupted(let context):
            Self.expectation(at: context.codingPath)
        @unknown default:
            "it isn't a map of paths to tests"
        }
    }

    /// "not valid JSON", and where, when the platform's decoder says so in
    /// its underlying error: Foundation does on macOS, as "Unexpected
    /// character '}' around line 1, column 13.", and gives no underlying
    /// error on Linux.
    static func invalidJSON(_ underlying: (any Error)?) -> String {
        let position = underlying.flatMap { error in
            (error as NSError).userInfo[NSDebugDescriptionErrorKey] as? String
        }
        return position.map { "not valid JSON: \($0)" } ?? "not valid JSON"
    }

    /// What the map must hold at `path`, where it holds a value of another
    /// type, or null.
    static func expectation(at path: [any CodingKey]) -> String {
        guard let key = path.first?.stringValue else {
            return #"it must be a JSON object, such as {"entries": []}"#
        }
        guard key == File.CodingKeys.entries.rawValue else {
            return "\(key) must be a list of strings"
        }
        guard path.count > 1 else {
            return "entries must be a list of objects"
        }
        let entry = "entry \(Self.entryNumber(path))"
        guard path.count > 2 else {
            return "\(entry) must be an object"
        }
        return "\(entry): \(path[2].stringValue) must be a list of strings"
    }

    /// The number, from 1, of the entry that `path` leads into, as the map's
    /// other messages count them: `entries`, then the entry's index.
    static func entryNumber(_ path: [any CodingKey]) -> Int {
        (path.dropFirst().first?.intValue ?? 0) + 1
    }

    /// `names` as a sentence lists them: `a, b and c`.
    static func listed(_ names: [String]) -> String {
        names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
    }

    /// `names`, the tags that `key` names, when each is a tag's name.
    /// - Throws: `TestMapError` for the first that isn't one.
    static func tags(_ names: [String], key: String) throws -> [String] {
        for name in names where !Self.isTagName(name) {
            throw TestMapError("\(key): \"\(name)\" is no tag name; write it as .tags(...) does, without the leading dot, as \"smoke\" for .tags(.smoke)")
        }
        return names
    }

    /// True for a tag's name as `.tags(...)` writes it without the leading
    /// dot: names of letters, digits and `_`, joined by dots, as `smoke` or
    /// `Area.parsing` for a tag declared in a type nested in `Tag`.
    static func isTagName(_ name: String) -> Bool {
        let parts = name.split(separator: ".", omittingEmptySubsequences: false)
        return parts.allSatisfy { part in
            !part.isEmpty && part.unicodeScalars.allSatisfy(TokenRules.isNameScalar)
        }
    }

    /// True for a pattern of a class's name: letters, digits, `_`, `*` and
    /// `?`, at least one of them.
    static func isClassNamePattern(_ name: String) -> Bool {
        let allowed = name.unicodeScalars.allSatisfy { scalar in
            "*?".unicodeScalars.contains(scalar) || TokenRules.isNameScalar(scalar)
        }
        return !name.isEmpty && allowed
    }

    /// The map in the package's `.affected-tests.json`, or an empty map when
    /// the package has none.
    public static func load(for unit: Project.Unit, boundary: String) throws -> TestMap {
        let path = Paths.join(unit.directory, Self.fileName)
        guard let data = FileManager.default.contents(atPath: path) else {
            return Self.empty
        }
        return try TestMap(json: data, unit: unit, boundary: boundary)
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

    /// The paths of the entries and of `unaffectedPaths`, as the map writes
    /// them, that match none of `files`, paths relative to the directory
    /// `top` as git lists them; nil when every one matches one (row 77).
    /// Such a path never applies, so a typo in it, or a folder renamed
    /// later, would go unnoticed.
    public func unmatchedPaths(among files: [String], relativeTo top: String) -> [String]? {
        let topNames = PathPattern.names(of: Paths.normalize(top))
        let patterns = self.entries.flatMap(\.patterns) + self.unaffectedPaths
        let unmatched = patterns.filter { pattern in
            !pattern.matchesAny(of: files, below: topNames)
        }
        let texts = unmatched.map(\.text).reduce(into: [String]()) { texts, text in
            if !texts.contains(text) {
                texts.append(text)
            }
        }
        return texts.isEmpty ? nil : texts
    }

    /// True when a pattern of `unaffectedPaths` matches `path`, an absolute,
    /// normalized path (row 76).
    public func isUnaffected(_ path: String) -> Bool {
        self.unaffectedPaths.contains { pattern in
            pattern.matches(path)
        }
    }

    /// The keys the map's file knows, at its top level and in an entry.
    static let keys = ["alwaysRunTags", "entries", "neverSkipTags", "unaffectedPaths", "xcTestCases"]
    static let entryKeys = ["paths", "testTargets", "testFiles", "tests"]

    /// True when the map has paths to check: an entry, or `unaffectedPaths`.
    public var hasPaths: Bool {
        !self.entries.isEmpty || !self.unaffectedPaths.isEmpty
    }

    /// The name of the file a package declares its map in.
    public static let fileName = ".affected-tests.json"

    /// A map with no entries, which selects nothing.
    public static let empty = TestMap(entries: [])

    public let entries: [Entry]
    /// The classes the map names as XCTest test cases (row 71).
    public let xcTestCases: XCTestCases
    /// The paths of files that no target owns and that affect no tests: a
    /// change to one is left out, with no warning (row 76).
    public let unaffectedPaths: [PathPattern]
    /// The tags whose tests join every selection that runs something (row
    /// 38).
    public let alwaysRunTags: [String]
    /// The tags whose tests run whatever the selection, also when nothing
    /// else is selected (row 38).
    public let neverSkipTags: [String]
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

    /// True when the pattern matches one of `files`, paths relative to the
    /// directory whose names are `top`, as git lists them, or when it lies
    /// outside `top`, where it can't tell (row 77). Splits only the files
    /// below the pattern's names before its first wildcard, which a check of
    /// 60,000 files needs.
    func matchesAny(of files: [String], below top: [String]) -> Bool {
        guard self.names.starts(with: top) else {
            return true
        }
        let rest = self.names.dropFirst(top.count)
        let literal = rest.prefix { name in
            !Self.isWildcard(name)
        }
        let wildcards = rest.dropFirst(literal.count)
        let prefix = literal.joined(separator: "/")
        return files.contains { file in
            let inside: Substring
            if prefix.isEmpty {
                inside = Substring(file)
            } else if file == prefix {
                inside = ""
            } else if file.hasPrefix(prefix + "/") {
                inside = file.dropFirst(prefix.count + 1)
            } else {
                return false
            }
            let names = inside.split(separator: "/").map(String.init)
            return Self.matches(wildcards, ArraySlice(names))
        }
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
        enum CodingKeys: String, CodingKey {
            case entries
            case xcTestCases
            case unaffectedPaths
            case alwaysRunTags
            case neverSkipTags
        }

        init(from decoder: any Decoder) throws {
            try TestMap.check(decoder.container(keyedBy: AnyKey.self).allKeys, known: TestMap.keys, where: "the map")
            let container = try decoder.container(keyedBy: CodingKeys.self)
            self.entries = try container.decodeIfPresent([FileEntry].self, forKey: .entries)
            self.xcTestCases = try container.decodeIfPresent([String].self, forKey: .xcTestCases)
            self.unaffectedPaths = try container.decodeIfPresent([String].self, forKey: .unaffectedPaths)
            self.alwaysRunTags = try container.decodeIfPresent([String].self, forKey: .alwaysRunTags)
            self.neverSkipTags = try container.decodeIfPresent([String].self, forKey: .neverSkipTags)
        }

        let entries: [FileEntry]?
        let xcTestCases: [String]?
        let unaffectedPaths: [String]?
        let alwaysRunTags: [String]?
        let neverSkipTags: [String]?
    }

    /// Any key a JSON object holds, to tell the keys the map doesn't know.
    struct AnyKey: CodingKey {
        init(stringValue: String) {
            self.stringValue = stringValue
        }

        /// Nil: the map's objects have no integer keys.
        init?(intValue: Int) {
            nil
        }

        let stringValue: String

        var intValue: Int? {
            nil
        }
    }

    /// An entry as the file spells it.
    struct FileEntry: Decodable {
        enum CodingKeys: String, CodingKey {
            case paths
            case testTargets
            case testFiles
            case tests
        }

        init(from decoder: any Decoder) throws {
            try TestMap.check(decoder.container(keyedBy: AnyKey.self).allKeys, known: TestMap.entryKeys, where: "an entry")
            let container = try decoder.container(keyedBy: CodingKeys.self)
            self.paths = try container.decode([String].self, forKey: .paths)
            self.testTargets = try container.decodeIfPresent([String].self, forKey: .testTargets)
            self.testFiles = try container.decodeIfPresent([String].self, forKey: .testFiles)
            self.tests = try container.decodeIfPresent([String].self, forKey: .tests)
        }

        let paths: [String]
        let testTargets: [String]?
        let testFiles: [String]?
        let tests: [String]?
    }

    /// What an entry of the file is read against.
    struct Context {
        init(unit: Project.Unit, boundary: String) {
            self.unit = unit
            self.boundary = boundary
        }

        /// The entry that `entry` spells, the `number`th of the file.
        func entry(_ entry: FileEntry, number: Int) throws -> Entry {
            let targets = entry.testTargets ?? []
            let files = entry.testFiles ?? []
            let names = entry.tests ?? []
            guard !entry.paths.isEmpty, !targets.isEmpty || !files.isEmpty || !names.isEmpty else {
                throw TestMapError("entry \(number) needs paths, and testTargets, testFiles or tests")
            }
            let patterns = try entry.paths.map { path in
                try PathPattern(path, root: self.unit.directory, boundary: self.boundary)
            }
            let wholeTargets = try targets.flatMap(self.testTargets(matching:))
            let testFiles = try files.flatMap(self.testFiles(matching:))
            let namedTests = try names.map(self.test(named:))
            let tests = (wholeTargets + testFiles + namedTests).reduce(into: [Test]()) { tests, test in
                if !tests.contains(test) {
                    tests.append(test)
                }
            }
            return Entry(patterns: patterns, tests: tests)
        }

        /// The whole test targets whose names `pattern` matches, where `*`
        /// matches any characters and `?` one.
        func testTargets(matching pattern: String) throws -> [Test] {
            let targets = self.unit.targets.filter { target in
                target.kind == .test && PathPattern.matches(name: target.name, pattern)
            }
            guard !targets.isEmpty else {
                throw TestMapError("\"\(pattern)\" matches no test target")
            }
            return targets.map { target in
                Test(target: target.name, file: nil)
            }
        }

        /// The suite or test that `name` names, as `swift test list` does,
        /// after its test target's module: `CoreTests.OutputTests`,
        /// `CoreTests.OutputTests/hardCase()`, `CoreTests.freeCheck()` or
        /// `CoreTests.LegacyTests/testHard` (row 66). Whether the target
        /// declares it, the selector checks, since that needs its files.
        func test(named name: String) throws -> Test {
            let module = String(name.prefix { $0 != "." })
            let rest = String(name.dropFirst(module.count + 1))
            let parts = TestName.components(of: rest, separatedBy: "/")
            guard !module.isEmpty, !rest.isEmpty, !parts.contains(where: \.isEmpty) else {
                throw TestMapError("tests: \"\(name)\" is no test's name; name it as swift test list does, as CoreTests.OutputTests/hardCase()")
            }
            let target = self.unit.targets.first { target in
                target.kind == .test && target.moduleName == module
            }
            guard let target else {
                throw TestMapError("tests: \"\(name)\" names no test target: \(module) is no test target's module")
            }
            return Test(target: target.name, file: nil, name: rest)
        }

        /// The Swift sources of test targets that `pattern`, a path pattern
        /// relative to the package that stays inside it, matches.
        func testFiles(matching pattern: String) throws -> [Test] {
            let pathPattern = try PathPattern(pattern, root: self.unit.directory, boundary: self.unit.directory)
            let testTargets = self.unit.targets.filter { target in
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
        func testFiles(of target: Project.Target, matching pattern: PathPattern) -> [Test] {
            let files = target.sources.filter { file in
                file.hasSuffix(".swift") && pattern.matches(file)
            }
            return files.map { file in
                Test(target: target.name, file: file)
            }
        }

        let unit: Project.Unit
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
            Self.matches(name: name, first) && Self.matches(pattern.dropFirst(), path.dropFirst())
        }
    }

    /// True when `pattern`, one name of a pattern, matches all of `name`. A
    /// name without a wildcard, as most of a path's are, is compared as it
    /// is, which with splitting each file once took the check of four paths
    /// against 60,000 files from 1.8 s to 0.6 s (row 77).
    static func matches(name: String, _ pattern: String) -> Bool {
        guard Self.isWildcard(pattern) else {
            return name == pattern
        }
        return Self.matches(ArraySlice(name), ArraySlice(pattern))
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
