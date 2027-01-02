import Foundation

/// Selects test files by correlating imports with changed modules.
///
/// 1. Each changed file is mapped to the target whose directory contains it.
/// 2. Changed source targets, and all targets that depend on them, are "affected".
/// 3. A test file is selected when it imports an affected module, or when it changed itself.
/// 4. A selected file contributes its top-level types and `@Test` functions to the filter.
///
/// A scanner finds the facts of a file: `TokenScanner` unless another is
/// named, as in `Selector(project: project, scanner: OtherScanner.self)`.
public struct Selector: Sendable {
    /// What a selector runs everything for, and the package's map.
    public struct Options: Sendable {
        public init(
            runAllOnUnownedFiles: Bool = true,
            runAllFiles: [String] = ["Package.swift", "Package.resolved", TestMap.fileName],
            testMap: TestMap = .empty,
            changesOnlyTrivia: (@Sendable (String) -> Bool)? = nil,
            pinChange: ResolvedPins.Change? = nil
        ) {
            self.runAllOnUnownedFiles = runAllOnUnownedFiles
            self.runAllFiles = runAllFiles
            self.testMap = testMap
            self.changesOnlyTrivia = changesOnlyTrivia
            self.pinChange = pinChange
        }

        /// When true, as by default, a changed file inside the package that
        /// belongs to no target, that the map doesn't map and that its
        /// `unaffectedPaths` don't name runs everything (row 31). When false, it
        /// is ignored, and warned of.
        public let runAllOnUnownedFiles: Bool
        /// Files (relative to the package root) whose change always runs
        /// everything: the manifest, the resolved versions and the package's
        /// map, which decides what a change selects (row 78).
        public let runAllFiles: [String]
        /// The tests that paths affect beyond what the targets show, from the
        /// package's `.affected-tests.json`.
        public let testMap: TestMap
        /// True for the absolute path of a changed Swift file whose change
        /// touches only its comments and white space, which is then left out
        /// where a target owns it and the map names it not (row 62); nil
        /// when there is nothing to compare with, and every change counts.
        public let changesOnlyTrivia: (@Sendable (String) -> Bool)?
        /// What the change did to the root's `Package.resolved`, which then
        /// selects the targets its changed pins reach, and runs everything
        /// when it's `.unknown` (row 33); nil when it didn't change, or
        /// nothing says, and a change to it runs everything.
        public let pinChange: ResolvedPins.Change?
    }

    /// - Parameters:
    ///   - project: the project; its root's tests are the ones selected.
    ///   - scanner: the scanner the selector reads files with.
    ///   - readFile: reads a file; `Scanner.scan(fileAt:)` when nil.
    public init<Scanner: SourceScanning>(
        project: Project.Model,
        options: Options = .init(),
        scanner: Scanner.Type = TokenScanner.self,
        readFile: (@Sendable (String) -> SourceFacts?)? = nil
    ) {
        self.project = project.normalized()
        self.options = options
        let xcTestCases = options.testMap.xcTestCases
        self.readFile = readFile ?? { path in
            Scanner.scan(fileAt: path, xcTestCases: xcTestCases)
        }
    }

    /// - Parameter changedFiles: absolute paths of changed (added, modified, deleted, renamed) files.
    public func select(changedFiles: [String]) -> Selection {
        let files = changedFiles.map(Paths.normalize)
        let changes = self.classify(files)
        let affected = self.reverseClosure(of: changes.sourceTargets)
        let testTargets = if changes.runAllReason == nil {
            self.includingTagged(in: self.testTargetSelections(for: changes, affected: affected))
        } else {
            [Selection.TestTargetSelection]()
        }
        return Selection(
            runAllReason: changes.runAllReason,
            changedModules: changes.sourceTargets.sorted(),
            affectedModules: affected.sorted(),
            affectedProducts: self.affectedProducts(for: changes, affected: affected),
            testTargets: testTargets,
            ignoredFiles: changes.ignoredFiles,
            triviaOnlyFiles: changes.triviaOnlyFiles.isEmpty ? nil : changes.triviaOnlyFiles,
            changedPins: changes.runAllReason != nil || changes.pins.isEmpty ? nil : changes.pins,
            pluginFiles: changes.runAllReason != nil || changes.pluginFiles.isEmpty ? nil : changes.pluginFiles
        )
    }

    /// The root's products that the change reaches, in the order the
    /// package lists them: every one when every test runs, or when a changed
    /// file may be a build-tool plugin's and every test target runs whole;
    /// otherwise each with a target among `affected` (row 98).
    func affectedProducts(for changes: Changes, affected: Set<String>) -> [String] {
        let products = self.project.root.products
        guard changes.runAllReason == nil, changes.pluginFiles.isEmpty else {
            return products.map(\.name)
        }
        return products.filter { product in
            product.targets.contains(where: affected.contains)
        }.map(\.name)
    }

    // MARK: Changed files

    func classify(_ files: [String]) -> Changes {
        files.reduce(Changes()) { changes, file in
            self.classify(file, into: changes)
        }
    }

    /// The changes with one more changed file, sorted into what it belongs
    /// to: a file that runs everything, a source target, a test target or no
    /// target.
    func classify(_ file: String, into changes: Changes) -> Changes {
        let runAllFile = self.runAllFile(matching: file)
        let target = self.owningTarget(of: file)
        let relative = self.relative(file)
        let matches = self.options.testMap.matches(of: file)
        let mapped = matches.reduce(changes) { changes, match in
            changes.mapping(relative, by: match)
        }
        switch (runAllFile, target) {
        case _ where self.isBuildOutput(file):
            // Build output is never a source change, even when not git-ignored.
            return changes
        case (.some(Self.resolvedFile), _) where self.options.pinChange != nil:
            return self.classifyPins(into: changes)
        case (let runAllFile?, _):
            return changes.runningAll(because: "\(runAllFile) changed")
        case (nil, _?) where matches.isEmpty && self.changesOnlyTrivia(file):
            // A change to comments and white space changes no test, but for
            // one that reads the file, as the map would say (row 62).
            return changes.leavingOut(relative)
        case (nil, nil) where !matches.isEmpty:
            // A file the package's map names belongs to the tests it maps
            // it to, whether or not a target owns it.
            return mapped
        case (nil, nil) where self.options.testMap.isUnaffected(file):
            // A file the map declares to affect no tests is left out, as
            // build output is: no warning, and it doesn't run everything
            // (row 76).
            return changes
        case (nil, nil) where self.project.pluginsUnlisted && self.isInPluginsFolder(file):
            // A plugin target's file, which a model without plugins leaves
            // to no target (row 32).
            return changes.mayBePlugins(relative)
        case (nil, nil) where self.options.runAllOnUnownedFiles && self.isInRootOnly(file):
            // Runs everything by default, since a test may read the file
            // (row 31). Keeps the reason of an earlier file that does.
            let reason = changes.runAllReason
                ?? "\(relative) belongs to no target (unaffectedPaths in \(TestMap.fileName) leaves it out)"
            let ignored = changes.ignoring(relative)
            return ignored.runningAll(because: reason)
        case (nil, nil):
            return changes.ignoring(relative)
        case (nil, let target?) where target.kind == .test:
            return mapped.adding(file, toTestTarget: target.name)
        case (nil, let target?) where self.project.pluginsUnlisted && target.kind == .executable:
            // An executable may be a build-tool plugin's tool (row 32).
            return mapped.adding(sourceTarget: target.name).mayBePlugins(relative)
        case (nil, let target?):
            return mapped.adding(sourceTarget: target.name)
        }
    }

    /// The changes with what the root's changed `Package.resolved` reaches,
    /// as `Options.pinChange` says (row 33). Where the model gives each
    /// product's package and what that package depends on, as the plugin's
    /// does, a pin reaches each target that uses a product of its package,
    /// or of a package that depends on it, and a pin that no target reaches
    /// runs every test, since a target may use a plugin of the package,
    /// which the plugin's context doesn't show. Where it doesn't, any product
    /// of another package may depend on the pin's, so the pin reaches the
    /// subgraph of every target that uses one, as an ambiguous dependency
    /// does (row 96).
    func classifyPins(into changes: Changes) -> Changes {
        guard case .packages(let packages) = self.options.pinChange else {
            return changes.runningAll(because: Self.reason(changed: self.options.pinChange))
        }
        let uses = self.project.allTargets.flatMap { target in
            target.packageProducts.map { product in
                (target: target, product: product)
            }
        }
        // A product whose package is unknown has no reach either.
        let knowsReach = uses.allSatisfy { use in
            use.product.package != nil && use.product.reaches != nil
        }
        let users = Set(uses.map(\.target.name)).sorted()
        let pins = packages.map { package in
            let reached = uses.filter { use in
                use.product.package == package || use.product.reaches?.contains(package) == true
            }
            return if knowsReach {
                Selection.ChangedPin(package: package, targets: Set(reached.map(\.target.name)).sorted())
            } else {
                Selection.ChangedPin(package: package, targets: users, isSubgraph: true)
            }
        }
        if let pin = pins.first(where: \.targets.isEmpty) {
            return changes.runningAll(
                because: "\(Self.resolvedFile) changed the pin of \(pin.package), which no target reaches through the products it uses; a target may use a plugin of it"
            )
        }
        let sourceTargets = pins.filter { pin in
            pin.isSubgraph != true
        }.flatMap(\.targets).filter { name in
            self.project.target(named: name)?.kind != .test
        }
        return changes.changing(pins, sourceTargets: sourceTargets)
    }

