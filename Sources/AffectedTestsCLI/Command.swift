import AffectedTestsCore
import Foundation
#if SyntaxScanner
import AffectedTestsSyntax
#endif

/// The `affected-tests` command: reads its arguments, selects the tests a
/// change affects, writes them to a console, and gives the exit status.
public enum Command {
    /// Runs the command with `arguments`, the program's name left out, and
    /// returns its exit status: 0 for success, 1 for an error, 3 when
    /// `--format regex` has nothing to run, 4 when `--check` finds a problem.
    public static func run(_ arguments: [String], console: Console) -> Int32 {
        do {
            switch try Options.parse(arguments) {
            case .help(let topic):
                console.write(topic?.text ?? Options.usage)
                return 0
            case .version:
                console.write(Version.current)
                return 0
            case .run(let options):
                return try Self.run(options, console: console)
            }
        } catch {
            console.writeError("error: \(error)")
            return 1
        }
    }

    /// Selects the tests for `options` and writes them, or checks the
    /// project with `--check`.
    static func run(_ options: Options, console: Console) throws -> Int32 {
        let packagePath = URL(fileURLWithPath: options.packagePath).standardizedFileURL.path
        let project = Self.listingPlugins(options, in: try Self.loadProject(options, packagePath: packagePath), console: console)
        guard !options.check else {
            return try Self.check(options, project: project, console: console)
        }
        for projectWarning in Self.warnings(about: project) {
            console.writeError(projectWarning)
        }
        let root = project.root
        let testMap = try TestMap.load(for: root, boundary: Self.base(ofChangedFiles: root))
        let changed = try Self.changedFiles(options, packagePath: packagePath, root: root, console: console)
        let listWarning = Self.warning(options, changedFiles: changed, root: root, testMap: testMap)
        if let listWarning {
            console.writeError(listWarning)
        }
        let timings = try Self.timings(options)
        let selection = try Self.selection(
            options,
            project: project,
            testMap: testMap,
            changedFiles: changed,
            timings: timings,
            pinChange: Self.resolvedChange(options, root: project.root, changedFiles: changed)
        )
        if options.explain {
            console.writeError(selection.explanation)
        }
        if let ignoredWarning = Self.warning(options, about: selection, warned: listWarning != nil) {
            console.writeError(ignoredWarning)
        }
        if let triviaWarning = Self.triviaWarning(options, about: selection) {
            console.writeError(triviaWarning)
        }
        if let pinsWarning = selection.pinsWarning {
            console.writeError(pinsWarning)
        }
        if let pluginsWarning = selection.pluginsWarning {
            console.writeError(pluginsWarning)
        }
        for line in try Self.output(of: selection, format: options.format, root: root) {
            console.write(line)
        }
        // Exits with 3 when `--format regex` has nothing to run, so a script
        // can tell "nothing" from "everything", which both print nothing.
        return options.format == "regex" && selection.runsNothing ? 3 : 0
    }

    /// Checks the project and writes what it found, as JSON with `--format
    /// json` and as text otherwise; returns 4 when it found a problem (row
    /// 89). The warnings of every run are left out: the output lists them.
    static func check(_ options: Options, project: Project.Model, console: Console) throws -> Int32 {
        let testMap = try TestMap.load(for: project.root, boundary: Self.base(ofChangedFiles: project.root))
        let checker = Self.checker(options, project: project, testMap: testMap)
        try checker.checkNamedTests()
        let check = checker.check(source: Self.source(options))
        let checked = Self.trackedFiles(project.root, testMap: testMap).map { top, files in
            checker.checkingPaths(check, trackedFiles: files, in: top)
        } ?? check
        console.write(options.format == "json" ? try checked.json() : checked.text)
        return checked.passed ? 0 : 4
    }

    /// What read the project, as `--check` names it.
    static func source(_ options: Options) -> String {
        options.modelPath.map { path in
            "the model in \(path)"
        } ?? "swift package describe"
    }

    /// A selector for the check, with the scanner `--scanner` names.
    static func checker(_ options: Options, project: Project.Model, testMap: TestMap) -> AffectedTestsCore.Selector {
        #if SyntaxScanner
        guard options.scanner == "token" else {
            return Selector(project: project, options: .init(testMap: testMap), scanner: SyntaxScanner.self)
        }
        #endif
        return Selector(project: project, options: .init(testMap: testMap), scanner: TokenScanner.self)
    }

