import Foundation

extension Selection {
    /// The selection as JSON, with `filter` and `swiftTestArguments` added.
    public func json() throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(JSONDocument(selection: self))
        return String(decoding: data, as: UTF8.self)
    }

    /// The test targets that run, each with the filter that runs its
    /// selected tests, for a runner that starts a `swift test` process for
    /// each (row 56), by name. When every test runs, every test target of
    /// `root`, the package `swift test` runs in, whole; when none runs, none.
    public func targetFilters(in root: Project.Unit) -> [TargetFilter] {
        guard self.runAllReason == nil else {
            return Self.wholeTargetFilters(in: root)
        }
        let filters = self.testTargets.compactMap { target -> TargetFilter? in
            let alternatives = target.filterAlternatives
            guard !alternatives.isEmpty else {
                return nil
            }
            return TargetFilter(target: target.target, filter: alternatives.joined(separator: "|"), all: target.all)
        }
        return filters.sorted { $0.target < $1.target }
    }

    /// `targetFilters(in:)` as `--format targets` prints them: each target's
    /// name, a tab, and its filter.
    public func targetLines(in root: Project.Unit) -> [String] {
        self.targetFilters(in: root).map { filter in
            filter.target + "\t" + filter.filter
        }
    }

    /// `targetFilters(in:)` as `--format targets-json` prints them: one JSON
    /// object on each line, with `target`, `filter` and `all`.
    public func targetJSONLines(in root: Project.Unit) throws -> [String] {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try self.targetFilters(in: root).map { filter in
            String(decoding: try encoder.encode(filter), as: UTF8.self)
        }
    }

    /// Arguments to pass to `swift test`, one per element.
    /// Empty means "run everything"; `--skip .*` means "run nothing".
    public var swiftTestArguments: [String] {
        guard self.runAllReason == nil else {
            return []
        }
        guard let regex = self.filterRegex else {
            return ["--skip", ".*"]
        }
        return ["--filter", regex]
    }

    /// A regular expression for `swift test --filter`, or nil when everything
    /// (`runAllReason != nil`) or nothing (`runsNothing`) should run.
    ///
    /// Test identifiers look like `Module.Type/test()` (Swift Testing),
    /// `Module.Type/testX` (XCTest) and `Module.freeFunction()` (Swift Testing).
    public var filterRegex: String? {
        guard self.runAllReason == nil, !self.testTargets.isEmpty else {
            return nil
        }
        let alternatives = self.testTargets.flatMap(\.filterAlternatives)
        return alternatives.joined(separator: "|")
    }

    /// A warning that names the changed files the selection ignored, or nil
    /// when there are none, or when every test runs anyway (rows 61 and 76).
    /// A test that reads such a file isn't selected, whether or not other
    /// changes select some tests; when they select none, the warning says
    /// that too, since nothing selected may then mean that the tool doesn't
    /// know these files rather than that no test depends on them.
    public var ignoredFilesWarning: String? {
        guard self.runAllReason == nil, !self.ignoredFiles.isEmpty else {
            return nil
        }
        let count = self.ignoredFiles.count
        let files = count == 1 ? "1 changed file belongs to no target and was" : "\(count) changed files belong to no target and were"
        let nothing = self.runsNothing ? "no tests selected; " : ""
        return "warning: \(nothing)\(files) ignored: \(self.ignoredFilesList)"
    }

    /// A warning that names the changed Swift files the selection left out,
    /// since their changes touch only comments and white space, or nil when
    /// there are none, or when every test runs anyway (row 62). A test that
    /// reads such a file as text isn't selected.
    public var triviaOnlyFilesWarning: String? {
        guard self.runAllReason == nil, let triviaOnlyFiles = self.triviaOnlyFiles else {
            return nil
        }
        let count = triviaOnlyFiles.count
        let files = if count == 1 {
            "1 changed Swift file changes only comments and white space and was"
        } else {
            "\(count) changed Swift files change only comments and white space and were"
        }
        let nothing = self.runsNothing ? "no tests selected; " : ""
        return "warning: \(nothing)\(files) left out: \(Self.listed(triviaOnlyFiles))"
    }

    /// A warning for each changed pin of `Package.resolved` whose reach is
    /// unknown, whose subgraph runs (row 33), or nil when there is none, or
    /// when every test runs anyway. It comes on every run that changes such
    /// a pin, as the warning of an ambiguous dependency comes on every run.
    public var pinsWarning: String? {
        let pins = (self.changedPins ?? []).filter { pin in
            pin.isSubgraph == true
        }
        guard self.runAllReason == nil, !pins.isEmpty else {
            return nil
        }
        let lines = pins.map { pin in
            "warning: \(Selector.reason(reaching: pin)): the test targets that depend on \(pin.targets.joined(separator: ", ")) run whole"
        }
        return lines.joined(separator: "\n")
    }

    /// The warning for the changed files that may be a build-tool plugin's
    /// or its tool's, in a model that doesn't list plugins (row 32), or nil
    /// when there are none, or every test runs anyway. It comes on every run
    /// that changes such a file.
    public var pluginsWarning: String? {
        guard self.runAllReason == nil, let files = self.pluginFiles else {
            return nil
        }
        return "warning: \(Selector.reason(pluginFiles: files)), which --read-manifests reads: every test target runs whole"
    }

    /// A human-readable explanation.
    public var explanation: String {
        let summary: String? = if let reason = self.runAllReason {
            "Run all tests: \(reason)."
        } else if self.runsNothing {
            "No tests affected."
        } else {
            nil
        }
        let dependents = self.affectedModules.filter { module in
            !self.changedModules.contains(module)
        }
        let header = [
            summary,
            self.testDeclarationsLine,
            self.testTimeLine,
            self.changedPinsLine,
            Self.line("Changed modules", listing: self.changedModules),
            Self.line("Affected through dependencies", listing: dependents),
            Self.line("Products affected", listing: self.affectedProducts),
        ]
        let targets = self.testTargets.flatMap(\.explanation)
        let footer = [self.ignoredFilesLine, self.triviaOnlyFilesLine, self.unmatchedPathsLine, self.unusedXCTestCasesLine, self.unusedTagsLine, self.hiddenInputsLine]
        let lines = header.compactMap { $0 } + targets + footer.compactMap { $0 }
        return lines.joined(separator: "\n")
    }
}


