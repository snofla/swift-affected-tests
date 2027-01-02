@testable import AffectedTestsCLI
import Foundation
import Testing

@Suite struct OptionsTests {
    #if SyntaxScanner
    @Test func noArgumentsGiveTheDefaults() throws {
        let request = try Options.parse([])
        let expected = Options(
            base: nil,
            includeUncommitted: false,
            changedFilesPath: nil,
            packagePath: FileManager.default.currentDirectoryPath,
            modelPath: nil,
            runAllOnUnowned: true,
            format: "args",
            explain: false,
            scanner: "syntax"
        )
        #expect(request == .run(expected))
    }
    #else
    @Test func withoutTheTraitTheDefaultScannerIsAnError() {
        let error = #expect(throws: CommandError.self) {
            try Options.parse([])
        }
        #expect(error?.description.hasPrefix("the syntax scanner is not built in") == true)
    }
    #endif

    @Test func everyOptionIsRead() throws {
        let arguments = [
            "--base", "origin/main",
            "--include-uncommitted",
            "--changed-files", "changes.txt",
            "--package-path", "/pkg",
            "--model", "model.json",
            "--run-all-on-unowned",
            "--format", "json",
            "--explain",
            "--scanner", "token",
            "--read-manifests",
        ]
        let expected = Options(
            base: "origin/main",
            includeUncommitted: true,
            changedFilesPath: "changes.txt",
            packagePath: "/pkg",
            modelPath: "model.json",
            runAllOnUnowned: true,
            format: "json",
            explain: true,
            scanner: "token",
            readManifests: true
        )
        #expect(try Options.parse(arguments) == .run(expected))
    }

    @Test func theLastValueOfAnOptionWins() throws {
        let last = try Options.parse(BuiltIn.scannerArguments + ["--format", "json", "--format", "regex"])
        let only = try Options.parse(BuiltIn.scannerArguments + ["--format", "regex"])
        #expect(last == only)
    }

    @Test(arguments: [
        ["-h"],
        ["--help"],
        ["--base", "main", "--help", "--unknown"],
        ["--format", "nope", "--help"],
        ["--unknown", "-h"],
        ["--help", "--base"],
        ["--base", "--help"],
    ])
    func helpWinsOverEveryOtherArgument(arguments: [String]) throws {
        #expect(try Options.parse(arguments) == .help(nil))
    }

    /// The word after `--help` names a topic, unless it is an option (row 71).
    @Test(arguments: HelpTopic.allCases)
    func theWordAfterHelpNamesATopic(topic: HelpTopic) throws {
        #expect(try Options.parse(["--help", topic.rawValue]) == .help(topic))
        #expect(try Options.parse(["--base", "main", "-h", topic.rawValue, "--unknown"]) == .help(topic))
        #expect(try Options.parse([topic.rawValue, "--help"]) == .help(nil))
    }

    @Test func anUnknownHelpTopicIsAnError() {
        let error = #expect(throws: CommandError.self) {
            try Options.parse(["--help", "json"])
        }
        #expect(error?.description == #"unknown help topic "json"; the topics are map, cases, model and ci"#)
    }

    @Test func theUsageListsEveryHelpTopic() {
        for topic in HelpTopic.allCases {
            #expect(Options.usage.contains("  --help \(topic.rawValue)  "), "\(topic)")
        }
    }

    @Test(arguments: [
        ["--version"],
        ["--base", "main", "--version", "--unknown"],
        ["--format", "nope", "--version"],
        ["--version", "--base"],
    ])
    func versionWinsOverEveryArgumentButHelp(arguments: [String]) throws {
        #expect(try Options.parse(arguments) == .version)
        #expect(try Options.parse(arguments + ["--help"]) == .help(nil))
    }

    /// --timings is given once for each file, in the order given (row 84).
    @Test func timingsIsReadOnceForEachFile() throws {
        guard case .run(let options) = try Options.parse(BuiltIn.scannerArguments + ["--timings", "a.xml", "--format", "json", "--timings", "b.xml"]) else {
            Issue.record("--timings didn't parse as a run")
            return
        }
        #expect(options.timingsPaths == ["a.xml", "b.xml"])
        let error = #expect(throws: CommandError.self) {
            try Options.parse(["--timings"])
        }
        #expect(error?.description == "--timings needs a value")
    }

    /// Running everything for an unowned file is the default, which
    /// --run-all-on-unowned still names; --ignore-unowned turns it off, and
    /// the two together are an error (row 31).
    @Test func ignoreUnownedTurnsOffTheDefaultOfRunningEverything() throws {
        let byDefault = try Options.parse(BuiltIn.scannerArguments)
        let named = try Options.parse(BuiltIn.scannerArguments + ["--run-all-on-unowned"])
        #expect(byDefault == named)
        guard case .run(let ignoring) = try Options.parse(BuiltIn.scannerArguments + ["--ignore-unowned"]) else {
            Issue.record("--ignore-unowned didn't parse as a run")
            return
        }
        #expect(!ignoring.runAllOnUnowned)
        let error = #expect(throws: CommandError.self) {
            try Options.parse(BuiltIn.scannerArguments + ["--run-all-on-unowned", "--ignore-unowned"])
        }
        #expect(error?.description == "--run-all-on-unowned and --ignore-unowned can't be given together")
    }

    /// --check takes the options that say which project to read, how, and
    /// in which format to write (row 89).
    @Test func checkIsReadWithTheOptionsItTakes() throws {
        let arguments = BuiltIn.scannerArguments + ["--check", "--package-path", "/pkg", "--model", "model.json", "--format", "json"]
        guard case .run(let options) = try Options.parse(arguments) else {
            Issue.record("--check didn't parse as a run")
            return
        }
        #expect(options.check)
        #expect(options.modelPath == "model.json")
        #expect(options.format == "json")
        guard case .run(let selecting) = try Options.parse(BuiltIn.scannerArguments) else {
            Issue.record("no arguments didn't parse as a run")
            return
        }
        #expect(!selecting.check)
    }

    /// --check refuses an option that only selecting uses, naming the first
    /// one given, rather than ignore it.
    @Test(arguments: [
        ["--base", "origin/main"], ["--include-uncommitted"], ["--changed-files", "-"], ["--run-all-on-unowned"],
        ["--ignore-unowned"], ["--explain"], ["--timings", "t.xml"],
    ])
    func checkRefusesTheOptionsOfSelecting(_ selecting: [String]) {
        let error = #expect(throws: CommandError.self) {
            try Options.parse(BuiltIn.scannerArguments + selecting + ["--check", "--explain"])
        }
        #expect(error?.description == "--check reads no change and selects nothing, so \(selecting[0]) can't be given with it")
    }

    /// The formats that print a selection (rows 89 and 56).
    @Test(arguments: ["regex", "targets", "targets-json"])
    func checkRefusesTheFormatsOfASelection(format: String) {
        let error = #expect(throws: CommandError.self) {
            try Options.parse(BuiltIn.scannerArguments + ["--format", format, "--check"])
        }
        #expect(error?.description == "--check prints text, or JSON with --format json, so --format \(format) can't be given with it")
    }

    @Test func anOptionWithoutItsValueIsAnError() {
        let error = #expect(throws: CommandError.self) {
            try Options.parse(["--base"])
        }
        #expect(error?.description == "--base needs a value")
    }

    @Test func anUnknownArgumentIsAnErrorWithTheUsage() {
        let error = #expect(throws: CommandError.self) {
            try Options.parse(["--nope"])
        }
        #expect(error?.description == "unknown argument --nope\n\n\(Options.usage)")
    }

    @Test(arguments: ["args", "regex", "json", "explain", "targets", "targets-json"])
    func formatAcceptsTheSixFormats(format: String) throws {
        #expect(try Options.format(format) == format)
    }

    @Test func formatRejectsAnyOtherValue() {
        let error = #expect(throws: CommandError.self) {
            try Options.parse(["--format", "nope"])
        }
        #expect(error?.description == "unknown format nope")
    }

    @Test(arguments: ["syntax", "token"])
    func scannerAcceptsTheTwoScanners(scanner: String) throws {
        #expect(try Options.scanner(scanner) == scanner)
    }

    @Test func scannerRejectsAnyOtherValue() {
        let error = #expect(throws: CommandError.self) {
            try Options.parse(["--scanner", "regex"])
        }
        #expect(error?.description == "unknown scanner regex")
    }

    @Test(arguments: Options.builtInScanners)
    func builtInScannerAcceptsTheScannersBuiltIn(scanner: String) throws {
        #expect(try Options.builtInScanner(scanner) == scanner)
    }

    @Test func builtInScannerRejectsAScannerNotBuiltIn() {
        let error = #expect(throws: CommandError.self) {
            try Options.builtInScanner("regex")
        }
        let expected = "the regex scanner is not built in: build the tool with the SyntaxScanner trait, which is on by default, or pass --scanner token"
        #expect(error?.description == expected)
    }
}
