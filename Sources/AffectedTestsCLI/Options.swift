import Foundation

/// The command's options, as its arguments give them.
struct Options: Equatable {
    /// What the arguments ask for.
    enum Request: Equatable {
        /// Print the usage, or a topic's text when one is given.
        case help(HelpTopic?)
        /// Print the version.
        case version
        /// Select tests with these options.
        case run(Options)
    }

    init(
        base: String?,
        includeUncommitted: Bool,
        changedFilesPath: String?,
        packagePath: String,
        modelPath: String?,
        runAllOnUnowned: Bool,
        format: String,
        explain: Bool,
        scanner: String,
        timingsPaths: [String] = [],
        check: Bool = false,
        readManifests: Bool = false
    ) {
        self.base = base
        self.includeUncommitted = includeUncommitted
        self.changedFilesPath = changedFilesPath
        self.packagePath = packagePath
        self.modelPath = modelPath
        self.runAllOnUnowned = runAllOnUnowned
        self.format = format
        self.explain = explain
        self.scanner = scanner
        self.timingsPaths = timingsPaths
        self.check = check
        self.readManifests = readManifests
    }

    /// What `arguments` ask for: the usage whenever `-h` or `--help` is among
    /// them, whatever else they hold, or the topic the word after it names,
    /// then the version whenever `--version` is, or else the options they
    /// give. Throws at an unknown topic, or at the first argument that is
    /// wrong.
    static func parse(_ arguments: [String]) throws -> Request {
        let help = arguments.firstIndex { argument in
            argument == "-h" || argument == "--help"
        }
        if let help {
            return .help(try Self.topic(after: arguments[(help + 1)...]))
        }
        guard !arguments.contains("--version") else {
            return .version
        }
        // Collects each option's value, the last one given winning, and the
        // flags given; then builds the options from them.
        var values: [String: String] = [:]
        var flags: Set<String> = []
        var timings: [String] = []
        var iterator = arguments.makeIterator()

        func value(_ flag: String) throws -> String {
            guard let value = iterator.next() else {
                throw CommandError("\(flag) needs a value")
            }
            return value
        }

        while let argument = iterator.next() {
            switch argument {
            case "--base", "--changed-files", "--package-path", "--model":
                values[argument] = try value(argument)
            case "--format":
                values[argument] = try Self.format(value(argument))
            case "--scanner":
                values[argument] = try Self.scanner(value(argument))
            case "--timings":
                // Given once for each file: Swift Testing and XCTest write
                // one each (row 84).
                timings.append(try value(argument))
            case "--include-uncommitted", "--run-all-on-unowned", "--ignore-unowned", "--explain", "--check",
                 "--read-manifests":
                flags.insert(argument)
            default:
                throw CommandError("unknown argument \(argument)\n\n\(Self.usage)")
            }
        }
        // --run-all-on-unowned is the default since row 31, and stays
        // accepted; --ignore-unowned brings back what was the default.
        guard !flags.isSuperset(of: ["--run-all-on-unowned", "--ignore-unowned"]) else {
            throw CommandError("--run-all-on-unowned and --ignore-unowned can't be given together")
        }
        if flags.contains("--check") {
            try Self.checkAllows(arguments, format: values["--format"])
        }
        let options = Options(
            base: values["--base"],
            includeUncommitted: flags.contains("--include-uncommitted"),
            changedFilesPath: values["--changed-files"],
            packagePath: values["--package-path"] ?? FileManager.default.currentDirectoryPath,
            modelPath: values["--model"],
            runAllOnUnowned: !flags.contains("--ignore-unowned"),
            format: values["--format"] ?? "args",
            explain: flags.contains("--explain"),
            scanner: try Self.builtInScanner(values["--scanner"] ?? "syntax"),
            timingsPaths: timings,
            check: flags.contains("--check"),
            readManifests: flags.contains("--read-manifests")
        )
        return .run(options)
    }

    /// Throws when `arguments`, which hold `--check`, also hold an option
    /// that only selecting uses, the first of them named, or `--format
    /// regex`, `targets` or `targets-json`, which print a selection:
    /// `--check` reads no change and selects nothing, and an option it
    /// ignored would surprise (rows 89 and 56).
    static func checkAllows(_ arguments: [String], format: String?) throws {
        let selecting = arguments.first { argument in
            Self.selectingOptions.contains(argument)
        }
        if let selecting {
            throw CommandError("--check reads no change and selects nothing, so \(selecting) can't be given with it")
        }
        guard let format, ["regex", "targets", "targets-json"].contains(format) else {
            return
        }
        throw CommandError("--check prints text, or JSON with --format json, so --format \(format) can't be given with it")
    }

    /// The value of `--format`, when it names a format the tool knows.
    static func format(_ value: String) throws -> String {
        guard ["args", "regex", "json", "explain", "targets", "targets-json"].contains(value) else {
            throw CommandError("unknown format \(value)")
        }
        return value
    }

    /// The value of `--scanner`, when it names a scanner the tool knows.
    static func scanner(_ value: String) throws -> String {
        guard ["syntax", "token"].contains(value) else {
            throw CommandError("unknown scanner \(value)")
        }
        return value
    }