    /// The project: from `--model` when given, otherwise from the reader
    /// of the unit at the package path, `Project.SwiftPackageReader` (row 88).
    /// `project` with its plugins and their uses, when it doesn't list
    /// them and `--read-manifests` asks for them (row 32). When
    /// `dump-package` fails, a warning says so, and `project` is kept: a
    /// change that may be a plugin's runs every test target whole.
    static func listingPlugins(
        _ options: Options,
        in project: Project.Model,
        reader: Project.SwiftPackageReader = .init(),
        console: Console
    ) -> Project.Model {
        guard project.pluginsUnlisted, options.readManifests else {
            return project
        }
        do {
            return try reader.listingPlugins(of: project)
        } catch {
            console.writeError(
                "warning: --read-manifests couldn't read the plugins with swift package dump-package (\(error)), "
                    + "so a change that may be a plugin's runs every test target whole"
            )
            return project
        }
    }

    static func loadProject(_ options: Options, packagePath: String) throws -> Project.Model {
        guard let modelPath = options.modelPath else {
            return try Project.SwiftPackageReader().project(at: packagePath)
        }
        guard let data = FileManager.default.contents(atPath: modelPath) else {
            throw CommandError("cannot read \(modelPath)")
        }
        do {
            return try Project.Model(modelFile: data)
        } catch let error as Project.ModelFileError {
            throw CommandError(
                "\(modelPath) is no package model: as the model the plugin writes, \(error.asModel); "
                    + "as the output of `swift package describe --type json`, \(error.asDescribe)"
            )
        }
    }

    /// The tests that `changedFiles` affect, as the scanner `--scanner` names
    /// finds them, with the package's `testMap`. `Options` only names `syntax` when the tool is built with
    /// the `SyntaxScanner` trait.
    static func selection(
        _ options: Options,
        project: Project.Model,
        testMap: TestMap,
        changedFiles: [String],
        timings: TestTimings? = nil,
        pinChange: ResolvedPins.Change? = nil
    ) throws -> Selection {
        #if SyntaxScanner
        guard options.scanner == "token" else {
            return try Self.selection(
                SyntaxScanner.self,
                options,
                project: project,
                testMap: testMap,
                changedFiles: changedFiles,
                timings: timings,
                pinChange: pinChange
            )
        }
        #endif
        return try Self.selection(
            TokenScanner.self,
            options,
            project: project,
            testMap: testMap,
            changedFiles: changedFiles,
            timings: timings,
            pinChange: pinChange
        )
    }

    /// The timings the `--timings` files hold, together, or nil when none is
    /// given or the output doesn't show them (row 84). A file that can't be
    /// read, or that holds no test's time, is an error.
    static func timings(_ options: Options) throws -> TestTimings? {
        guard Self.counts(options), !options.timingsPaths.isEmpty else {
            return nil
        }
        let timings = try options.timingsPaths.map { path in
            guard let data = FileManager.default.contents(atPath: path) else {
                throw CommandError("cannot read \(path)")
            }
            do {
                return try TestTimings(xUnit: String(decoding: data, as: UTF8.self))
            } catch {
                throw CommandError("\(path) holds no test's time: --timings reads a file that `swift test --xunit-output` writes")
            }
        }
        return timings.dropFirst().reduce(timings[0]) { all, more in
            all.adding(more)
        }
    }

    /// True for the outputs that show the count of the test declarations,
    /// which only they pay for reading every test file (row 63).
    static func counts(_ options: Options) -> Bool {
        options.explain || ["explain", "json"].contains(options.format)
    }

    /// The tests that `changedFiles` affect, as `scanner` finds them.
    static func selection<Scanner: SourceScanning & CodeShapeScanning>(
        _ scanner: Scanner.Type,
        _ options: Options,
        project: Project.Model,
        testMap: TestMap,
        changedFiles: [String],
        timings: TestTimings?,
        pinChange: ResolvedPins.Change?
    ) throws -> Selection {
        let selector = Selector(
            project: project,
            options: .init(
                runAllOnUnownedFiles: options.runAllOnUnowned,
                testMap: testMap,
                changesOnlyTrivia: Self.changesOnlyTrivia(options, root: project.root, scanner: scanner),
                pinChange: pinChange
            ),
            scanner: scanner
        )
        try selector.checkNamedTests()
        let selection = selector.select(changedFiles: changedFiles)
        guard Self.counts(options) else {
            return selection
        }
        let counted = timings.map { timings in
            selector.timing(selector.counting(selection), with: timings)
        } ?? selector.counting(selection)
        guard let (top, tracked) = Self.trackedFiles(project.root, testMap: testMap) else {
            return counted
        }
        return selector.checkingPaths(counted, trackedFiles: tracked, in: top, changedFiles: changedFiles)
    }