    /// True for a file in the `Plugins` folder of any unit, where SwiftPM
    /// looks for a plugin target's sources by default.
    func isInPluginsFolder(_ file: String) -> Bool {
        ([self.project.root] + self.project.units).contains { unit in
            Paths.isInside(file, Paths.resolve("Plugins", against: unit.directory))
        }
    }

    /// True for a file that a build of any unit writes, such as one in a
    /// package's `.build/` or `.swiftpm/`.
    func isBuildOutput(_ file: String) -> Bool {
        let units = [self.project.root] + self.project.units
        return units.contains { unit in
            unit.isBuildOutput(file)
        }
    }

    /// True for a file in the root's folder that is in no other unit's
    /// folder, such as a package's inside the root's own (row 88).
    func isInRootOnly(_ file: String) -> Bool {
        Paths.isInside(file, self.project.root.directory) && self.project.unit(containing: file) == nil
    }

    /// True when `file` is a Swift file whose change touches only comments
    /// and white space, as `Options.changesOnlyTrivia` says (row 62).
    func changesOnlyTrivia(_ file: String) -> Bool {
        guard file.hasSuffix(".swift"), let changesOnlyTrivia = self.options.changesOnlyTrivia else {
            return false
        }
        return changesOnlyTrivia(file)
    }

    /// The entry of `runAllFiles` that is `file`, or nil when there is none.
    /// `Package.swift` also matches a versioned manifest such as
    /// `Package@swift-6.0.swift`. The description of another unit, such as
    /// a local package's manifest, runs everything too, named by its path
    /// from the root (row 88).
    func runAllFile(matching file: String) -> String? {
        let own = self.options.runAllFiles.first { name in
            let path = Paths.resolve(name, against: self.project.root.directory)
            return file == path || (name == "Package.swift" && self.project.root.isDescription(file))
        }
        let described = self.project.units.contains { unit in
            unit.isDescription(file)
        }
        return own ?? (described ? self.relative(file) : nil)
    }

    func owningTarget(of file: String) -> Project.Target? {
        // The target that lists the file as a source, or else the one with the
        // deepest directory that contains it, in the package or in a local
        // package.
        let targets = self.project.allTargets
        let member = targets.first { target in
            target.sources.contains(file)
        }
        let containing = targets.filter { target in
            Paths.isInside(file, target.directory)
        }
        let deepest = containing.max { $0.directory.count < $1.directory.count }
        return member ?? deepest
    }

    func reverseClosure(of changed: Set<String>) -> Set<String> {
        let sourceTargets = self.project.allTargets.filter { target in
            target.kind != .test
        }
        let edges = sourceTargets.flatMap { target in
            target.dependencies.map { dependency in
                (dependency: dependency, dependent: target.name)
            }
        }
        let dependents = Dictionary(grouping: edges, by: \.dependency).mapValues { edges in
            edges.map(\.dependent)
        }
        var result = changed
        var queue = Array(changed)
        while let next = queue.popLast() {
            for dependent in dependents[next] ?? [] {
                if result.insert(dependent).inserted {
                    queue.append(dependent)
                }
            }
        }
        return result
    }

    // MARK: Test targets

    /// What to run in each test target that has something to run, sorted by
    /// target name.
    func testTargetSelections(for changes: Changes, affected: Set<String>) -> [Selection.TestTargetSelection] {
        let moduleNames = affected.compactMap { name in
            self.project.target(named: name)?.moduleName
        }
        let affectedModuleNames = Set(moduleNames)
        let testTargets = self.project.root.targets.filter { target in
            target.kind == .test
        }
        let pinSubgraphs = changes.pins.filter { pin in
            pin.isSubgraph == true
        }.map { pin in
            AmbiguousSubgraph(targets: self.reverseClosure(of: Set(pin.targets)), reason: Self.reason(reaching: pin))
        }
        // A change that may be a plugin's may reach any target (row 32).
        let pluginSubgraphs: [AmbiguousSubgraph] = if changes.pluginFiles.isEmpty {
            []
        } else {
            [
                AmbiguousSubgraph(
                    targets: Set(self.project.allTargets.map(\.name)),
                    reason: Self.reason(pluginFiles: changes.pluginFiles)
                ),
            ]
        }
        let subgraphs = self.ambiguousSubgraphs(among: affected) + pinSubgraphs + pluginSubgraphs
        let selected = testTargets.compactMap { target in
            self.selection(
                for: target,
                changedFiles: changes.testFiles[target.name] ?? [],
                mappedTests: changes.mappedTests[target.name] ?? [],
                pins: changes.pins,
                affectedTargets: affected,
                affectedModules: affectedModuleNames,
                ambiguousSubgraphs: subgraphs
            )
        }
        return selected.sorted { $0.target < $1.target }
    }

    /// `selections` with the suites and tests that the map's tags mark (row
    /// 38): those of `neverSkipTags` always, and those of `alwaysRunTags`
    /// when `selections` run something. Reads every Swift file of every test
    /// target when the map names a tag that applies.
    func includingTagged(in selections: [Selection.TestTargetSelection]) -> [Selection.TestTargetSelection] {
        let map = self.options.testMap
        let neverSkip = map.neverSkipTags.map { tag in
            (tag: tag, key: TestMap.File.CodingKeys.neverSkipTags.rawValue)
        }
        let alwaysRunTags = selections.isEmpty ? [] : map.alwaysRunTags
        let alwaysRun = alwaysRunTags.map { tag in
            (tag: tag, key: TestMap.File.CodingKeys.alwaysRunTags.rawValue)
        }
        let wanted = neverSkip + alwaysRun
        guard !wanted.isEmpty else {
            return selections
        }
        let testTargets = self.project.root.targets.filter { target in
            target.kind == .test
        }
        let included = zip(testTargets, self.swiftFiles(of: testTargets)).compactMap { target, files in
            let selected = selections.first { selection in
                selection.target == target.name
            } ?? Selection.TestTargetSelection(target: target)
            let tagged = Self.tagged(in: files.map(\.facts), by: wanted).filter { test in
                !selected.runs(test.name)
            }
            let selection = tagged.reduce(selected) { selection, test in
                selection.including(test: test.name, reason: "tagged .\(test.tag), which \(test.key) in \(TestMap.fileName) names")
            }
            return selection.reported
        }
        return included.sorted { $0.target < $1.target }
    }

    /// The suites and tests of `facts` that a tag of `wanted` marks, each
    /// with the first of `wanted` that does, sorted by name; one in a suite
    /// that such a tag marks is left out, since the suite runs it.
    static func tagged(
        in facts: [SourceFacts],
        by wanted: [(tag: String, key: String)]
    ) -> [(name: String, tag: String, key: String)] {
        let tags = facts.flatMap(\.tags)
        let marked = tags.compactMap { name, tags -> (name: String, tag: String, key: String)? in
            wanted.first { tags.contains($0.tag) }.map { (name, $0.tag, $0.key) }
        }
        let names = Set(marked.map(\.name))
        let outermost = marked.filter { test in
            let parts = TestName.components(of: test.name, separatedBy: "/")
            return !(1..<max(parts.count, 1)).contains { count in
                names.contains(parts.prefix(count).joined(separator: "/"))
            }
        }
        return outermost.sorted { $0.name < $1.name }
    }

    /// What to run in one test target: the tests the package's map gives a
    /// changed file, the tests in its changed files, and in its other files
    /// that import an affected module. Nil when nothing in it is affected.
    func selection(
        for target: Project.Target,
        changedFiles: [String],
        mappedTests: [Mapping],
        pins: [Selection.ChangedPin],
        affectedTargets: Set<String>,
        affectedModules: Set<String>,
        ambiguousSubgraphs: [AmbiguousSubgraph]
    ) -> Selection.TestTargetSelection? {
        let empty = Selection.TestTargetSelection(target: target)
        let programs = self.programs(of: target, among: affectedTargets)
        let running = programs.reduce(empty) { selection, program in
            selection.runningAll(because: Self.reason(dependingOn: program))
        }
        // A pin's subgraph holds the test targets that use a product.
        let ambiguous = ambiguousSubgraphs.filter { subgraph in
            !subgraph.targets.isDisjoint(with: target.dependencies) || subgraph.targets.contains(target.name)
        }
        let whole = ambiguous.reduce(running) { selection, subgraph in
            selection.runningAll(because: "\(subgraph.reason); running the whole target")
        }
        // A test target that uses a product a pin reaches runs whole.
        let reached = pins.filter { pin in
            pin.isSubgraph != true && pin.targets.contains(target.name)
        }
        let pinned = reached.reduce(whole) { selection, pin in
            selection.runningAll(because: "\(Self.reason(reaching: pin, usedBy: target)); running the whole target")
        }
        let mapped = mappedTests.reduce(pinned) { selection, mapping in
            self.including(mapping, in: selection)
        }
        // The target's files, read once: every importer is one of them, and
        // a changed helper's uses are in them (row 64).
        let changesHelper = changedFiles.contains { file in
            file.hasSuffix(".swift") && self.readFile(file)?.isHelper == true
        }
        let files = !affectedModules.isEmpty || changesHelper ? self.swiftFiles(of: [target]).flatMap { $0 } : []
        let changed = changedFiles.reduce(mapped) { selection, file in
            self.including(changedFile: file, among: files, in: selection)
        }
        let importers = files.filter { file in
            !affectedModules.isEmpty && !changedFiles.contains(file.path)
        }
        let selected = importers.reduce(changed) { selection, file in
            self.including(importer: file, of: affectedModules, among: files, in: selection)
        }
        return selected.reported
    }