extension Selection {
    /// "`label`: `items`", or nil when there are no items.
    static func line(_ label: String, listing items: [String]) -> String? {
        guard !items.isEmpty else {
            return nil
        }
        let list = items.joined(separator: ", ")
        return "\(label): \(list)"
    }

    /// `seconds` with one decimal, two below ten seconds, and a point in
    /// every locale, since `String(format:)` takes none.
    static func seconds(_ seconds: Double) -> String {
        String(format: seconds < 10 ? "%.2f" : "%.1f", seconds)
    }

    /// `number` with its digits grouped in threes by commas, as in `1,013`,
    /// in every locale.
    static func grouped(_ number: Int) -> String {
        let digits = Array(String(number))
        let groups = stride(from: digits.count, to: 0, by: -3).map { end in
            String(digits[max(0, end - 3)..<end])
        }
        return groups.reversed().joined(separator: ",")
    }

    /// `files`, up to ten of them, and how many more there are.
    static func listed(_ files: [String]) -> String {
        let shown = files.prefix(10).joined(separator: ", ")
        let hidden = files.count - 10
        let more = hidden > 0 ? " and \(hidden) more" : ""
        return shown + more
    }

    /// A filter for each test target of `root`, whole, by name: what
    /// `targetFilters(in:)` gives when every test runs.
    static func wholeTargetFilters(in root: Project.Unit) -> [TargetFilter] {
        let testTargets = root.targets.filter { target in
            target.kind == .test
        }
        return testTargets.sorted { $0.name < $1.name }.map { target in
            TargetFilter(target: target.name, filter: "^\(NSRegularExpression.escapedPattern(for: target.moduleName))\\.", all: true)
        }
    }

    /// `hiddenInputsLine` for a single test file, which it names with the
    /// macros it uses and the files it uses them through.
    static func hiddenInputLine(_ input: HiddenInput, map: String) -> String {
        let macros = input.macros.joined(separator: " and ")
        let through = input.through.map { " through \($0.joined(separator: ", "))" } ?? ""
        return "Warning: \(input.file) uses \(macros)\(through), and \(map) it, so a change to a file it reads that way doesn't select it"
    }

