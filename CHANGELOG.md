# Changelog

What each release of affected-tests changes, newest first. A release is a tag
on main, such as `0.1.0`, and its rows are in `TODOs-Archive.md`. AGENTS.md,
*Releases and versions*, says what a version covers and how a release is made.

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