    // MARK: Counting tests

    /// `selection` with the count of the test declarations it runs, of all
    /// the test targets' (row 63), the names in the map's `xcTestCases`
    /// that match no class or extension in them (row 71), and the test
    /// files with hidden inputs (row 83). Reads every Swift file of every
    /// test target, so only the outputs that show the count ask for it.
    public func counting(_ selection: Selection) -> Selection {
        let testTargets = self.project.root.targets.filter { target in
            target.kind == .test
        }
        let files = self.swiftFiles(of: testTargets)
        let facts = files.map { files in
            files.map(\.facts)
        }
        let counts = zip(testTargets, facts).map { target, facts in
            let selected = selection.testTargets.first { selected in
                selected.target == target.name
            }
            return Self.testDeclarations(in: facts, runningAll: selection.runAllReason != nil, selected: selected)
        }
        let count = Selection.TestDeclarationCount(
            selected: counts.map(\.selected).reduce(0, +),
            total: counts.map(\.total).reduce(0, +)
        )
        return Selection(
            runAllReason: selection.runAllReason,
            changedModules: selection.changedModules,
            affectedModules: selection.affectedModules,
            affectedProducts: selection.affectedProducts,
            testTargets: selection.testTargets,
            ignoredFiles: selection.ignoredFiles,
            triviaOnlyFiles: selection.triviaOnlyFiles,
            changedPins: selection.changedPins,
            pluginFiles: selection.pluginFiles,
            testDeclarations: count,
            testTime: selection.testTime,
            unusedXCTestCases: self.unusedXCTestCases(in: facts.flatMap { $0 }),
            unusedTags: self.unusedTags(in: facts.flatMap { $0 }),
            hiddenInputs: self.hiddenInputs(in: Array(zip(testTargets, files)), helpers: self.helperFiles(of: testTargets))
        )
    }

    /// The Swift files of each of `targets` that can be read, with what
    /// they hold.
    /// Throws when an entry of the map names a suite or a test that its test
    /// target doesn't declare, which would select nothing without a word
    /// (row 66). Reads the Swift files of the targets the names are in.
    /// - Throws: `TestMapError`, for the first such name.
    public func checkNamedTests() throws {
        let named = self.options.testMap.entries.flatMap(\.tests).compactMap { test in
            test.name.map { (target: test.target, name: $0) }
        }
        let targets = self.project.root.targets.filter { target in
            named.contains { $0.target == target.name }
        }
        for (target, files) in zip(targets, self.swiftFiles(of: targets)) {
            let declared = Self.declaredNames(in: files.map(\.facts))
            let unknown = named.first { test in
                test.target == target.name && !declared.contains(test.name)
            }
            if let unknown {
                throw TestMapError("tests: \"\(target.moduleName).\(unknown.name)\" is no suite or test that \(target.name) declares; name it as swift test list does")
            }
        }
    }

    /// The suites and tests that `facts` declare, as `TestDeclarations.tests`
    /// names them: each test, and each suite its name passes through.
    static func declaredNames(in facts: [SourceFacts]) -> Set<String> {
        let names = facts.flatMap(\.tests).flatMap { test in
            let parts = TestName.components(of: test, separatedBy: "/")
            return (1...parts.count).map { count in
                parts.prefix(count).joined(separator: "/")
            }
        }
        return Set(names)
    }

    func swiftFiles(of targets: [Project.Target]) -> [[(path: String, facts: SourceFacts)]] {
        targets.map { target in
            target.sources.filter { file in
                file.hasSuffix(".swift")
            }.compactMap { file in
                self.readFile(file).map { facts in
                    (path: file, facts: facts)
                }
            }
        }
    }

    /// `selection` with the time its tests took in `timings`, a recorded
    /// run's, of all the test targets' tests there (row 84). A test the
    /// timings list whose module is no test target of the package's is left
    /// out of both, and so is one whose test target the package has no
    /// longer.
    public func timing(_ selection: Selection, with timings: TestTimings) -> Selection {
        // The test targets by their module's name, which SwiftPM keeps
        // unique.
        var targets: [String: String] = [:]
        for target in self.project.root.targets where target.kind == .test {
            targets[target.moduleName] = target.name
        }
        let timed = timings.cases.compactMap { test in
            targets[test.module].map { target in
                (test: test, target: target)
            }
        }
        let cases = timed.map(\.test)
        let selected = timed.filter { test, target in
            Self.selects(selection, test, target: target)
        }.map(\.test)
        // In milliseconds, as the timings are measured.
        func rounded(_ seconds: Double) -> Double {
            (seconds * 1000).rounded() / 1000
        }
        let time = Selection.TestTime(
            selected: rounded(selected.map(\.seconds).reduce(0, +)),
            total: rounded(cases.map(\.seconds).reduce(0, +)),
            timedTests: cases.count,
            untimed: Self.untimed(selection, among: cases, targets: targets)
        )
        return selection.with(testTime: time)
    }

    /// True when `selection` runs `test`, of the test target `target`.
    static func selects(_ selection: Selection, _ test: TestTimings.Case, target: String) -> Bool {
        guard selection.runAllReason == nil else {
            return true
        }
        guard let selected = selection.testTargets.first(where: { $0.target == target }) else {
            return false
        }
        guard !selected.all else {
            return true
        }
        guard let type = test.topLevelType else {
            return selected.functions.contains(test.function)
        }
        return selected.types.contains(type) || Self.names(test.testName, among: selected.tests ?? [])
    }

    /// How many of what `selection` runs, a whole test target, a type or a
    /// free function, `cases` hold no time for.
    static func untimed(_ selection: Selection, among cases: [TestTimings.Case], targets: [String: String]) -> Int {
        guard selection.runAllReason == nil else {
            return 0
        }
        return selection.testTargets.map { selected in
            let inTarget = cases.filter { targets[$0.module] == selected.target }
            guard !selected.all else {
                return inTarget.isEmpty ? 1 : 0
            }
            let types = selected.types.filter { type in
                !inTarget.contains { $0.topLevelType == type }
            }
            let functions = selected.functions.filter { function in
                !inTarget.contains { $0.topLevelType == nil && $0.function == function }
            }
            let tests = (selected.tests ?? []).filter { name in
                !inTarget.contains { Self.names($0.testName, among: [name]) }
            }
            return types.count + functions.count + tests.count
        }.reduce(0, +)
    }

    /// The test files of `files`, each with its test target, that use a
    /// macro giving their own path, as `SourceFacts.pathMacros` says (row
    /// 83), or reach one through a declaration of another file of `files`
    /// or of `helpers`, the files of the targets the test targets depend on
    /// (row 91), and that no entry of the map names, by the file or by its
    /// whole target; nil when there are none. Each is named relative to the
    /// package's root.
    func hiddenInputs(
        in files: [(target: Project.Target, files: [(path: String, facts: SourceFacts)])],
        helpers: [(path: String, facts: SourceFacts)]
    ) -> [Selection.HiddenInput]? {
        let tests = self.options.testMap.entries.flatMap(\.tests)
        let all = files.flatMap(\.files) + helpers
        let reached = Self.reached(through: all)
        let macros = all.reduce(into: [String: [String]]()) { macros, file in
            macros[file.path, default: []] += file.facts.declarations.flatMap(\.pathMacros)
        }
        let inputs = files.flatMap { target, files in
            files.filter { file in
                !tests.contains { test in
                    test.target == target.name && (test.file == nil || test.file == file.path)
                }
            }.compactMap { file in
                self.hiddenInput(file, reached: reached, macros: macros)
            }
        }
        return inputs.isEmpty ? nil : inputs
    }

    /// `file` as a test file with hidden inputs: the macros it uses itself,
    /// then those of the files it reaches one through, as `reached` gives
    /// them by name and `macros` by file; nil when it has none.
    func hiddenInput(
        _ file: (path: String, facts: SourceFacts),
        reached: [String: Set<String>],
        macros: [String: [String]]
    ) -> Selection.HiddenInput? {
        let uses = file.facts.declarations.reduce(into: Set<String>()) { uses, declaration in
            uses.formUnion(declaration.uses)
        }
        let through = uses.reduce(into: Set<String>()) { files, name in
            files.formUnion(reached[name] ?? [])
        }.subtracting([file.path]).sorted()
        let found = file.facts.pathMacros + through.compactMap { macros[$0] }.flatMap { $0 }
        let unique = found.enumerated().filter { index, macro in
            found.firstIndex(of: macro) == index
        }.map(\.element)
        guard !unique.isEmpty else {
            return nil
        }
        return Selection.HiddenInput(
            file: self.relative(file.path),
            macros: unique,
            through: through.isEmpty ? nil : through.map(self.relative)
        )
    }