    /// "Changed pins in Package.resolved: swift-argument-parser (Cli)", each
    /// with the targets it reaches, or nil when none changed (row 33).
    var changedPinsLine: String? {
        let pins = (self.changedPins ?? []).map { pin in
            let subgraph = pin.isSubgraph == true ? "the subgraph of " : ""
            return "\(pin.package) (\(subgraph)\(pin.targets.joined(separator: ", ")))"
        }
        return Self.line("Changed pins in \(Selector.resolvedFile)", listing: pins)
    }

    /// "Test declarations selected: 739 of 1,013", or nil when they weren't
    /// counted.
    var testDeclarationsLine: String? {
        self.testDeclarations.map { count in
            "Test declarations selected: \(Self.grouped(count.selected)) of \(Self.grouped(count.total))"
        }
    }

    /// "Test time selected: 48.2 of 50.1 s, summed over 1,119 timed tests",
    /// with how many selected suites and tests have no time, or nil when no
    /// timings were given (row 84).
    var testTimeLine: String? {
        self.testTime.map { time in
            let untimed = time.untimed == 0 ? "" : "; \(Self.grouped(time.untimed)) selected suites or tests have no time there"
            let line = "Test time selected: \(Self.seconds(time.selected)) of \(Self.seconds(time.total)) s"
            return line + ", summed over \(Self.grouped(time.timedTests)) timed tests" + untimed
        }
    }

    /// The line that lists the files no target owns, up to ten of them, or
    /// nil when there are none. When every test runs they aren't ignored:
    /// one of them may be why (row 85).
    var ignoredFilesLine: String? {
        guard !self.ignoredFiles.isEmpty else {
            return nil
        }
        let label = self.runAllReason == nil ? "Ignored (no target)" : "No target"
        return "\(label): \(self.ignoredFilesList)"
    }

    /// The line that lists the Swift files whose changes touch only comments
    /// and white space, up to ten of them, or nil when there are none (row
    /// 62). When every test runs they aren't left out, as ignored files
    /// aren't.
    var triviaOnlyFilesLine: String? {
        guard let triviaOnlyFiles = self.triviaOnlyFiles else {
            return nil
        }
        let label = self.runAllReason == nil ? "Left out (comments and white space only)" : "Comments and white space only"
        return "\(label): \(Self.listed(triviaOnlyFiles))"
    }

    /// The warning that paths of the map match no file, or nil when every
    /// one matches one (row 77).
    var unmatchedPathsLine: String? {
        self.unmatchedPaths.map { paths in
            let quoted = paths.map { "\"\($0)\"" }.joined(separator: ", ")
            let subject = paths.count == 1 ? "the path \(quoted) matches" : "the paths \(quoted) match"
            return "Warning: in .affected-tests.json, \(subject) no file"
        }
    }

    /// The warning of the test files that use `#filePath` or `#file`,
    /// themselves or through another file, and that no entry of the map
    /// names, up to ten of them, or nil when there are none (rows 83 and 91).
    var hiddenInputsLine: String? {
        guard let inputs = self.hiddenInputs, let first = inputs.first else {
            return nil
        }
        let map = "no entry of .affected-tests.json names"
        guard inputs.count > 1 else {
            return Self.hiddenInputLine(first, map: map)
        }
        let shown = inputs.prefix(10).map(\.file).joined(separator: ", ")
        let more = inputs.count > 10 ? " and \(inputs.count - 10) more" : ""
        let helpers = inputs.contains { $0.through != nil } ? ", themselves or through another file," : ","
        return "Warning: \(inputs.count) test files use #filePath or #file\(helpers) and \(map) them, so a change to a file they read that way doesn't select them: \(shown)\(more)"
    }

    /// The warning that names in the map's `xcTestCases` match nothing, or
    /// nil when every one matches (row 71).
    var unusedXCTestCasesLine: String? {
        self.unusedXCTestCases.map { names in
            let quoted = names.map { "\"\($0)\"" }.joined(separator: ", ")
            let verb = names.count == 1 ? "matches" : "match"
            return "Warning: in .affected-tests.json's xcTestCases, \(quoted) \(verb) no class or extension in the test targets"
        }
    }