    /// True for a changed file whose change touches only comments and white
    /// space, as `scanner` reads it (row 62). It compares the file with its
    /// version at the merge base of `--base` and HEAD, or at HEAD without
    /// `--base`; and the working tree's, or HEAD's when only commits count,
    /// with `--base` and no `--include-uncommitted`. With `--changed-files`,
    /// only `--base` names something to compare with. Nil when nothing does,
    /// or the package is in no git repository: every change then counts.
    static func changesOnlyTrivia<Scanner: CodeShapeScanning>(
        _ options: Options,
        root: Project.Unit,
        scanner: Scanner.Type
    ) -> (@Sendable (String) -> Bool)? {
        guard let versions = Self.versions(options, root: root) else {
            return nil
        }
        return { path in
            guard let old = versions.old(path), let new = versions.new(path) else {
                return false
            }
            return Scanner.changesOnlyTrivia(from: old, to: new)
        }
    }

    /// What a changed file was and is, as `changesOnlyTrivia` compares
    /// them: its version at the merge base of `--base` and HEAD, or at
    /// HEAD without `--base`; and the working tree's, or HEAD's when only
    /// commits count. Each is nil for a file that isn't there. Nil when
    /// nothing names a version to compare with, with `--changed-files` and
    /// no `--base`, or the package is in no git repository.
    static func versions(_ options: Options, root: Project.Unit) -> Versions? {
        let listed = options.changedFilesPath != nil
        guard !listed || options.base != nil,
            let top = try? Git.topLevel(of: root.directory),
            let base = try? Git.mergeBase(of: options.base ?? "HEAD", inTopLevel: top)
        else {
            return nil
        }
        let committed = !listed && options.base != nil && !options.includeUncommitted
        return Versions(
            old: { path in
                Git.contents(of: path, at: base, inTopLevel: top)
            },
            new: { path in
                if committed {
                    Git.contents(of: path, at: "HEAD", inTopLevel: top)
                } else {
                    FileManager.default.contents(atPath: path).map { String(decoding: $0, as: UTF8.self) }
                }
            }
        )
    }

    /// What the change did to the root's `Package.resolved` (row 33): nil
    /// when the file didn't change, and `.unknown` when there is no version
    /// to compare with or a version can't be read.
    static func resolvedChange(
        _ options: Options,
        root: Project.Unit,
        changedFiles: [String]
    ) -> ResolvedPins.Change? {
        guard let path = changedFiles.first(where: root.isResolvedFile) else {
            return nil
        }
        guard let versions = Self.versions(options, root: root) else {
            return .unknown(reason: Self.noVersionsReason(options))
        }
        let pins: (old: ResolvedPins, new: ResolvedPins)
        do {
            pins = (
                old: try versions.old(path).map { try ResolvedPins(json: Data($0.utf8)) } ?? .none,
                new: try versions.new(path).map { try ResolvedPins(json: Data($0.utf8)) } ?? .none
            )
        } catch {
            return .unknown(reason: "\(error)")
        }
        return .packages(pins.old.changedPackages(to: pins.new))
    }

    /// Why there is no version of `Package.resolved` to compare with, when
    /// `versions(_:root:)` gives none.
    static func noVersionsReason(_ options: Options) -> String {
        if options.changedFilesPath != nil && options.base == nil {
            "--changed-files gives no version of it to compare with, which --base would"
        } else {
            "the package is in no git repository, which would give its version to compare with"
        }
    }

    /// The top level of the git repository that holds the package, and the
    /// files git tracks there, relative to it, which the map's paths are
    /// checked against (row 77); nil when the map has no paths, or the
    /// package is in no git repository, which then gets no report.
    static func trackedFiles(_ root: Project.Unit, testMap: TestMap) -> (top: String, files: [String])? {
        guard testMap.hasPaths, let top = try? Git.topLevel(of: root.directory) else {
            return nil
        }
        return (try? Git.trackedFiles(inTopLevel: top)).map { files in
            (top, files)
        }
    }

    /// The changed files: from `--changed-files` when given, otherwise from
    /// git. Relative paths from `--changed-files` are resolved against the
    /// base `base(ofChangedFiles:)` gives.
    static func changedFiles(_ options: Options, packagePath: String, root: Project.Unit, console: Console) throws -> [String] {
        guard let path = options.changedFilesPath else {
            return try Git.changedFiles(
                in: packagePath,
                base: options.base ?? "HEAD",
                includeUncommitted: options.includeUncommitted || options.base == nil
            )
        }
        let data = try Self.contents(ofChangedFiles: path, console: console)
        let text = String(decoding: data, as: UTF8.self)
        let lines = text.split(whereSeparator: \.isNewline).map { line in
            line.trimmingCharacters(in: .whitespaces)
        }
        let paths = lines.filter { line in
            !line.isEmpty
        }
        let base = Self.base(ofChangedFiles: root)
        return paths.map { path in
            path.hasPrefix("/") ? path : base + "/" + path
        }
    }