    /// For each name of a declaration among `files` that holds a macro
    /// giving its file's path, or that uses such a name, directly or not,
    /// the files whose declarations hold the macros it leads to (row 91).
    /// Names are matched alone, as a scanner gives them, and each
    /// declaration is judged by itself, not by its file.
    static func reached(through files: [(path: String, facts: SourceFacts)]) -> [String: Set<String>] {
        let seed = files.reduce(into: [String: Set<String>]()) { reached, file in
            for declaration in file.facts.declarations where !declaration.pathMacros.isEmpty {
                for name in declaration.names {
                    reached[name, default: []].insert(file.path)
                }
            }
        }
        return Self.reached(from: seed, through: files.flatMap(\.facts.declarations))
    }

    /// `reached` with the names of each of `declarations` that uses a name
    /// it holds, leading to the same files, until no name leads further.
    static func reached(from reached: [String: Set<String>], through declarations: [NamedDeclaration]) -> [String: Set<String>] {
        let next = declarations.reduce(into: reached) { next, declaration in
            let files = declaration.uses.reduce(into: Set<String>()) { files, name in
                files.formUnion(reached[name] ?? [])
            }
            for name in declaration.names where !files.isEmpty {
                next[name, default: []].formUnion(files)
            }
        }
        return next == reached ? reached : Self.reached(from: next, through: declarations)
    }

    /// The Swift files of the targets that `targets` depend on, directly or
    /// not, in any unit, but for test targets, whose declarations a test may
    /// reach a macro through (row 91).
    func helperFiles(of targets: [Project.Target]) -> [(path: String, facts: SourceFacts)] {
        let names = self.dependencyClosure(of: Set(targets.flatMap(\.dependencies)))
        let helpers = names.sorted().compactMap(self.project.target(named:)).filter { target in
            target.kind != .test
        }
        return self.swiftFiles(of: helpers).flatMap { $0 }
    }

    /// `names` with the names of the targets they depend on, directly or not.
    func dependencyClosure(of names: Set<String>) -> Set<String> {
        let next = names.union(names.compactMap(self.project.target(named:)).flatMap(\.dependencies))
        return next == names ? names : self.dependencyClosure(of: next)
    }

    /// `selection` with the paths of the map that match none of
    /// `trackedFiles`, the files git tracks, relative to `top`, the top level
    /// of its working tree, and none of `changedFiles`, absolute paths that
    /// hold the change's untracked and deleted files (row 77). Lists files,
    /// so only the outputs that show the report ask for it.
    public func checkingPaths(_ selection: Selection, trackedFiles: [String], in top: String, changedFiles: [String]) -> Selection {
        let base = Paths.normalize(top)
        let changed = changedFiles.map { file in
            Paths.relative(Paths.normalize(file), to: base)
        }
        let files = trackedFiles + changed.filter { file in
            !file.hasPrefix("../")
        }
        return Selection(
            runAllReason: selection.runAllReason,
            changedModules: selection.changedModules,
            affectedModules: selection.affectedModules,
            affectedProducts: selection.affectedProducts,
            testTargets: selection.testTargets,
            ignoredFiles: selection.ignoredFiles,
            triviaOnlyFiles: selection.triviaOnlyFiles,
            changedPins: selection.changedPins,
            pluginFiles: selection.pluginFiles,
            testDeclarations: selection.testDeclarations,
            testTime: selection.testTime,
            unusedXCTestCases: selection.unusedXCTestCases,
            unusedTags: selection.unusedTags,
            hiddenInputs: selection.hiddenInputs,
            unmatchedPaths: self.options.testMap.unmatchedPaths(among: files, relativeTo: base)
        )
    }

    // MARK: Checking the project

    /// What `--check` finds in the project, whatever changed, with
    /// `source`, what read it (row 89): its units, each dependency that
    /// can't be told for sure, with its subgraph and the test targets that
    /// run whole when a change reaches it, the names of the map's
    /// `xcTestCases` that match no test type, and the test files with hidden
    /// inputs. The map's paths are left unchecked, as nil, unless the map
    /// has none: `checkingPaths(_:trackedFiles:in:)` checks them.
    public func check(source: String) -> Check {
        let units = ([self.project.root] + self.project.units).map { unit in
            Check.Unit(
                name: unit.name,
                kind: unit.kind.rawValue,
                directory: Paths.relative(unit.directory, to: self.project.root.directory),
                targets: unit.targets.map(\.name)
            )
        }
        let testTargets = self.project.root.targets.filter { target in
            target.kind == .test
        }
        let ambiguities = self.project.allAmbiguities.map { ambiguity in
            let subgraph = self.reverseClosure(of: [ambiguity.target])
            let running = testTargets.filter { target in
                !subgraph.isDisjoint(with: target.dependencies)
            }
            return Check.Ambiguity(
                target: ambiguity.target,
                candidates: ambiguity.candidates,
                reason: ambiguity.reason,
                subgraph: subgraph.sorted(),
                testTargets: running.map(\.name).sorted()
            )
        }
        let files = self.swiftFiles(of: testTargets)
        return Check(
            source: source,
            units: units,
            ambiguities: ambiguities,
            unmatchedPaths: self.options.testMap.hasPaths ? nil : [],
            unusedXCTestCases: self.unusedXCTestCases(in: files.flatMap { $0 }.map(\.facts)) ?? [],
            unusedTags: self.unusedTags(in: files.flatMap { $0 }.map(\.facts)),
            hiddenInputs: self.hiddenInputs(in: Array(zip(testTargets, files)), helpers: self.helperFiles(of: testTargets)) ?? []
        )
    }

    /// `check` with the paths of the map that match none of `trackedFiles`,
    /// the files git tracks, relative to `top`, the top level of its working
    /// tree.
    public func checkingPaths(_ check: Check, trackedFiles: [String], in top: String) -> Check {
        let unmatched = self.options.testMap.unmatchedPaths(among: trackedFiles, relativeTo: Paths.normalize(top))
        return check.with(unmatchedPaths: unmatched ?? [])
    }

    /// The names in the map's `xcTestCases` that match no class, superclass
    /// or extension that `facts` hold, or nil when every one does.
    func unusedXCTestCases(in facts: [SourceFacts]) -> [String]? {
        let types = facts.flatMap(\.xcTestTypes)
        let names = types.flatMap { type in
            [type.name] + (type.superclass.map { [$0] } ?? [])
        }
        let unused = self.options.testMap.xcTestCases.patterns.filter { pattern in
            !names.contains { name in
                XCTestCases([pattern]).pattern(matching: name) != nil
            }
        }
        return unused.isEmpty ? nil : unused
    }

    /// The tags in the map's `alwaysRunTags` and `neverSkipTags` that mark
    /// no suite or test that `facts` hold, in the map's order, or nil when
    /// every one marks one (row 38).
    func unusedTags(in facts: [SourceFacts]) -> [String]? {
        let used = Set(facts.flatMap { $0.tags.values.flatMap { $0 } })
        let named = self.options.testMap.alwaysRunTags + self.options.testMap.neverSkipTags
        let unused = named.filter { tag in
            !used.contains(tag)
        }
        return unused.isEmpty ? nil : unused
    }

    /// How many tests a test target declares, in `facts`, those of its
    /// Swift files, and how many of them run: all when everything runs, none
    /// when `selected` is nil, else those in its types, in every file of the
    /// target, and its free functions.
    static func testDeclarations(
        in facts: [SourceFacts],
        runningAll: Bool,
        selected: Selection.TestTargetSelection?
    ) -> Selection.TestDeclarationCount {
        let total = facts.map(\.testCount).reduce(0, +)
        guard !runningAll, !(selected?.all ?? false) else {
            return Selection.TestDeclarationCount(selected: total, total: total)
        }
        let types = selected?.types ?? []
        let functions = selected?.functions ?? []
        let inTypes = facts.flatMap { file in
            types.compactMap { type in
                file.testCounts[type]
            }
        }
        let free = facts.flatMap(\.freeTestFunctions).filter(functions.contains)
        // A single test, or one of a nested suite, outside the types that run
        // whole (row 66).
        let single = facts.flatMap(\.tests).filter { test in
            let parts = TestName.components(of: test, separatedBy: "/")
            return parts.count > 1 && !types.contains(parts[0]) && Self.names(test, among: selected?.tests ?? [])
        }
        return Selection.TestDeclarationCount(selected: inTypes.reduce(free.count + single.count, +), total: total)
    }

    /// True when `test`, as `TestDeclarations.tests` names it, is one of
    /// `names`, or in a suite one of them names (row 66).
    static func names(_ test: String, among names: [String]) -> Bool {
        names.contains { name in
            test == name || test.hasPrefix(name + "/")
        }
    }