    /// The warning that tags of the map's `alwaysRunTags` and
    /// `neverSkipTags` mark nothing, or nil when every one marks a suite or a
    /// test (row 38).
    var unusedTagsLine: String? {
        self.unusedTags.map { tags in
            let quoted = tags.map { "\"\($0)\"" }.joined(separator: ", ")
            let verb = tags.count == 1 ? "marks" : "mark"
            return "Warning: in .affected-tests.json's alwaysRunTags and neverSkipTags, \(quoted) \(verb) no suite or test in the test targets"
        }
    }

    /// The ignored files, up to ten of them, and how many more there are.
    var ignoredFilesList: String {
        Self.listed(self.ignoredFiles)
    }
}


extension Selection {
    /// A test target that a selection runs, and the filter for `swift test
    /// --filter` that runs its selected tests (row 56).
    public struct TargetFilter: Codable, Equatable, Sendable {
        public init(target: String, filter: String, all: Bool) {
            self.target = target
            self.filter = filter
            self.all = all
        }

        /// The test target's name.
        public let target: String
        /// The filter, the alternatives of `filterRegex` for this target:
        /// `^KitTests\.` when it runs whole.
        public let filter: String
        /// Whether every test of the target runs.
        public let all: Bool
    }
}


extension Selection.TestTargetSelection {
    /// The alternatives of the filter regex that select this target's tests.
    var filterAlternatives: [String] {
        let module = NSRegularExpression.escapedPattern(for: self.moduleName)
        guard !self.all else {
            return ["^\(module)\\."]
        }
        let suites = Self.alternation(of: self.types).map { names in
            "^\(module)\\.(?:\(names))/"
        }
        let functions = Self.alternation(of: self.functions).map { names in
            "^\(module)\\.(?:\(names))\\("
        }
        // A test's ID goes on after its name with `/` and its file, as in
        // `CoreTests.OutputTests/hardCase()/OutputTests.swift:3:6`, and a
        // nested suite's with `/` and a test; an XCTest method's ends with
        // its name. Measured with Swift 6.2 in row 66.
        let tests = Self.alternation(of: self.tests ?? []).map { names in
            "^\(module)\\.(?:\(names))(?:/|$)"
        }
        return [suites, functions, tests].compactMap { $0 }
    }

    /// The target's lines in the explanation: what runs, then why.
    var explanation: [String] {
        let calls = self.functions.map { function in
            function + "()"
        }
        let items = (self.types + calls + (self.tests ?? [])).joined(separator: ", ")
        let runs = self.all ? "all tests" : items
        let reasons = self.reasons.map { reason in
            "  - \(reason)"
        }
        return ["\(self.target): \(runs)"] + reasons
    }
}


extension Selection.TestTargetSelection {
    /// `names` escaped for a regex and joined by `|`, or nil when there are
    /// none.
    static func alternation(of names: [String]) -> String? {
        guard !names.isEmpty else {
            return nil
        }
        // `/` is no metacharacter, which Foundation escapes on Linux and
        // may not elsewhere: left unescaped, the filter is the same on each.
        let escaped = names.map { name in
            NSRegularExpression.escapedPattern(for: name).replacingOccurrences(of: "\\/", with: "/")
        }
        return escaped.joined(separator: "|")
    }
}


/// What `Selection.json()` encodes: the selection's own fields, and the
/// filter and the arguments derived from them, in one object.
struct JSONDocument: Encodable {
    enum DerivedKey: String, CodingKey {
        case filter
        case swiftTestArguments
    }

    init(selection: Selection) {
        self.selection = selection
    }

    /// Encodes the selection's fields, then the derived ones into the same
    /// object; `filter` is `null` when there is no filter.
    func encode(to encoder: any Encoder) throws {
        try self.selection.encode(to: encoder)
        var container = encoder.container(keyedBy: DerivedKey.self)
        try container.encode(self.selection.filterRegex, forKey: .filter)
        try container.encode(self.selection.swiftTestArguments, forKey: .swiftTestArguments)
    }

    let selection: Selection
}