    /// A warning when a `--changed-files` list names paths and none of them
    /// is inside the package or in `testMap`: they may be relative to another
    /// directory, or come from another checkout. The files git reports get none, since git
    /// names them from its own top level, and a change outside the package
    /// is an ordinary reason for selecting nothing.
    static func warning(_ options: Options, changedFiles: [String], root: Project.Unit, testMap: TestMap) -> String? {
        let known = changedFiles.contains { file in
            root.contains(file) || testMap.covers(file)
        }
        guard options.changedFilesPath != nil, !changedFiles.isEmpty, !known else {
            return nil
        }
        let base = Self.base(ofChangedFiles: root)
        return "warning: no path in the --changed-files list (\(changedFiles.count) read) is inside the package at \(root.directory); relative paths are read from \(base)"
    }

    /// A warning, on every run, for each dependency of the project that
    /// can't be told for sure: a change that reaches it runs whole every
    /// test target that depends on it, and a team that wonders why its runs
    /// take long finds the cause (row 88).
    static func warnings(about project: Project.Model) -> [String] {
        project.allAmbiguities.map { ambiguity in
            "warning: \(ambiguity.reason): a change that reaches it runs every test target that depends on \(ambiguity.target) whole"
        }
    }

    /// The selection's warning about ignored files, unless the explanation
    /// already lists them, with `--explain` or `--format explain`, or the
    /// `--changed-files` list was `warned` about already.
    static func warning(_ options: Options, about selection: Selection, warned: Bool) -> String? {
        guard !warned, !options.explain, options.format != "explain" else {
            return nil
        }
        return selection.ignoredFilesWarning
    }

    /// The selection's warning about the Swift files left out for changing
    /// only comments and white space, unless the explanation already lists
    /// them, with `--explain` or `--format explain` (row 62).
    static func triviaWarning(_ options: Options, about selection: Selection) -> String? {
        guard !options.explain, options.format != "explain" else {
            return nil
        }
        return selection.triviaOnlyFilesWarning
    }

    /// What relative paths in `--changed-files` are relative to: the top
    /// level of the git working tree that holds the package, since git and CI
    /// providers name changed files from there, or the package root when the
    /// package is in no git working tree.
    static func base(ofChangedFiles root: Project.Unit) -> String {
        (try? Git.topLevel(of: root.directory)) ?? root.directory
    }

    /// The list `--changed-files` names: standard input for `-`, else the file.
    /// An input that can't be read is an error, not an empty list, which would
    /// select no tests.
    static func contents(ofChangedFiles path: String, console: Console) throws -> Data {
        guard path != "-" else {
            do {
                return try console.readInput()
            } catch {
                throw CommandError(Self.unreadableInput)
            }
        }
        guard let data = FileManager.default.contents(atPath: path) else {
            throw CommandError("cannot read \(path)")
        }
        return data
    }

    /// The lines to print for `format`; `root` is the package whose test
    /// targets all run when every test does.
    static func output(of selection: Selection, format: String, root: Project.Unit) throws -> [String] {
        switch format {
        case "regex":
            return [selection.filterRegex].compactMap { $0 }
        case "json":
            return [try selection.json()]
        case "targets":
            return selection.targetLines(in: root)
        case "targets-json":
            return try selection.targetJSONLines(in: root)
        case "explain":
            return [selection.explanation]
        default:
            return selection.swiftTestArguments
        }
    }

    /// The error for a standard input that can't be read, which is how the
    /// tool finds it when SwiftPM's command plugin runs it.
    static let unreadableInput = """
        cannot read standard input for --changed-files -; through the plugin, \
        which gives the tool none, pass the list in a file
        """
}


/// An error the command reports as `error: <message>`.
struct CommandError: Error, CustomStringConvertible {
    init(_ message: String) {
        self.message = message
    }

    let message: String

    var description: String {
        self.message
    }
}


extension Command {
    /// The two versions of a changed file, as `Command.versions(_:root:)`
    /// finds them.
    struct Versions: Sendable {
        init(old: @escaping @Sendable (String) -> String?, new: @escaping @Sendable (String) -> String?) {
            self.old = old
            self.new = new
        }

        let old: @Sendable (String) -> String?
        let new: @Sendable (String) -> String?
    }
}