    /// The affected targets among `target`'s dependencies that its tests can
    /// run as programs of their own, without importing them: a change to
    /// one of them reaches the tests through no import (row 54).
    func programs(of target: Project.Target, among affected: Set<String>) -> [Project.Target] {
        let dependencies = target.dependencies.compactMap(self.project.target(named:))
        return dependencies.filter { dependency in
            dependency.runsOnItsOwn && affected.contains(dependency.name)
        }
    }

    /// The subgraphs of the project's targets that the change reaches through
    /// a dependency that can't be told for sure: the ambiguous target and
    /// every target that depends on it, directly or not, each with why. A test
    /// target that depends on one runs whole (row 88).
    func ambiguousSubgraphs(among affected: Set<String>) -> [AmbiguousSubgraph] {
        let reached = self.project.allAmbiguities.filter { ambiguity in
            !affected.isDisjoint(with: ambiguity.candidates)
        }
        return reached.map { ambiguity in
            AmbiguousSubgraph(targets: self.reverseClosure(of: [ambiguity.target]), reason: ambiguity.reason)
        }
    }

    /// Why a change to `Package.resolved` runs every test when what it did
    /// to the pins isn't known (row 33).
    static func reason(changed change: ResolvedPins.Change?) -> String {
        let unknown = if case .unknown(let reason) = change { ", and \(reason)" } else { "" }
        return "\(Self.resolvedFile) changed\(unknown)"
    }

    /// Why the subgraph of a pin that reaches no target for sure runs (row
    /// 33).
    static func reason(reaching pin: Selection.ChangedPin) -> String {
        "\(Self.resolvedFile) changed the pin of \(pin.package), and the model doesn't give what packages depend on, so which of the targets that use another package's products it reaches is unknown"
    }

    /// Why every test target runs whole when `files` change, in a model that
    /// doesn't list plugins (row 32).
    static func reason(pluginFiles files: [String]) -> String {
        let subject = files.count == 1 ? "\(files[0]) may be" : "\(files.joined(separator: ", ")) may each be"
        return "\(subject) a build-tool plugin's or its tool's, and the model doesn't list which targets use plugins"
    }

    /// Why `target` runs because it uses a product that `pin` reaches.
    static func reason(reaching pin: Selection.ChangedPin, usedBy target: Project.Target) -> String {
        let uses = target.packageProducts.filter { product in
            product.package == pin.package || product.reaches?.contains(pin.package) == true
        }
        let names = uses.map(\.name).joined(separator: ", ")
        return "\(Self.resolvedFile) changed the pin of \(pin.package), which the target uses through \(names)"
    }

    /// Why a test target runs whole because it depends on `program`.
    static func reason(dependingOn program: Project.Target) -> String {
        let kind = program.kind == .executable ? "an executable target" : "a target of a dynamic library"
        return "depends on \(program.name), \(kind) the change affects; running the whole target"
    }

    /// The selection with what the package's map gives a changed file: the
    /// whole target, or a test file's tests, or the whole target when that
    /// file declares no tests or can't be read. A test file that declares
    /// helpers beside its tests runs its own tests, unlike a changed one:
    /// the file didn't change, the map names it for its tests, and tests in
    /// other files that reach the mapped paths through its helper need an
    /// entry of their own (row 79).
    func including(_ mapping: Mapping, in selection: Selection.TestTargetSelection) -> Selection.TestTargetSelection {
        let reason = "\(mapping.changedFile) changed, which \(TestMap.fileName) maps with \"\(mapping.pattern)\" to"
        if let name = mapping.test.name {
            return selection.including(test: name, reason: "\(reason) it")
        }
        guard let file = mapping.test.file else {
            return selection.runningAll(because: "\(reason) the whole target")
        }
        let relative = self.relative(file)
        guard let facts = self.readFile(file) else {
            return selection.runningAll(because: "\(reason) \(relative), which can't be read; running the whole target")
        }
        guard facts.declaresTests else {
            return selection.runningAll(because: "\(reason) \(relative), a helper\(Self.xcTestHint(facts)); running the whole target")
        }
        return selection.including(facts, from: relative, reason: "\(reason) it")
    }

    /// The selection with what a changed file in its test target runs: the
    /// file's own tests, or the whole target for a resource. A file that
    /// declares helpers, beside its tests or alone, also runs the tests of
    /// the files among `files`, its target's, that use them (row 64).
    /// - Other files' tests may call the helper (row 60).
    func including(
        changedFile file: String,
        among files: [(path: String, facts: SourceFacts)],
        in selection: Selection.TestTargetSelection
    ) -> Selection.TestTargetSelection {
        let relative = self.relative(file)
        guard file.hasSuffix(".swift") else {
            return selection.runningAll(because: "\(relative): non-Swift file changed (resource or fixture)")
        }
        guard let facts = self.readFile(file) else {
            // A deleted file, whose tests are gone, so it adds nothing to run.
            return selection.adding(reason: "\(relative): deleted")
        }
        let kind = facts.declaresTests ? "test file with helpers" : "helper file"
        guard !facts.isHelper else {
            return self.including(usersOf: (path: file, facts: facts), why: "\(kind) changed", among: files, in: selection)
        }
        return selection.including(facts, from: relative, reason: "test file changed")
    }

    /// The selection with what an unchanged test file runs when it imports an
    /// affected module: the file's tests, and for a file that declares
    /// helpers, those of the files among `files` that use them (row 64).
    func including(
        importer file: (path: String, facts: SourceFacts),
        of affectedModules: Set<String>,
        among files: [(path: String, facts: SourceFacts)],
        in selection: Selection.TestTargetSelection
    ) -> Selection.TestTargetSelection {
        let hits = file.facts.imports.intersection(affectedModules)
        guard !hits.isEmpty else {
            return selection
        }
        let modules = hits.sorted().joined(separator: ", ")
        let kind = file.facts.declaresTests ? "test file with helpers" : "helper"
        guard !file.facts.isHelper else {
            // - A helper importing an affected module may change the tests
            //   that use it.
            return self.including(usersOf: file, why: "\(kind) imports \(modules)", among: files, in: selection)
        }
        return selection.including(file.facts, from: self.relative(file.path), reason: "imports \(modules)")
    }

    /// The selection with what `file`, which declares helpers, runs for
    /// `why`, a change to it or to a module it imports: its own tests, and
    /// those of the test files among `files`, its target's, that use a name
    /// it declares, directly or through a declaration of theirs that does,
    /// as row 91 follows names (row 64). The whole target when a name can't
    /// lead to every use, as `blocker(in:of:among:)` says, when the file
    /// declares a conformance, as `conformance(declaredIn:)` says (row 94),
    /// when the scanner found no declarations in it, or when it has `test…()`
    /// methods that XCTest runs only if the map says so (row 71).
    func including(
        usersOf file: (path: String, facts: SourceFacts),
        why: String,
        among files: [(path: String, facts: SourceFacts)],
        in selection: Selection.TestTargetSelection
    ) -> Selection.TestTargetSelection {
        let relative = self.relative(file.path)
        let hint = Self.xcTestHint(file.facts)
        guard hint.isEmpty else {
            return selection.runningAll(because: "\(relative): \(why)\(hint)")
        }
        if let conformance = Self.conformance(declaredIn: file.facts) {
            return selection.runningAll(because: "\(relative): \(why); it \(conformance), which code can use without naming it; running the whole target")
        }
        guard !file.facts.declarations.isEmpty else {
            // - A scanner that finds no declarations gives no names to
            //   follow, and a file of helpers declares some.
            return selection.runningAll(because: "\(relative): \(why); no declarations found to follow, running the whole target")
        }
        let reach = Self.reach(of: file, through: files.filter { $0.path != file.path })
        if let blocker = self.blocker(in: reach, of: file.path, among: files) {
            return selection.runningAll(because: "\(relative): \(why); \(blocker); running the whole target")
        }
        let own = if file.facts.declaresTests {
            selection.including(file.facts, from: relative, reason: why)
        } else {
            selection.adding(reason: "\(relative): \(why)")
        }
        return reach.users.reduce(own) { selection, user in
            let verb = user.names.count == 1 ? "leads" : "lead"
            let reason = "uses \(Self.listed(user.names)), which \(verb) to \(relative)"
            return selection.including(user.file.facts, from: self.relative(user.file.path), reason: reason)
        }
    }

