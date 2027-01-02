# Changelog

What each release of affected-tests changes, newest first. A release is a tag
on main of
[swift-affected-tests](https://github.com/snofla/swift-affected-tests), such
as `0.1.0`, and its rows are in
[`TODOs-Archive.md`](https://github.com/snofla/swift-affected-tests/blob/main/TODOs-Archive.md).
[AGENTS.md](https://github.com/snofla/swift-affected-tests/blob/main/AGENTS.md#releases-and-versions),
*Releases and versions*, says what a version covers and how a release is made.
Where a section names the README, a row, a pull request or a file, it means
swift-affected-tests'; swift-affected-tests-plugin keeps a copy of this file,
taken from each release, and its versions are the tool's.

## 0.6.0

A minor version, since a change selects differently: a change to comments
or white space only, and a moved pin of `Package.resolved`, no longer run
every test, and through the plugin a change that may be a build-tool
plugin's runs every test target whole, where it selected nothing. The
options, the formats and the map only gain, and so do the JSON, whose new
keys are present only when there are any, and the libraries' API.

- A changed Swift file whose change touches only comments and white space
  is left out, with a warning that names it. Each scanner compares its own
  code shape with the file's version at the merge base, or at HEAD without
  `--base`: the syntax scanner every node of the tree, the token scanner its
  tokens. A moved line counts where the file uses `#line`, `#column`,
  `#sourceLocation` or `SourceLocation`, and a file the map names always
  counts as changed. `triviaOnlyFiles` in the JSON (row 62).
- An entry of `.affected-tests.json` names single suites and tests in
  `tests`, as `swift test list` names them: `CoreTests.OutputTests`,
  `CoreTests.OutputTests/hardCase()`, `CoreTests.freeCheck()` and
  `CoreTests.LegacyTests/testHard`. A name its target doesn't declare is an
  error (row 66).
- The map's `alwaysRunTags` and `neverSkipTags` name Swift Testing tags: the
  tests an always-run tag marks join every selection that runs something,
  and those a never-skip tag marks run also when nothing else is selected.
  Both scanners read `.tags(…)` on `@Test` and `@Suite`. A tag that marks
  nothing is reported as `unusedTags`, and fails `--check` (row 38).
- A change to the root's `Package.resolved` selects what its added, removed
  and moved pins reach, instead of running every test. Through the plugin,
  which gives what each package depends on, a pin selects the targets that
  use its package, directly or through another package. Without it, a moved
  pin runs the subgraph of every target that uses another package's
  product, with a warning on every run. `--explain` names the pins, and the
  JSON gives `changedPins` (rows 33 and 96).
- `swift package describe` lists a target's build-tool plugins, so without
  the plugin a change to a plugin or its tool already reached the targets
  that use it; SwiftPM's context shows the plugin neither. Through the
  plugin, a change to an executable target, or to a file in a package's
  `Plugins` folder, now runs every test target whole, with a warning, where
  it selected nothing. `--read-manifests` reads the plugins and their uses
  with `swift package dump-package` in each package instead, and selects
  what the change reaches. `pluginFiles` in the JSON (row 32).
- `--format targets` prints a line for each test target that runs, its name
  and its filter, and `--format targets-json` the same as JSON lines, for
  runners that start a process for each test target (row 56).
- A test or suite whose name is a raw identifier, as
  `` @Test func `adds two numbers`() ``, is named with its backticks, as
  `swift test` matches it, by both scanners; the token scanner split it
  before (row 34), and missed an escaped keyword, as `` struct `class` ``
  (row 95).
- The README says how to narrow the build as well as the run, with a
  manifest that leaves out the test targets an environment variable doesn't
  name; SwiftPM's own options can't (row 57).

## 0.5.2

A patch: a change to a test target's helpers selects the tests that use them,
not the whole target. The options, the exit codes and the JSON are
unchanged; the libraries' API only gains.

- A changed file of helpers, or a test file that also declares a helper,
  runs its own tests and those of the test files of its target that use
  what it declares. Uses are followed by name, through other files'
  declarations too; a name in a comment or a string doesn't count.
  `--explain` says which names lead each file there: `uses makeShared,
  which leads to Tests/FeatureTests/SharedTests.swift`. A helper that
  imports an affected module selects the same. In this package, a change to
  the test helper `LineScanner.swift` selects 69 of 346 test declarations,
  where it selected 193 of 330 (row 64).
- Where names can't lead to every use, the whole target still runs, and the
  reason says why: an operator, precedence group, subscript,
  `callAsFunction` or override in the file or in one it reaches; an
  extension of a type that a file of the target gives a conformance; a file
  with no declarations; and `test…()` methods that XCTest runs only if the
  map names their class. `--help cases` shows the case, and
  `Documentation/selection.md` lists them all. AffectedTestsCore gains
  `UnnamedUse`, `TypeHeader`, `NamedDeclaration.extended` and
  `.unnamedUses`, and `typeHeaders` in `TestDeclarations` and `SourceFacts`
  (row 64).
- A changed file that declares a conformance for a type of another file,
  as `extension Picture: Equatable {}`, runs its whole target, with the
  reason `it declares a conformance of Picture to Equatable`: code that
  compares, prints or passes a value names nothing the file declares
  (row 94).
- The repository takes the Workflow repository at 4a8b58a, whose rows check
  runs in a fraction of the time; the tool doesn't change with it (row 93).

## 0.5.1

A patch: the report of test files with hidden inputs finds two kinds it
missed, from issues #123 and #124, and says what it can't see, from #125.
The options, the exit codes and what a change selects are unchanged; the
JSON and the libraries' API only gain.

- `URL(filePath: #filePath)`, Foundation's current way to make a file URL,
  counts as a hidden input, as `URL(fileURLWithPath: #filePath)` does; so do
  `URL.init(…)`, `Foundation.URL(…)` and `.init(…)` with the type inferred.
  `file:` and `filePath:` in any other call still pass a source location on
  (row 90).
- A test file that reaches `#filePath` or `#file` through a helper of
  another file, such as an enum of a support target its test target depends
  on, is reported with the files that hold the macros: `uses #filePath
  through Tests/Support/Files.swift`, and `through` in the JSON. The tool
  follows the names of top-level declarations, each judged by itself, in
  the test targets and the targets they depend on. AffectedTestsCore gains
  `NamedDeclaration`, `SourceFacts.declarations` and
  `Selection.HiddenInput.through` (row 91).
- `--check` says, where it finds no hidden inputs, that a test that reads a
  file by a path relative to the package's folder isn't seen.
  `KNOWN-ISSUES.md` says when a change to such a file leaves the test out,
  and how to find such tests (row 92).

## 0.5.0

A project of several packages, and a check of what the tool can't read for
sure. A minor version, since a change selects differently: a change in a
package that the package depends on by path selects the tests it affects,
where 0.4.1 ran every test for one inside the package's folder and ignored
one outside it. The libraries' API breaks: `PackageModel` gives way to the
`Project` namespace, and `SelectorOptions` to `Selector.Options`. The command
gains an option and an exit code, and the JSON a format of its own for it.

- A package's local path dependencies, `.package(path:)`, directly or not,
  are followed: a changed file in one maps to its target, the targets that
  depend on it across packages are affected, and the root's test files that
  import any of them are selected. A change to such a package's
  `Package.swift` runs every test, as the package's own does. Its files that
  no target owns, its tests included, are ignored with a warning unless the
  map names them, also for a package inside the root's folder. The tool
  reads each package with `swift package describe`; the plugin writes them
  into its model, as `units`, and a model file without them still reads
  (row 88).
- Where the tool can't tell a dependency's target for sure, a product name
  that two local packages have or a target name that two packages have, a
  change that reaches it runs whole every test target that depends on the
  ambiguous target, and the tool warns of it on every run. Through the
  plugin, which knows each product's package, a product name is never
  ambiguous. `KNOWN-ISSUES.md` shows the case (row 88).
- `--check` reads the project and selects nothing: its units, each
  ambiguous dependency with the test targets it runs whole, the paths and
  `xcTestCases` names of `.affected-tests.json` that match nothing, and the
  test files with hidden inputs, as text or with `--format json`. It exits
  with 4 when it finds an ambiguity, or a path or name that matches
  nothing; the hidden inputs fail nothing. It refuses the options that only
  selecting uses. Through the plugin, SwiftPM exits with 1 and names the 4
  (row 89).
- AffectedTestsCore: the project is `Project.Model`, of `Project.Unit`s with
  their `Project.Target`s, read by a `Project.Reader` such as
  `Project.SwiftPackageReader`, with `Project.Ambiguity`; `Selector` is no
  longer generic, takes its scanner in its initializer and its options as
  `Selector.Options`; `TestMap` takes the unit it belongs to; and `Check` is
  new, with `Selector.check(source:)` and
  `Selector.checkingPaths(_:trackedFiles:in:)`. `Documentation/project.md`
  describes the model.
- The README is written for the tool's users, as swift-affected-tests-plugin's
  is, and its reference moved into `Documentation/usage.md`,
  `selection.md`, `installing.md` and `development.md` (row 86).
  swift-affected-tests-plugin's README has a section on
  `.affected-tests.json` (row 80).

## 0.4.1

A patch: an explanation that runs every test no longer calls a file
ignored. The options, exit codes, JSON and the libraries' API are
unchanged.

- When every test runs, `--explain` and `--format explain` list the
  changed files that no target owns as `No target: …`, not as
  `Ignored (no target): …`: one of them may be why everything runs, as a
  README in the package is by default since 0.4.0. A selection that
  doesn't run everything still lists them as ignored (row 85).

## 0.4.0

What a change to a file that no target owns selects, and two new reports,
from the Maintainer's review and from running the tool on a large package.
A minor version, since a change selects differently: a changed file in the
package that belongs to no target, and that the map neither maps nor names
in `unaffectedPaths`, runs every test, where 0.3.0 ignored it and warned.
The libraries' `SelectorOptions` does the same by default. The command
gains two options, the JSON two fields, and the libraries' API otherwise
only gains.

- A changed file in the package that belongs to no target runs every test,
  unless an entry of the map maps it or `unaffectedPaths` names it, and the
  explanation says why: `X belongs to no target (unaffectedPaths in
  .affected-tests.json leaves it out)`. `--run-all-on-unowned` is now the
  default; `--ignore-unowned` ignores such a file and warns of it, as 0.3.0
  did, and giving both is an error. A changed file outside the package is
  still ignored and warned of (row 31).
- `--explain`, `--format explain` and `--format json` warn of a test file
  that uses `#filePath` or `#file` and that no entry of the map names, since
  a change to a file it reads that way selects nothing for it, as
  `hiddenInputs` in the JSON. A use that only passes a source location on,
  as a parameter's default value or an argument labelled `file` or
  `filePath`, isn't counted (row 83).
- `--timings <file>`, given once for each file that `swift test
  --xunit-output` wrote, adds to the same outputs how long the selected
  tests took in that run: `Test time selected: 48.2 of 50.1 s, summed over
  1,119 timed tests`, as `testTime` in the JSON (row 84).
- swift-affected-tests' own `.affected-tests.json` maps the files its tests
  read and names those that affect no test, and its CI selects with it
  (row 82).
- The overview, `Documentation/overview.html`, is published with GitHub
  Pages (row 73), and `CHANGELOG.md` and `KNOWN-ISSUES.md` link to
  swift-affected-tests with absolute links, so that the plugin's copies of
  them work.

## 0.3.0

What a change selects and what the tool warns of, from issues #89 to #94.
A minor version, since a change selects differently: a change to
`.affected-tests.json` runs every test, and a test file that the map names
runs its own tests even when it declares a helper. The warnings on
standard error change too. The JSON and the map gain a field each, and the
libraries' API only gains.

- A changed file that belongs to no target is warned of whenever the
  selection doesn't run everything, not only when nothing runs:
  `warning: 1 changed file belongs to no target and was ignored: X`. The
  map's new `unaffectedPaths` names files that affect no tests, which are
  then left out silently and are not in the JSON's `ignoredFiles`; a file
  that a target owns, or that an entry maps, is never left out (row 76).
- `--explain`, `--format explain` and `--format json` warn of a path of the
  map that matches no file git tracks and no changed file, as
  `unmatchedPaths` in the JSON; `KNOWN-ISSUES.md` says what the check costs
  (row 77).
- A change to the package's own `.affected-tests.json`, or deleting it,
  runs every test, as a change to `Package.swift` does (row 78).
- A test file that an entry's `testFiles` maps runs its own tests when it
  declares any, helpers or not (row 79).
- A map that doesn't decode says why in the map's own words, such as
  `entry 1: testTargets must be a list of strings`, and gives the position
  of invalid JSON where the platform's decoder does (row 81).
- `KNOWN-ISSUES.md` holds what was measured of what the tool costs: the
  path check, and the first runs and builds the README gave before.

## 0.2.0

XCTest test cases that a file doesn't show, named in the map, and help on
the map, the hard cases, `--model` and CI in the tool itself. A minor
version, since two things that worked before now exit 1: a map with a key
the tool doesn't know, and `--help` followed by a word that names no topic.
The JSON gains a field, and the libraries' API only gains.

- A `func test…()` declares a test only where XCTest runs it: no
  parameters, neither `static` nor `class`, in an XCTest test case or an
  extension of one, as the next item says. A free function needs `@Test`, whatever its name, and `@Test` on a line
  of its own, or with its arguments over several lines, marks the function
  after it (row 70).
- `.affected-tests.json` takes `"xcTestCases": [...]`, name patterns with
  `*` and `?`. A class is an XCTest test case when it inherits
  `XCTestCase`, a test case of its own file or a class a pattern names, or
  when a pattern matches its own name; an extension, when it extends a
  test case of its file or a type a pattern matches. Any other class's or
  extension's `test…()` methods are a helper's, which runs the whole
  target, and the reason says which name would narrow it. `--explain`,
  `--format explain` and `--format json` report the patterns that match
  nothing, as `unusedXCTestCases` in the JSON (row 71).
- The map refuses a key it doesn't know, at its top level and in an entry,
  so that a misspelt one can't leave it empty unnoticed (row 71).
- `--help map`, `--help cases`, `--help model` and `--help ci` print the
  map's full reference, the cases the files don't settle and how to resolve
  each, the formats `--model` reads, and how the tool goes into a CI
  workflow; `Documentation/` holds the same text (rows 71 and 72). An
  unknown topic is an error.
- This repository's Linux CI runs the tests that a pull request affects,
  through the package's own plugin, before the full run (row 72).
- `Documentation/overview.html`, a high-level overview of how the tool
  finds what a change affects, with diagrams, its shortcomings and what
  would improve it (row 69).

## 0.1.4

Clearer output, a `--model` that takes what `swift package describe`
prints, and a README that starts with what to do. No option, format or exit
code is removed; the outputs gain a count, a warning and one form for file
names, and the libraries' API only gains.

- `--explain`, `--format explain` and `--format json` count the test
  declarations a selection runs, of all the package's: `Test declarations
  selected: 8 of 209`, and `testDeclarations` in the JSON. A parameterized
  test counts once (row 63).
- When nothing is selected and changed files were ignored because no target
  owns them, the tool warns on standard error and names them; the output
  and the exit status stay the same (row 61).
- Every file the outputs name is relative to the package, with `../` for
  one outside it. A file outside the package was an absolute path before,
  in `ignoredFiles`, the explanation and its reasons (row 58).
- `--model` also reads the output of `swift package describe --type json`,
  and a file of neither format is an error that says what each format found
  wrong, and where (row 59).
- No option runs everything for a changed file outside the package:
  `.affected-tests.json` maps such files, and `"testTargets": ["*"]` there
  runs every test target (row 55).
- `Scripts/coverage.sh` runs the tests one at a time, which keeps its lines
  from reading 99.9% now and then (row 67).
- The README opens with a quick start, and keeps its measurements in a
  section of their own (row 68).

## 0.1.3

What a large package's first runs found: files outside the targets,
helpers in test files, and programs that tests run. The command's options,
output formats and exit codes are unchanged; a package can add a file that
the tool reads, and the libraries' API only gains.

- A package can declare in `.affected-tests.json` at its root which test
  targets or test files a path affects, inside the package or outside it,
  such as golden files or samples beside it. Paths are `.gitignore`-style
  patterns that may leave the package with `..` but never the git
  repository that holds it; test targets and test files are patterns too,
  and a pattern that matches nothing is an error. `--explain` names the
  pattern that matched (row 53).
- A test file that also declares a helper, a type or function that isn't
  private and holds no tests, is taken as a helper: a change to it, or an
  import of an affected module in it, runs its whole test target, since
  other files may use the helper. Selections that such files reached grow
  (row 60).
- A test target that declares an executable target, or a target of a
  dynamic library product, as a dependency runs whole when a change
  affects that target: its tests run the program or load the library, and
  import neither. A `--model` file gains the optional key
  `isInDynamicLibrary` (row 54).
- Tests pin that a suite nested in a top-level type, and an
  `extension Outer.Inner`, are selected through that type (row 52).
- A pull request that changes only documentation no longer waits for a Mac
  (row 50); swift-affected-tests-plugin's README is written for its users
  (row 49), and its update after a release is automated (row 47). Row 51
  analysed a fork of this repository, in a document outside it.

## 0.1.2

The plugin with the tool prebuilt, and releases that reach it by themselves.
The command, its output, the plugin's source and the libraries' API are
unchanged.

- The plugin comes prebuilt in a package of its own,
  [swift-affected-tests-plugin](https://github.com/snofla/swift-affected-tests-plugin),
  whose `binaryTarget` names the release's artifact bundle: its first run
  downloads the tool, in about 9 s on Linux, instead of building it and
  swift-syntax, in about 64 s. This package's plugin still builds the tool
  from source; the README says which to choose (row 30).
- After each release, swift-affected-tests-plugin's Update workflow opens the
  pull request that takes it, with the bundle's checksum from `SHA256SUMS`,
  its build provenance verified and the plugin's source from the release's
  tag, and its Tag workflow tags the merge. This release is the first that
  goes that way (row 47, which closes once it has).
- `VersionTests` checks that the README's examples name the version (row 47).

## 0.1.1

Smaller binaries, and the binaries as a SwiftPM artifact bundle. The command,
its output, the plugin and the libraries' API are unchanged.

- The release's binaries are stripped of their symbols and debug information:
  Linux's from about 187 MB to 66 MB (x86_64) and 63 MB (aarch64), macOS's
  universal binary from 32.8 MB to 11.9 MB, signed again ad hoc. Each Linux
  binary is run on its own architecture before the release is published
  (row 45).
- The release also holds the three binaries as one SwiftPM artifact bundle,
  `affected-tests-0.1.1.artifactbundle.zip`, which a command plugin's
  `binaryTarget` can download in place of building the tool; its notes end with
  that `binaryTarget`. A plugin runs the bundle's binary on macOS and on Linux,
  on both architectures, before the release is published, and again from the
  published release by its URL and checksum (row 30, which stays open until
  the plugin uses it).

## 0.1.0

The first release: the `affected-tests` command, its SwiftPM command plugin,
and the libraries `AffectedTestsCore`, `AffectedTestsSyntax` and
`AffectedTestsCLI`, in Swift 6.2. Prebuilt binaries for macOS (arm64 and
x86_64) and Linux (x86_64 and aarch64, linked statically) are attached to the
release on GitHub.

- Selects the tests a change affects, from the modules the changed files
  belong to and the test files that import them, and prints arguments for
  `swift test`, a filter regex, JSON, or an explanation.
- Reads each test file with `SyntaxScanner`, built on SwiftSyntax and
  SwiftParser, or with `--scanner token` with `TokenScanner`, which needs no
  parser; the package trait `SyntaxScanner`, on by default, builds the first
  (rows 23, 25, 26 and 27).
- Takes the changed files from git, or from a list with `--changed-files`,
  whose relative paths are read from the repository's top level, and warns
  when none lies inside the package (rows 4, 5, 9, 22 and 29).
- Through the plugin, reports errors on standard error and lets a caller tell
  "no tests affected" from "all tests" (rows 7, 8, 19 and 20).
- Prints its version with `--version` (row 28).
