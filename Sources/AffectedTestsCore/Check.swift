import Foundation

/// What `--check` finds in a project, whatever changed (row 89): the units it
/// is read as, the dependencies whose target can't be told for sure, each
/// with the test targets it runs whole when a change reaches it, the paths of
/// the package's map that match no file, the names of its `xcTestCases` that
/// match no test type, and the test files with hidden inputs. The ambiguities,
/// the paths and the names are its problems; the hidden inputs are listed,
/// and are none.
public struct Check: Codable, Equatable, Sendable {
    /// A unit of the project, as the check lists it.
    public struct Unit: Codable, Equatable, Sendable {
        public init(name: String, kind: String, directory: String, targets: [String]) {
            self.name = name
            self.kind = kind
            self.directory = directory
            self.targets = targets
        }

        public let name: String
        /// What kind of unit it is, such as `package`.
        public let kind: String
        /// Its folder, relative to the root's: `.` for the root.
        public let directory: String
        /// The names of its targets, in the order the project gives them.
        public let targets: [String]
    }


    /// A dependency whose target can't be told for sure, and how far it
    /// reaches.
    public struct Ambiguity: Codable, Equatable, Sendable {
        public init(target: String, candidates: [String], reason: String, subgraph: [String], testTargets: [String]) {
            self.target = target
            self.candidates = candidates
            self.reason = reason
            self.subgraph = subgraph
            self.testTargets = testTargets
        }

        /// The target whose dependency is ambiguous.
        public let target: String
        /// The targets it may depend on.
        public let candidates: [String]
        /// Why, as the command's warning says it.
        public let reason: String
        /// The ambiguous target and every target that depends on it, directly
        /// or not, sorted.
        public let subgraph: [String]
        /// The root's test targets that depend on the subgraph, sorted: they
        /// run whole when a change reaches a candidate.
        public let testTargets: [String]
    }

    public init(
        source: String,
        units: [Unit],
        ambiguities: [Ambiguity],
        unmatchedPaths: [String]?,
        unusedXCTestCases: [String],
        unusedTags: [String]? = nil,
        hiddenInputs: [Selection.HiddenInput]
    ) {
        self.source = source
        self.units = units
        self.ambiguities = ambiguities
        self.unmatchedPaths = unmatchedPaths
        self.unusedXCTestCases = unusedXCTestCases
        self.unusedTags = unusedTags
        self.hiddenInputs = hiddenInputs
    }

    /// The check with `unmatchedPaths`.
    func with(unmatchedPaths: [String]?) -> Check {
        Check(
            source: self.source,
            units: self.units,
            ambiguities: self.ambiguities,
            unmatchedPaths: unmatchedPaths,
            unusedXCTestCases: self.unusedXCTestCases,
            unusedTags: self.unusedTags,
            hiddenInputs: self.hiddenInputs
        )
    }

    /// What read the project, as the output names it.
    public let source: String
    /// The root first, then the other units.
    public let units: [Unit]
    public let ambiguities: [Ambiguity]
    /// The paths of the map that match no file git tracks, or nil when they
    /// weren't checked, since the package is in no git repository.
    public let unmatchedPaths: [String]?
    /// The names in the map's `xcTestCases` that match no class, superclass
    /// or extension of the test targets, as row 71 finds them.
    public let unusedXCTestCases: [String]
    /// The tags in the map's `alwaysRunTags` and `neverSkipTags` that mark
    /// no suite or test, as row 38 finds them; nil when there are none, and
    /// left out of the JSON then.
    public let unusedTags: [String]?
    /// The test files that use `#filePath` or `#file` and that no entry of
    /// the map names, as row 83 finds them.
    public let hiddenInputs: [Selection.HiddenInput]

    /// How many problems the check found: each ambiguity, each path that
    /// matches no file, each name of `xcTestCases` that matches nothing, and
    /// each tag that marks nothing.
    public var problems: Int {
        self.ambiguities.count + (self.unmatchedPaths?.count ?? 0) + self.unusedXCTestCases.count + (self.unusedTags?.count ?? 0)
    }

    /// True when the check found no problem.
    public var passed: Bool {
        self.problems == 0
    }
}