    /// What `file` reaches through `others`, the other files of its target:
    /// its own declarations, and every declaration of theirs that uses a name
    /// of one it reaches, until none reaches further; and the test files
    /// among them that hold one, each with the names it uses that another
    /// of those declarations declares: a name it declares alone leads only
    /// back to itself (row 64).
    static func reach(of file: (path: String, facts: SourceFacts), through others: [(path: String, facts: SourceFacts)]) -> Reach {
        let seed = file.facts.declarations.flatMap(\.names).reduce(into: [String: Set<String>]()) { seed, name in
            seed[name, default: []].insert(file.path)
        }
        let names = Set(Self.reached(from: seed, through: others.flatMap(\.facts.declarations)).keys)
        let reached = others.flatMap { other in
            other.facts.declarations.filter { declaration in
                !declaration.uses.isDisjoint(with: names)
            }.map { declaration in
                (file: other, declaration: declaration)
            }
        }
        let declarations = file.facts.declarations.map { declaration in
            (file: file, declaration: declaration)
        } + reached
        let users = others.compactMap { other -> Reach.User? in
            let elsewhere = declarations.filter { $0.file.path != other.path }.flatMap(\.declaration.names)
            let used = other.facts.declarations.reduce(into: Set<String>()) { used, declaration in
                used.formUnion(declaration.uses.intersection(elsewhere))
            }
            guard other.facts.declaresTests, !used.isEmpty else {
                return nil
            }
            return Reach.User(file: other, names: used.sorted())
        }
        return Reach(declarations: declarations, users: users)
    }

    /// Why names can't lead from `path`'s file to every use of what it
    /// reaches, as `reach` gives it, or nil when they can (row 64). A
    /// declaration it reaches holds what code can use without naming it, or
    /// extends a type it doesn't declare that a file among `files` gives a
    /// conformance, whose requirements code calls without naming the members
    /// that meet them; or a file it reaches has `test…()` methods that XCTest
    /// runs only if the map says so (row 71).
    func blocker(in reach: Reach, of path: String, among files: [(path: String, facts: SourceFacts)]) -> String? {
        let conformances = Self.conformances(in: files)
        let place = { (file: String) in
            file == path ? "it" : "\(self.relative(file)), which it reaches,"
        }
        let declared = reach.declarations.lazy.compactMap { file, declaration in
            self.blocker(declaration, declaring: file.facts.typeHeaders, conformances: conformances).map { why in
                "\(place(file.path)) \(why)"
            }
        }
        let reached = reach.declarations.lazy.map(\.file).filter { file in
            file.path != path
        }
        let hinted = reached.compactMap { file in
            let hint = Self.xcTestHint(file.facts)
            return hint.isEmpty ? nil : "\(place(file.path)) is a helper\(hint)"
        }
        return declared.first ?? hinted.first
    }

    /// Why names can't lead to every use of `declaration`, in a file whose
    /// types and extensions `headers` give, where `conformances` gives the
    /// files that give types a conformance; nil when they can (row 64).
    func blocker(_ declaration: NamedDeclaration, declaring headers: [TypeHeader], conformances: [String: String]) -> String? {
        guard declaration.unnamedUses.isEmpty else {
            return "declares \(Self.phrase(declaration.unnamedUses[0])), which code can use without naming it"
        }
        let declared = headers.filter { $0.kind != .extension }.map(\.name)
        guard let type = declaration.extended, !declared.contains(type), let conforming = conformances[type] else {
            return nil
        }
        return "extends \(type), which \(self.relative(conforming)) gives a conformance whose requirements code can call without naming them"
    }

    /// The first conformance that an extension in the file of `facts` gives
    /// a type the file doesn't declare, as "declares a conformance of
    /// Picture to Equatable", or nil when it gives none (row 94). Code that
    /// uses it, as `==` or a generic function does, names nothing the file
    /// declares, so a change to it can't be followed by name. A type the
    /// file declares is followed by its own name.
    static func conformance(declaredIn facts: SourceFacts) -> String? {
        let declared = Set(facts.typeHeaders.filter { $0.kind != .extension }.map(\.name))
        let header = facts.typeHeaders.first { header in
            header.kind == .extension && !header.inherits.isEmpty && !declared.contains(header.name)
        }
        return header.map { header in
            "declares a conformance of \(header.name) to \(Self.listed(header.inherits))"
        }
    }

    /// For each type that a file among `files` gives a conformance, the
    /// first such file: a type declared or extended with protocols in its
    /// inheritance clause, and those protocols (row 64). A class's first
    /// entry is its superclass when it names `XCTestCase` or a class of
    /// `files`; it counts too when protocols follow it, since members of an
    /// extension of it may meet their requirements, and alone it is no
    /// conformance.
    static func conformances(in files: [(path: String, facts: SourceFacts)]) -> [String: String] {
        let headers = files.flatMap { file in
            file.facts.typeHeaders.map { header in
                (path: file.path, header: header)
            }
        }
        let classes = Set(headers.filter { $0.header.kind == .class }.map(\.header.name)).union(["XCTestCase"])
        return headers.reduce(into: [String: String]()) { conformances, entry in
            let first = entry.header.inherits.first
            let superclass = entry.header.kind == .class ? first.flatMap { classes.contains($0) ? $0 : nil } : nil
            let protocols = superclass == nil ? entry.header.inherits : Array(entry.header.inherits.dropFirst())
            guard !protocols.isEmpty else {
                return
            }
            for type in [entry.header.name] + protocols + (superclass.map { [$0] } ?? []) where conformances[type] == nil {
                conformances[type] = entry.path
            }
        }
    }

    /// `use` as `--explain` names it: "the operator ==", "a subscript".
    static func phrase(_ use: UnnamedUse) -> String {
        switch use {
        case .operator(let spelling):
            "the operator \(spelling)"
        case .precedenceGroup(let name):
            "the precedence group \(name)"
        case .subscript:
            "a subscript"
        case .callAsFunction:
            "callAsFunction"
        case .override(let name):
            "an override of \(name)"
        }
    }

    /// Names as a reason lists them: the first three, then how many more.
    static func listed(_ names: [String]) -> String {
        let shown = names.prefix(3).joined(separator: ", ")
        return names.count > 3 ? "\(shown) and \(names.count - 3) more" : shown
    }

    /// What the map would need to take a helper's `test…()` methods for
    /// tests, which narrows what it runs: "; XCTest runs the test…()
    /// methods of `Type` only if .affected-tests.json's xcTestCases names
    /// it or its superclass, `Base`", or "" when no class or extension of
    /// the file has such methods (row 71).
    static func xcTestHint(_ facts: SourceFacts) -> String {
        let type = facts.xcTestTypes.first { type in
            type.testMethods > 0 && !type.isTestCase
        }
        guard let type else {
            return ""
        }
        let superclass = type.superclass.map { superclass in
            " or its superclass, \(superclass)"
        }
        return "; its test…() methods in \(type.name) run as tests only if .affected-tests.json's xcTestCases names \(type.name)\(superclass ?? "")"
    }

    // MARK: Paths

    func relative(_ file: String) -> String {
        Paths.relative(file, to: self.project.root.directory)
    }

    /// The root's file of resolved versions, whose pins a change may move
    /// (row 33).
    static let resolvedFile = "Package.resolved"

    public let project: Project.Model
    public let options: Options
    /// Reads a file; injectable for tests.
    public let readFile: @Sendable (String) -> SourceFacts?
}


/// The result of selecting tests for a set of changed files.
public struct Selection: Codable, Equatable, Sendable {
    public struct TestTargetSelection: Codable, Equatable, Sendable {
        public init(
            target: String,
            moduleName: String,
            all: Bool,
            types: [String],
            functions: [String],
            tests: [String]? = nil,
            reasons: [String]
        ) {
            self.target = target
            self.moduleName = moduleName
            self.all = all
            self.types = types
            self.functions = functions
            self.tests = tests
            self.reasons = reasons
        }

        public let target: String
        public let moduleName: String
        /// True when every test in the target must run.
        public let all: Bool
        /// Top-level types (suites / XCTestCase classes) to run, when `all` is false.
        public let types: [String]
        /// Top-level `@Test` functions to run, when `all` is false.
        public let functions: [String]
        /// Single tests and nested suites to run, when `all` is false, each
        /// as `swift test list` names it within the module, such as
        /// `OutputTests/hardCase()`, which the map names (row 66); nil when
        /// there are none, and left out of the JSON then.
        public let tests: [String]?
        /// Why this target was selected, one line per reason.
        public let reasons: [String]
    }

    /// How many tests the test targets declare, and how many of them a
    /// selection runs (row 63). Counted from the declarations: a
    /// parameterized test counts once, however many arguments it runs with.
    /// A test file that uses a macro giving its own path, which it may use
    /// to read files that no import shows, and that no entry of the map
    /// names (row 83); itself, or through a declaration of another file
    /// that it uses (row 91).
    public struct HiddenInput: Codable, Equatable, Sendable {
        public init(file: String, macros: [String], through: [String]? = nil) {
            self.file = file
            self.macros = macros
            self.through = through
        }

        /// The file, relative to the package's root.
        public let file: String
        /// The macros it uses: `#filePath`, `#file` or both, itself or
        /// through another file.
        public let macros: [String]
        /// The files it reaches a macro through, by a declaration of theirs
        /// that holds one, or that uses one that does, directly or not;
        /// relative to the package's root, and nil when it uses the macros
        /// only itself (row 91).
        public let through: [String]?
    }

    /// How long the tests a selection runs took in a recorded run, and all
    /// of them, in seconds, summed over each test's time (row 84). A
    /// parallel run's times include waiting, so their sum exceeds the run's.
    public struct TestTime: Codable, Equatable, Sendable {
        public init(selected: Double, total: Double, timedTests: Int, untimed: Int) {
            self.selected = selected
            self.total = total
            self.timedTests = timedTests
            self.untimed = untimed
        }