    /// The scanner to use, when the tool is built with it: `syntax` needs
    /// the `SyntaxScanner` trait, which is on by default. Without it, the
    /// default fails as `--scanner syntax` does, and doesn't fall back to
    /// `token`. Item 26 of TODOs-Archive.md.
    static func builtInScanner(_ scanner: String) throws -> String {
        guard Self.builtInScanners.contains(scanner) else {
            throw CommandError("""
                the \(scanner) scanner is not built in: build the tool with the SyntaxScanner trait, \
                which is on by default, or pass --scanner token
                """)
        }
        return scanner
    }

    let base: String?
    let includeUncommitted: Bool
    let changedFilesPath: String?
    let packagePath: String
    let modelPath: String?
    let runAllOnUnowned: Bool
    let format: String
    let explain: Bool
    let scanner: String
    /// The files `--timings` names, in the order given.
    let timingsPaths: [String]
    /// True for `--check`, which checks the project instead of selecting.
    let check: Bool
    /// True for `--read-manifests`, which reads the plugins and their uses
    /// that a model doesn't list from `swift package dump-package` (row 32).
    let readManifests: Bool

    /// The topic that the first of `arguments`, the words after `--help`,
    /// names, or nil when there is none or it is an option.
    static func topic(after arguments: ArraySlice<String>) throws -> HelpTopic? {
        guard let word = arguments.first, !word.hasPrefix("-") else {
            return nil
        }
        guard let topic = HelpTopic(rawValue: word) else {
            throw CommandError("unknown help topic \"\(word)\"; the topics are \(HelpTopic.names)")
        }
        return topic
    }

    /// The options that only selecting uses, which `--check` refuses.
    static let selectingOptions = [
        "--base", "--include-uncommitted", "--changed-files", "--run-all-on-unowned", "--ignore-unowned",
        "--explain", "--timings",
    ]

    /// The scanners the tool is built with.
    #if SyntaxScanner
    static let builtInScanners = ["syntax", "token"]
    #else
    static let builtInScanners = ["token"]
    #endif

    /// The text `--help` prints.
    static let usage = """
    USAGE: affected-tests [options]

    Selects the tests affected by a change, by correlating changed modules with the
    test files that import them, and prints arguments for `swift test`.

    CHANGES (default: uncommitted changes against HEAD)
      --base <ref>              Compare HEAD with the merge base of <ref> (e.g. origin/main).
      --include-uncommitted     Also include uncommitted and untracked files (default when --base is not given).
      --changed-files <file>    Read changed paths from a file, one per line ('-' for stdin); with
                                --base, its Swift files are compared with the merge base.
                                Relative paths are resolved against the top level of the git
                                repository that holds the package, as git and CI name files,
                                or against the package root outside git.

    PACKAGE
      --package-path <dir>      Package root (default: current directory).
      --model <file>            Read the package from <file> instead of running `swift package describe`:
                                the output of `swift package describe --type json`, or the tool's
                                own model, which the plugin writes. Its paths are absolute: make
                                it from this checkout, at this path.
      --read-manifests          Read the build-tool plugins, and the targets that use them, with
                                `swift package dump-package` in each package, when the model
                                doesn't list them, as the plugin's doesn't. Without it, a change
                                that may be a plugin's runs every test target whole, and warns.

    SELECTION
      --run-all-on-unowned      (default) Run everything when a changed file in the package belongs
                                to no target, unless .affected-tests.json maps it or names it in
                                unaffectedPaths.
      --ignore-unowned          Ignore such a file instead, and warn of it, as before 0.4.0.
      --scanner syntax          (default) Read each Swift file's imports and tests from its syntax
                                tree, as SwiftParser parses it.
      --scanner token           Read them from its tokens, with no parser. Needed when the tool
                                is built without its SyntaxScanner trait.

    OUTPUT
      --format args             (default) One `swift test` argument per line: nothing = run all,
                                `--filter <regex>` = run a subset, `--skip .*` = run nothing.
      --format regex            Just the filter regex; prints nothing for "all" and "none" (see exit code).
      --format json             Full selection with reasons.
      --format explain          Human-readable explanation.
      --format targets          One line for each test target that runs: its name, a tab, and the
                                filter that runs its selected tests; every test target, whole, to
                                run all, nothing to run none. For a runner with a process for each.
      --format targets-json     The same, as one JSON object on each line: target, filter, all.
      --explain                 Also print the explanation to stderr.
      --timings <file>          With json, explain or --explain, also report the time the selected
                                tests took in a recorded run, summed from a file that
                                `swift test --xunit-output` wrote; once for each file. Record the
                                run with --no-parallel: a parallel run's times include waiting.

    CHECK
      --check                   Check the project instead of selecting: list its units, each
                                dependency the tool can't tell for sure with the test targets
                                it runs whole, the paths and xcTestCases names of
                                .affected-tests.json that match nothing, and the test files
                                with hidden inputs. Exits 4 when it finds an ambiguous
                                dependency, or a path or name that matches nothing.
                                Takes --package-path, --model, --scanner and --format json.

    OTHER
      --version                 Print the version.
      -h, --help [<topic>]      Print this usage, or a topic below.

    HELP TOPICS
      --help map                .affected-tests.json: the tests a path affects, and the XCTest test
                                cases the files don't show.
      --help cases              The cases the files don't settle, which run more tests than needed,
                                and how to resolve each.
      --help model              The formats of the file --model reads.
      --help ci                 How the tool goes into a CI workflow: which runs select, the checkout,
                                errors, the reasons in the log.

    EXIT CODES
      0 success, 1 error, 3 (only with --format regex) nothing to run, 4 (only with --check)
      the check found a problem.
    """
}