extension Check {
    /// The check as JSON, with `passed` added.
    public func json() throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(CheckDocument(check: self))
        return String(decoding: data, as: UTF8.self)
    }

    /// "1 `one`" or "`count` `many`", or nil for none.
    static func counted(_ count: Int, _ one: String, _ many: String) -> String? {
        guard count > 0 else {
            return nil
        }
        return count == 1 ? "1 \(one)" : "\(count) \(many)"
    }

    /// The check as text, one section each, and a last line that says
    /// whether it passed.
    public var text: String {
        let sections = [
            self.unitsSection, self.ambiguitiesSection, self.unmatchedPathsSection, self.unusedXCTestCasesSection,
            self.unusedTagsSection, self.hiddenInputsSection,
        ]
        return (sections.flatMap { $0 } + [self.summary]).joined(separator: "\n")
    }

    /// "Project, read with …:", then each unit and its targets.
    var unitsSection: [String] {
        let units = self.units.map { unit in
            let targets = unit.targets.isEmpty ? "no targets" : unit.targets.joined(separator: ", ")
            return "  \(unit.directory) (\(unit.kind) \(unit.name)): \(targets)"
        }
        return ["Project, read with \(self.source):"] + units
    }

    /// The ambiguous dependencies, each with its candidates, its subgraph and
    /// the test targets it runs whole.
    var ambiguitiesSection: [String] {
        guard !self.ambiguities.isEmpty else {
            return ["Ambiguous dependencies: none"]
        }
        let ambiguities = self.ambiguities.flatMap { ambiguity in
            let testTargets = ambiguity.testTargets.isEmpty ? "none" : ambiguity.testTargets.joined(separator: ", ")
            return [
                "  \(ambiguity.target): \(ambiguity.reason)",
                "    may depend on: \(ambiguity.candidates.joined(separator: ", "))",
                "    subgraph: \(ambiguity.subgraph.joined(separator: ", "))",
                "    test targets that run whole when a change reaches it: \(testTargets)",
            ]
        }
        return ["Ambiguous dependencies: \(self.ambiguities.count)"] + ambiguities
    }

    /// The paths of the map that match no file, or why they weren't checked.
    var unmatchedPathsSection: [String] {
        let label = "Paths of .affected-tests.json that match no file"
        guard let paths = self.unmatchedPaths else {
            return ["\(label): not checked, since the package is in no git repository"]
        }
        guard !paths.isEmpty else {
            return ["\(label): none"]
        }
        return ["\(label): \(paths.count)"] + paths.map { path in
            "  \"\(path)\""
        }
    }

    /// The names of the map's `xcTestCases` that match no test type.
    var unusedXCTestCasesSection: [String] {
        let label = "Names in xcTestCases of .affected-tests.json that match no class or extension"
        guard !self.unusedXCTestCases.isEmpty else {
            return ["\(label): none"]
        }
        return ["\(label): \(self.unusedXCTestCases.count)"] + self.unusedXCTestCases.map { name in
            "  \"\(name)\""
        }
    }

    /// The tags of the map that mark no suite or test (row 38).
    var unusedTagsSection: [String] {
        let label = "Tags in alwaysRunTags and neverSkipTags of .affected-tests.json that mark no suite or test"
        guard let tags = self.unusedTags else {
            return ["\(label): none"]
        }
        return ["\(label): \(tags.count)"] + tags.map { tag in
            "  \"\(tag)\""
        }
    }

    /// The test files with hidden inputs, each with its macros and the
    /// files it reaches them through (row 91). Where there are none, it says
    /// what it looked for, which a path relative to the package's folder
    /// isn't (row 92).
    var hiddenInputsSection: [String] {
        let label = "Test files with hidden inputs (#filePath or #file, themselves or through another file), which no entry of .affected-tests.json names"
        guard !self.hiddenInputs.isEmpty else {
            return ["\(label): none; a test that reads a file by a path relative to the package's folder isn't seen"]
        }
        return ["\(label): \(self.hiddenInputs.count)"] + self.hiddenInputs.map { input in
            let through = input.through.map { ", through \($0.joined(separator: ", "))" } ?? ""
            return "  \(input.file): \(input.macros.joined(separator: ", "))\(through)"
        }
    }

    /// Whether the check passed, and what it found when it didn't.
    var summary: String {
        guard !self.passed else {
            return "Check passed: the build graph is read for sure, and everything .affected-tests.json names exists."
        }
        let ambiguities = Self.counted(self.ambiguities.count, "ambiguous dependency", "ambiguous dependencies")
        let paths = Self.counted(self.unmatchedPaths?.count ?? 0, "path that matches no file", "paths that match no file")
        let names = Self.counted(self.unusedXCTestCases.count, "xcTestCases name that matches nothing", "xcTestCases names that match nothing")
        let tags = Self.counted(self.unusedTags?.count ?? 0, "tag that marks nothing", "tags that mark nothing")
        let found = [ambiguities, paths, names, tags].compactMap { $0 }.joined(separator: ", ")
        return "Check failed: \(found)."
    }
}


/// What `Check.json()` encodes: the check's own fields, and `passed`, in one
/// object.
struct CheckDocument: Encodable {
    enum DerivedKey: String, CodingKey {
        case passed
    }

    init(check: Check) {
        self.check = check
    }

    /// Encodes the check's fields, then `passed` into the same object.
    func encode(to encoder: any Encoder) throws {
        try self.check.encode(to: encoder)
        var container = encoder.container(keyedBy: DerivedKey.self)
        try container.encode(self.check.passed, forKey: .passed)
    }

    let check: Check
}