        /// The selected tests' time.
        public let selected: Double
        /// Every test's time.
        public let total: Double
        /// How many tests of the package's test targets the timings list.
        public let timedTests: Int
        /// How many of what the selection runs, a whole test target, a type
        /// or a free function, the timings hold no time for.
        public let untimed: Int
    }

    /// A pin that a changed `Package.resolved` added, removed or moved, with
    /// the targets it reaches (row 33).
    public struct ChangedPin: Codable, Equatable, Sendable {
        public init(package: String, targets: [String], isSubgraph: Bool? = nil) {
            self.package = package
            self.targets = targets
            self.isSubgraph = isSubgraph
        }

        /// The package's identity, as `Package.resolved` names its pin.
        public let package: String
        /// The targets that use a product of the package, or of a package
        /// that depends on it, sorted; every target that uses another
        /// package's product when `isSubgraph` is true.
        public let targets: [String]
        /// True when the model doesn't give each product's package and what
        /// that package depends on, so the pin may reach any of `targets`,
        /// and their subgraph runs, as an ambiguous dependency's does (row
        /// 96); nil otherwise, and left out of the JSON then.
        public let isSubgraph: Bool?
    }

    public struct TestDeclarationCount: Codable, Equatable, Sendable {
        public init(selected: Int, total: Int) {
            self.selected = selected
            self.total = total
        }

        public let selected: Int
        public let total: Int
    }

    public init(
        runAllReason: String?,
        changedModules: [String],
        affectedModules: [String],
        affectedProducts: [String] = [],
        testTargets: [TestTargetSelection],
        ignoredFiles: [String],
        triviaOnlyFiles: [String]? = nil,
        changedPins: [ChangedPin]? = nil,
        pluginFiles: [String]? = nil,
        testDeclarations: TestDeclarationCount? = nil,
        testTime: TestTime? = nil,
        unusedXCTestCases: [String]? = nil,
        unusedTags: [String]? = nil,
        hiddenInputs: [HiddenInput]? = nil,
        unmatchedPaths: [String]? = nil
    ) {
        self.runAllReason = runAllReason
        self.changedModules = changedModules
        self.affectedModules = affectedModules
        self.affectedProducts = affectedProducts
        self.testTargets = testTargets
        self.ignoredFiles = ignoredFiles
        self.triviaOnlyFiles = triviaOnlyFiles
        self.changedPins = changedPins
        self.pluginFiles = pluginFiles
        self.testDeclarations = testDeclarations
        self.testTime = testTime
        self.unusedXCTestCases = unusedXCTestCases
        self.unusedTags = unusedTags
        self.hiddenInputs = hiddenInputs
        self.unmatchedPaths = unmatchedPaths
    }

    /// The selection with `testTime`, and the rest as it is.
    func with(testTime: TestTime) -> Selection {
        Selection(
            runAllReason: self.runAllReason,
            changedModules: self.changedModules,
            affectedModules: self.affectedModules,
            affectedProducts: self.affectedProducts,
            testTargets: self.testTargets,
            ignoredFiles: self.ignoredFiles,
            triviaOnlyFiles: self.triviaOnlyFiles,
            changedPins: self.changedPins,
            pluginFiles: self.pluginFiles,
            testDeclarations: self.testDeclarations,
            testTime: testTime,
            unusedXCTestCases: self.unusedXCTestCases,
            unusedTags: self.unusedTags,
            hiddenInputs: self.hiddenInputs,
            unmatchedPaths: self.unmatchedPaths
        )
    }

    /// Set when the whole test suite must run; the reason why.
    public let runAllReason: String?
    /// Source (non-test) targets whose code changed.
    public let changedModules: [String]
    /// Changed modules plus every target that depends on them, transitively.
    public let affectedModules: [String]
    /// The package's products that the change reaches, in the order the
    /// package lists them: every one when every test runs, or every test
    /// target runs whole for a file that may be a build-tool plugin's;
    /// otherwise each with a target among `affectedModules` (row 98). A
    /// runner builds an app when a product it links is among them.
    public let affectedProducts: [String]
    /// Test targets with something to run, sorted by name.
    public let testTargets: [TestTargetSelection]
    /// Changed files that belong to no target and were ignored, but for
    /// those the map's `unaffectedPaths` names, which are left out.
    public let ignoredFiles: [String]
    /// Changed Swift files of the targets whose change touches only comments
    /// and white space, which were left out unless every test runs; nil when
    /// there are none, and left out of the JSON then (row 62).
    public let triviaOnlyFiles: [String]?
    /// The pins that a changed `Package.resolved` added, removed or moved,
    /// with the targets each reaches; nil when there are none, or every
    /// test runs, and left out of the JSON then (row 33).
    public let changedPins: [ChangedPin]?
    /// The changed files, relative to the package root, that may be a
    /// build-tool plugin's or its tool's, in a model that doesn't list
    /// plugins, as the plugin's doesn't; every test target runs whole. Nil
    /// when there are none, or every test runs, and left out of the JSON
    /// then (row 32).
    public let pluginFiles: [String]?
    /// How many test declarations the selection runs, of the package's;
    /// nil until `Selector.counting(_:)` counts them.
    public let testDeclarations: TestDeclarationCount?
    /// How long the selection's tests took in a recorded run, of all the
    /// tests there; nil until `Selector.timing(_:with:)` sums them (row 84).
    public let testTime: TestTime?
    /// The names in the map's `xcTestCases` that match no class, superclass
    /// or extension of the test targets; nil when every one does, or until
    /// `Selector.counting(_:)` looks (row 71).
    public let unusedXCTestCases: [String]?
    /// The tags in the map's `alwaysRunTags` and `neverSkipTags` that mark
    /// no suite or test of the test targets; nil when every one does, or
    /// until `Selector.counting(_:)` looks (row 38).
    public let unusedTags: [String]?
    /// The test files that use `#filePath` or `#file`, and that no entry of
    /// the map names; nil when there are none, or until
    /// `Selector.counting(_:)` looks (row 83).
    public let hiddenInputs: [HiddenInput]?
    /// The paths of the map, as it writes them, that match no file git
    /// tracks and no changed file; nil when every one does, or until
    /// `Selector.checkingPaths(_:trackedFiles:in:changedFiles:)` looks
    /// (row 77).
    public let unmatchedPaths: [String]?

    public var runsNothing: Bool {
        self.runAllReason == nil && self.testTargets.isEmpty
    }
}


extension Selector {
    /// A subgraph of the project's targets that a change reaches through an
    /// ambiguous dependency: the ambiguous target and the targets that depend
    /// on it, directly or not.
    /// What a file that declares helpers reaches through the other files of
    /// its target, as `Selector.reach(of:through:)` finds it (row 64).
    struct Reach {
        /// A test file that uses what the file reaches, with the names that
        /// lead there.
        struct User {
            init(file: (path: String, facts: SourceFacts), names: [String]) {
                self.file = file
                self.names = names
            }

            let file: (path: String, facts: SourceFacts)
            let names: [String]
        }

        init(declarations: [(file: (path: String, facts: SourceFacts), declaration: NamedDeclaration)], users: [User]) {
            self.declarations = declarations
            self.users = users
        }

        /// The file's own declarations, then those of other files that use
        /// a name they lead to, each with its file.
        let declarations: [(file: (path: String, facts: SourceFacts), declaration: NamedDeclaration)]
        let users: [User]
    }

    struct AmbiguousSubgraph {
        init(targets: Set<String>, reason: String) {
            self.targets = targets
            self.reason = reason
        }

        let targets: Set<String>
        let reason: String
    }

    /// The changed files, sorted by what they belong to.
    struct Changes {
        init(
            runAllReason: String?,
            sourceTargets: Set<String>,
            testFiles: [String: [String]],
            mappedTests: [String: [Mapping]],
            ignoredFiles: [String],
            triviaOnlyFiles: [String],
            pins: [Selection.ChangedPin],
            pluginFiles: [String]
        ) {
            self.runAllReason = runAllReason
            self.sourceTargets = sourceTargets
            self.testFiles = testFiles
            self.mappedTests = mappedTests
            self.ignoredFiles = ignoredFiles
            self.triviaOnlyFiles = triviaOnlyFiles
            self.pins = pins
            self.pluginFiles = pluginFiles
        }

        /// No changed files.
        init() {
            self.init(runAllReason: nil, sourceTargets: [], testFiles: [:], mappedTests: [:], ignoredFiles: [], triviaOnlyFiles: [], pins: [], pluginFiles: [])
        }

        /// These changes, where every test must run, for `reason`.
        func runningAll(because reason: String) -> Self {
            Self(
                runAllReason: reason,
                sourceTargets: self.sourceTargets,
                testFiles: self.testFiles,
                mappedTests: self.mappedTests,
                ignoredFiles: self.ignoredFiles,
                triviaOnlyFiles: self.triviaOnlyFiles,
                pins: self.pins,
                pluginFiles: self.pluginFiles
            )
        }

        /// These changes with a file that belongs to no target, given relative
        /// to the package root.
        func ignoring(_ file: String) -> Self {
            Self(
                runAllReason: self.runAllReason,
                sourceTargets: self.sourceTargets,
                testFiles: self.testFiles,
                mappedTests: self.mappedTests,
                ignoredFiles: self.ignoredFiles + [file],
                triviaOnlyFiles: self.triviaOnlyFiles,
                pins: self.pins,
                pluginFiles: self.pluginFiles
            )
        }

        /// These changes with a Swift file, given relative to the package
        /// root, whose change touches only comments and white space (row 62).
        func leavingOut(_ file: String) -> Self {
            Self(
                runAllReason: self.runAllReason,
                sourceTargets: self.sourceTargets,
                testFiles: self.testFiles,
                mappedTests: self.mappedTests,
                ignoredFiles: self.ignoredFiles,
                triviaOnlyFiles: self.triviaOnlyFiles + [file],
                pins: self.pins,
                pluginFiles: self.pluginFiles
            )
        }

        /// These changes with a changed file of the test target `target`.
        func adding(_ file: String, toTestTarget target: String) -> Self {
            let files = self.testFiles[target, default: []] + [file]
            let testFiles = self.testFiles.merging([target: files]) { _, new in
                new
            }
            return Self(
                runAllReason: self.runAllReason,
                sourceTargets: self.sourceTargets,
                testFiles: testFiles,
                mappedTests: self.mappedTests,
                ignoredFiles: self.ignoredFiles,
                triviaOnlyFiles: self.triviaOnlyFiles,
                pins: self.pins,
                pluginFiles: self.pluginFiles
            )
        }

        /// These changes with `pins` changed in `Package.resolved`, and the
        /// source targets that the pins reach for sure changed with them.
        func changing(_ pins: [Selection.ChangedPin], sourceTargets: [String]) -> Self {
            Self(
                runAllReason: self.runAllReason,
                sourceTargets: self.sourceTargets.union(sourceTargets),
                testFiles: self.testFiles,
                mappedTests: self.mappedTests,
                ignoredFiles: self.ignoredFiles,
                triviaOnlyFiles: self.triviaOnlyFiles,
                pins: self.pins + pins,
                pluginFiles: self.pluginFiles
            )
        }

        /// These changes with a file, relative to the package root, that
        /// may be a build-tool plugin's or its tool's, in a model that
        /// doesn't list plugins (row 32).
        func mayBePlugins(_ file: String) -> Self {
            Self(
                runAllReason: self.runAllReason,
                sourceTargets: self.sourceTargets,
                testFiles: self.testFiles,
                mappedTests: self.mappedTests,
                ignoredFiles: self.ignoredFiles,
                triviaOnlyFiles: self.triviaOnlyFiles,
                pins: self.pins,
                pluginFiles: self.pluginFiles + [file]
            )
        }

        /// These changes with the source target `target` changed.
        func adding(sourceTarget target: String) -> Self {
            let sourceTargets = self.sourceTargets.union([target])
            return Self(
                runAllReason: self.runAllReason,
                sourceTargets: sourceTargets,
                testFiles: self.testFiles,
                mappedTests: self.mappedTests,
                ignoredFiles: self.ignoredFiles,
                triviaOnlyFiles: self.triviaOnlyFiles,
                pins: self.pins,
                pluginFiles: self.pluginFiles
            )
        }

        /// These changes with the tests that `match` of the package's map
        /// gives the changed file `file`, relative to the package root.
        func mapping(_ file: String, by match: TestMap.Match) -> Self {
            let mappings = match.entry.tests.map { test in
                Mapping(changedFile: file, pattern: match.pattern.text, test: test)
            }
            let added = Dictionary(grouping: mappings, by: \.test.target)
            let mappedTests = self.mappedTests.merging(added) { old, new in
                old + new
            }
            return Self(
                runAllReason: self.runAllReason,
                sourceTargets: self.sourceTargets,
                testFiles: self.testFiles,
                mappedTests: mappedTests,
                ignoredFiles: self.ignoredFiles,
                triviaOnlyFiles: self.triviaOnlyFiles,
                pins: self.pins,
                pluginFiles: self.pluginFiles
            )
        }

        /// Set when a changed file means every test must run; the reason why.
        let runAllReason: String?
        /// Names of the source (non-test) targets with a changed file.
        let sourceTargets: Set<String>
        /// The changed files of each test target, by target name.
        let testFiles: [String: [String]]
        /// The tests the package's map gives the changed files, by test
        /// target name.
        let mappedTests: [String: [Mapping]]
        /// Changed files that belong to no target, relative to the package root.
        let ignoredFiles: [String]
        /// Changed Swift files whose change touches only comments and white
        /// space, relative to the package root (row 62).
        let triviaOnlyFiles: [String]
        /// The pins that a changed `Package.resolved` added, removed or
        /// moved, with the targets they reach (row 33).
        let pins: [Selection.ChangedPin]
        /// Changed files, relative to the package root, that may be a
        /// build-tool plugin's or its tool's, in a model that doesn't list
        /// plugins (row 32).
        let pluginFiles: [String]
    }

    /// A changed file the package's map names, and one of the tests it maps
    /// it to.
    struct Mapping {
        init(changedFile: String, pattern: String, test: TestMap.Test) {
            self.changedFile = changedFile
            self.pattern = pattern
            self.test = test
        }

        /// The changed file, relative to the package root.
        let changedFile: String
        /// The entry's pattern that matched it, as the map writes it.
        let pattern: String
        let test: TestMap.Test
    }
}


extension Selection.TestTargetSelection {
    /// A selection of nothing in `target`.
    init(target: Project.Target) {
        self.init(target: target.name, moduleName: target.moduleName, all: false, types: [], functions: [], reasons: [])
    }

    /// This selection with `reason` added to its reasons.
    func adding(reason: String) -> Self {
        Self(
            target: self.target,
            moduleName: self.moduleName,
            all: self.all,
            types: self.types,
            functions: self.functions,
            tests: self.tests,
            reasons: self.reasons + [reason]
        )
    }

    /// This selection with the suite or the test `name`, as
    /// `TestMap.Test.name` names it, for `reason` (row 66): a top-level
    /// suite among its types, a free test among its functions, and any
    /// other among its tests.
    func including(test name: String, reason: String) -> Self {
        let nested = TestName.components(of: name, separatedBy: "/").count > 1
        let free = !nested && name.hasSuffix(")")
        let function = TestName.baseName(of: name)
        let types = nested || free || self.types.contains(name) ? self.types : self.types + [name]
        let functions = free && !self.functions.contains(function) ? self.functions + [function] : self.functions
        let tests = self.tests ?? []
        let single = nested && !tests.contains(name) ? tests + [name] : tests
        return Self(
            target: self.target,
            moduleName: self.moduleName,
            all: self.all,
            types: types,
            functions: functions,
            tests: single.isEmpty ? nil : single,
            reasons: self.reasons + ["\(self.moduleName).\(name): \(reason)"]
        )
    }

    /// True when the selection runs the suite or the test `name`, as
    /// `TestDeclarations.tests` names it: the whole target, its top-level
    /// suite, the free test, or it or a suite around it among the tests.
    func runs(_ name: String) -> Bool {
        let parts = TestName.components(of: name, separatedBy: "/")
        let paths = (1...parts.count).map { count in
            parts.prefix(count).joined(separator: "/")
        }
        let free = parts.count == 1 && name.hasSuffix(")")
        return self.all
            || (!free && self.types.contains(parts[0]))
            || (free && self.functions.contains(TestName.baseName(of: name)))
            || paths.contains { (self.tests ?? []).contains($0) }
    }

    /// This selection with the suites and free tests a file declares, for
    /// `reason`; running the whole target when the scanner found none in it.
    func including(_ facts: SourceFacts, from file: String, reason: String) -> Self {
        guard !facts.topLevelTypes.isEmpty || !facts.freeTestFunctions.isEmpty else {
            return self.runningAll(because: "\(file): \(reason); no test containers found, running the whole target")
        }
        let types = facts.topLevelTypes.filter { type in
            !self.types.contains(type)
        }
        let functions = facts.freeTestFunctions.filter { function in
            !self.functions.contains(function)
        }
        return Self(
            target: self.target,
            moduleName: self.moduleName,
            all: self.all,
            types: self.types + types,
            functions: self.functions + functions,
            tests: self.tests,
            reasons: self.reasons + ["\(file): \(reason)"]
        )
    }

    /// This selection running every test in the target, for `reason`.
    func runningAll(because reason: String) -> Self {
        Self(
            target: self.target,
            moduleName: self.moduleName,
            all: true,
            types: self.types,
            functions: self.functions,
            tests: self.tests,
            reasons: self.reasons + [reason]
        )
    }

    /// The selection as it is reported: nil when it runs nothing, and with no
    /// types or functions when it runs the whole target.
    var reported: Self? {
        guard self.all || !self.types.isEmpty || !self.functions.isEmpty || self.tests != nil else {
            return nil
        }
        guard self.all else {
            return self
        }
        return Self(target: self.target, moduleName: self.moduleName, all: true, types: [], functions: [], tests: nil, reasons: self.reasons)
    }
}
