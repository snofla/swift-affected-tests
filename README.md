# affected-tests

[![Linux](https://github.com/snofla/swift-affected-tests/actions/workflows/linux.yml/badge.svg?branch=main)](https://github.com/snofla/swift-affected-tests/actions/workflows/linux.yml)
[![macOS](https://github.com/snofla/swift-affected-tests/actions/workflows/macos.yml/badge.svg?event=pull_request)](https://github.com/snofla/swift-affected-tests/actions/workflows/macos.yml)
[![Linux coverage](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Fsnofla%2Fswift-affected-tests%2Fbadges%2Fcoverage-linux.json)](https://github.com/snofla/swift-affected-tests/actions/workflows/linux.yml)

Run only the tests a change can affect, in a SwiftPM package that uses Swift Testing, XCTest or
both.

The tool maps each changed file to its target, follows the targets that depend on it, and selects
the test files that import any of them. It reads imports, not types, so it errs toward running more
tests than needed. Keep a full test run on `main`, or nightly, as the safety net.

[The overview](https://snofla.github.io/swift-affected-tests/Documentation/overview.html) is a page
with diagrams: how the tool finds what a change affects, from imports and from
[`.affected-tests.json`](#declaring-what-a-path-affects), what each misses, and what to improve
first. GitHub Pages serves it from [`Documentation/overview.html`](Documentation/overview.html),
whose source GitHub shows.

## Quick start

Add the plugin to your package:

```swift
dependencies: [
    .package(url: "https://github.com/snofla/swift-affected-tests-plugin.git", from: "0.4.0"),
],
```

See what a change affects:

```sh
swift package affected-tests --explain                    # uncommitted changes, against HEAD
swift package affected-tests --base origin/main --explain  # everything since the merge base with main
```

In CI, run only those tests:

```sh
swift package affected-tests --base origin/main > affected.txt || exit 1
mapfile -t args < affected.txt   # bash 4+; for bash 3.2 and zsh, see below
swift test "${args[@]}"
```

`swift package affected-tests --help ci` says how to set up the job around these lines, with a
GitHub Actions workflow: which runs select, the history the checkout needs, and how to get the
reasons into the log. [Documentation/ci.md](Documentation/ci.md) holds the same text. This
repository's own Linux CI runs it that way on every pull request.

The plugin needs Swift 6.2 or later. The package that uses it may stay on an older tools version.

## Using it

### Which changes

- **By default**, the uncommitted and untracked changes against `HEAD`.
- **`--base <ref>`**: the commits since the merge base of `HEAD` and `<ref>`, such as `origin/main`.
  Add `--include-uncommitted` to take the uncommitted and untracked changes too.
- **`--changed-files <file>`**: the paths in a file, one per line, for instance from your CI
  provider. See [Options](#options).

### Reading the output

The default output, `--format args`, is one `swift test` argument per line:

| Output | Meaning |
|---|---|
| *(nothing)* | run all tests |
| `--filter` and a regex | run the selected tests |
| `--skip` and `.*` | nothing is affected: run no tests |

The regex names the selected suites, `XCTestCase` classes and free `@Test` functions:

```
^CoreTests\.(?:AddTests)/|^CoreTests\.(?:freeAdd)\(|^FeatureTests\.(?:DoubleTests)/
```

`--explain` writes on standard error why each test was selected, and what was ignored:

```
Test declarations selected: 8 of 209
AffectedTestsCoreTests: PathsTests
  - Tests/AffectedTestsCoreTests/PathsTests.swift: test file changed
Ignored (no target): ../golden/hard.stdout
```

The first line counts the selected test declarations against the package's: each function marked
`@Test`, and each `func test…()` that XCTest runs. A parameterized test counts once, and a test in
a branch of `#if` counts whether or not that branch is compiled, so Swift Testing may run a
different number.

**How long they take.** A count misleads when a few tests take most of the time: 845 of 1,119 tests
saved 2 of 50 seconds in one package. Record a whole run once, with each test's time, and pass the
file with `--timings`; the explanation then says how long the selected tests took in that run:

```sh
swift test --no-parallel --xunit-output timings.xml     # writes timings-swift-testing.xml
swift package affected-tests --base origin/main --format explain --timings timings-swift-testing.xml
```

```
Test time selected: 48.2 of 50.1 s, summed over 1,119 timed tests
```

Swift Testing writes `timings-swift-testing.xml`; XCTest writes `timings.xml`, on Linux only from a
run with `--parallel`. Give `--timings` once for each file. The time is each test's summed, so
record without `--parallel` where you can: in a parallel run a test's time includes waiting for the
others, and the sum exceeds the run's. A selected suite, test or target the file has no time for is
counted on the same line, so a file older than the tests shows. The selection itself doesn't change.

Every output names a file relative to the package, with `../` for a file outside it: `README.md`,
`../AR.md`.

### Feeding it to `swift test`

Write the output to a file and stop on an error, then read the file into an array, so that the regex
isn't split into words and `.*` isn't expanded:

```sh
swift package affected-tests --base origin/main > affected.txt || exit 1
mapfile -t args < affected.txt   # bash 4+
swift test "${args[@]}"
```

On macOS's default bash 3.2, or in zsh:

```sh
swift package affected-tests --base origin/main > affected.txt || exit 1
args=(); while IFS= read -r line; do args+=("$line"); done < affected.txt
swift test "${args[@]}"
```

Two ways to get it wrong:

- **Don't read the output from a process substitution**, `< <(swift package affected-tests …)`. The
  shell drops its exit status, so an error reads as empty output, which means "run all tests".
- **Don't pass the output unquoted.** The shell expands `.*` into the hidden files of the directory,
  and `swift test` fails.

### Other formats

| Format | Output |
|---|---|
| `--format args` | the default, above |
| `--format regex` | the regex alone; nothing and exit 0 to run all tests, nothing and exit **3** to run none |
| `--format json` | the whole selection, with the reasons for each test target |
| `--format explain` | the explanation, on standard output |

In the JSON:
- `runAllReason`, present only when all tests must run, says why.
- Otherwise `filter` is the regex, or `null` to run nothing.
- `swiftTestArguments` holds what `--format args` prints.
- `testDeclarations` is the count, as `{"selected": 739, "total": 1013}`.
- `testTime`, present only with `--timings`, is the time in seconds, as
  `{"selected": 48.24, "total": 50.06, "timedTests": 1119, "untimed": 0}`.
- `ignoredFiles` lists the changed files no target owns, but for those the map's
  [`unaffectedPaths`](#declaring-what-a-path-affects) names.
- `unusedXCTestCases`, present only when there are any, lists the names in the map's `xcTestCases`
  that match no class, superclass or extension of the test targets.
- `unmatchedPaths`, present only when there are any, lists the map's paths that match no file git
  tracks and no changed file.
- `hiddenInputs`, present only when there are any, lists the test files that use `#filePath` or
  `#file` and that no entry of the map names, as `{"file": "Tests/KitTests/GoldenTests.swift",
  "macros": ["#filePath"]}`.

Only `--format json`, `--format explain` and `--explain` count the test declarations, look for
hidden inputs and read `--timings`, since that reads every test file, and check the map's paths,
with one `git ls-files`.

Through the plugin, `--format regex`'s exit status 3 comes out as 1, the status of any error. Where a
script must tell "none" from an error, use `--format args` or `--format json`, which exit 0 whether
all, some or no tests run, or run the tool directly.

### Warnings

The tool warns on standard error, and keeps its output and exit status, in two cases.

**Changed files outside the package were ignored because no target owns them.** A changed file
inside the package that no target owns runs every test, since a test may read it, unless the map
names it (below). One outside the package, such as `../golden/hard.stdout` beside it in the
repository, is ignored, and so is one inside with `--ignore-unowned`. The warning names them, up to
ten: a test that reads such a file isn't selected, whether or not other changes select some tests.
When nothing is selected, it says so first, so that "no test depends on this" and "the tool doesn't
know these files" read differently:

```
warning: 1 changed file belongs to no target and was ignored: ../golden/hard.stdout
warning: no tests selected; 2 changed files belong to no target and were ignored: ../golden/hard.stdout, ../docs/guide.md
```

It gives none when every test runs anyway. `--explain` and `--format explain` list the files on
their *Ignored (no target)* line instead, or on a *No target* line when every test runs, since one
of them may be why. If tests depend on such a file, map it to them in
[`.affected-tests.json`](#declaring-what-a-path-affects); if none do, as for a README, name it in
the map's `unaffectedPaths`, and the tool leaves it out without a word.

**A `--changed-files` list names no path inside the package.** The paths may be relative to another
directory, or come from another checkout:

```
warning: no path in the --changed-files list (3 read) is inside the package at /repo/tools/affected; relative paths are read from /repo
```

Such a list gets only this warning. The files git reports never get it: git names them from its own
top level, so they can't miss the package by being relative to another directory.

## How it selects

1. **Changed files → targets.** Each changed file is mapped to the target whose directory holds it.
   A resource counts as a change to its target.
2. **Targets → affected modules.** The changed source targets, and every target that depends on them,
   transitively: change `Core`, and `Feature`, which depends on `Core`, is affected too.
3. **Affected modules → test files.** A test file is selected when it changed, or when it `import`s,
   or `@testable import`s, an affected module.
4. **Test files → filter.** A selected file contributes its top-level suites, `XCTestCase` classes
   and free `@Test` functions to the regex for `swift test --filter`.

### Safety rules

Where an import says too little, the tool selects more:

| Change | Result |
|---|---|
| `Package.swift`, `Package@swift-*.swift`, `Package.resolved`, [`.affected-tests.json`](#declaring-what-a-path-affects) | run **everything** |
| Helper file in a test target (no `@Test`, `@Suite`, `XCTestCase`, or `func test…()` that XCTest runs: no parameters, not `static`, in a test case or an extension of one) | run the **whole test target**; when a class inherits a base class from another file, or an extension is in a file of its own, name it in the map's [`xcTestCases`](#declaring-what-a-path-affects) |
| Test file that also declares a helper: a top-level function, variable, type or extension that holds no tests and isn't `private` or `fileprivate` | run the **whole test target**, as another file's tests may call it |
| Non-Swift file in a test target (fixtures, JSON, …) | run the **whole test target** |
| Test helper file, or test file with a helper, that imports an affected module | run the **whole test target** |
| Selected file where no suite or test names could be found | run the **whole test target** |
| Executable target, or target of a dynamic library, that a test target declares as a dependency, changed or affected | run the **whole test target**: its tests run the program or load the library, and import neither |
| File that the package's [`.affected-tests.json`](#declaring-what-a-path-affects) maps | run what its entry names, besides what the file's target selects |
| File outside every target (README, fixtures, scripts, CI configuration, …) | inside the package's folder, run **everything**, or nothing with `--ignore-unowned`; outside it, ignored; anywhere in the repository, map it, or name it in `unaffectedPaths`, in [`.affected-tests.json`](#declaring-what-a-path-affects) |
| `.build/`, `.swiftpm/` | always ignored |

## Declaring what a path affects

Some files change what tests check without belonging to a target those tests import: expected output
in `golden/`, samples a test reads from `../samples/`, a target the tests run as a separate program.
A package declares them in `.affected-tests.json` at its root, which the tool and the plugin read by
themselves:

```json
{
  "entries": [
    { "paths": ["../golden/**/*.stdout"], "testFiles": ["Tests/KitTests/OutputTests.swift"] },
    { "paths": ["Sources/analyze", "../samples"], "testTargets": ["Analyze*Tests"] }
  ]
}
```

- **A path** is relative to the package root and written as in `.gitignore`: `*` matches within one
  name, `?` one character, `**` any number of names. A path matches what it names and everything
  inside it.
- **A path may leave the package with `..`, but never the git repository that holds it**, or the
  package itself when it is in none. The part before the first wildcard is resolved, symlinks
  included, and the tool refuses the file when that leads elsewhere. `.` and `..` after a wildcard
  are refused too, since where they lead isn't known. A path only matches files inside that
  boundary.
- **An entry names** whole test targets (`testTargets`), test files (`testFiles`), or both, and each
  is a pattern too. A target's name takes `*` and `?`: `*IntegrationTests`. A test file is a path
  pattern relative to the package root that stays inside the package, and matches the Swift sources
  of test targets: `Tests/KitTests/Output*Tests.swift`, or `Tests/KitTests` for all of them. A
  pattern that matches nothing is an error, so a typo can't select nothing unnoticed. A test file
  selects its suites and free tests, also when it declares a helper: the file didn't change, so the
  helper widens nothing, and tests in other files that reach the paths through it need an entry of
  their own. A file of helpers alone runs its whole target.
- **`"testTargets": ["*"]` runs every test target** for the paths of its entry.
- **`"unaffectedPaths": ["*.md", "../.github"]`**, beside `entries`, names files that no target
  owns and that affect no tests, in paths written as an entry's are. A change to one doesn't run
  everything, gets no warning, and isn't listed in `ignoredFiles`. A file that a target owns, or
  that an entry maps, counts as such whatever it says. This repository's own
  [`.affected-tests.json`](.affected-tests.json) names its documents, scripts and CI configuration
  there, and maps the README, the changelog and the help documents to the tests that read them.
- **A mapped file still counts where it is**: a source file in a target also selects that target's
  importers. A mapped file outside every target isn't unowned, so it runs what its entries name,
  not everything.
- **A path that matches no file isn't an error**, since a change may delete the last file it
  matched. In a git repository, `--explain` and `--format json` report one that matches no file git
  tracks and no changed file, since its entry then never applies:
  `Warning: in .affected-tests.json, the path "../dta/**" matches no file`. One `git ls-files`
  lists the files; [KNOWN-ISSUES.md](KNOWN-ISSUES.md#checking-the-maps-paths) says what the check
  costs.
- **A test that reads a file beside it is pointed out.** `--explain` and `--format json` warn of a
  test file that uses `#filePath` or `#file`, as such a test does, and that no entry names, by its
  `testFiles` or by its target in `testTargets`, since a change to the file it reads selects
  nothing for it:
  `Warning: Tests/KitTests/GoldenTests.swift uses #filePath, and no entry of .affected-tests.json names it, so a change to a file it reads that way doesn't select it`.
  Name it in an entry with the paths it reads. A `#filePath` that only passes a source location on,
  as a parameter's default value (`file: StaticString = #filePath`) or an argument labelled `file`
  or `filePath`, isn't counted. This repository's own map names its two such tests.
- **A change to the map itself runs everything**, as one to `Package.swift` does, and so does
  deleting it: a change that narrows the map would otherwise run nothing.
- **A file that can't be read** is an error (exit 1), not an empty map: one that isn't JSON, an entry
  with no paths or no tests, a pattern that matches no test target or no test file, a path out of the
  repository.

With `--explain`, each reason names the pattern that matched:

```
Tests/KitTests/OutputTests.swift: ../golden/cases/hard.stdout changed, which .affected-tests.json maps with "../golden/**/*.stdout" to it
```

The map also names XCTest test cases that a file doesn't show, in `"xcTestCases": ["BaseTestCase"]`.
`affected-tests --help map` describes the whole file, `xcTestCases` included, and
[Documentation/map.md](Documentation/map.md) holds the same text.

## Options

| Option | What it does |
|---|---|
| `--base <ref>` | Take the commits since the merge base of `HEAD` and `<ref>`. |
| `--include-uncommitted` | Also take uncommitted and untracked files; the default without `--base`. |
| `--changed-files <file>` | Read the changed paths from a file, one per line; `-` reads standard input. |
| `--package-path <dir>` | The package root; the current directory by default. |
| `--model <file>` | Read the package from a file instead of running `swift package describe`. |
| `--run-all-on-unowned` | The default: run everything when a changed file in the package belongs to no target, and the map neither maps it nor names it in `unaffectedPaths`. |
| `--ignore-unowned` | Ignore such a file instead, and warn of it, as before 0.4.0. |
| `--scanner syntax` | The default: read each Swift file's imports and tests from its syntax tree. |
| `--scanner token` | Read them from its tokens, with no parser. |
| `--format args`, `regex`, `json`, `explain` | The output, as [Other formats](#other-formats) says. |
| `--explain` | Also write the explanation on standard error. |
| `--timings <file>` | With `json`, `explain` or `--explain`, also say how long the selected tests took in a recorded run, from a file that `swift test --xunit-output` wrote; once for each file. |
| `--version` | Print the version. |
| `-h`, `--help` | Print the usage. |
| `--help map`, `--help cases`, `--help model`, `--help ci` | Print a topic: [the map](Documentation/map.md), [the hard cases](Documentation/cases.md), [the `--model` formats](Documentation/model.md), [the tool in CI](Documentation/ci.md). |

The exit status is 0 for success, 1 for an error, and 3 when `--format regex` has nothing to run.

**`--changed-files`** takes the paths your CI provider gives. Relative paths are read from the top
level of the git repository that holds the package, as `git diff --name-only` and CI providers name
files, so a package in a subdirectory of its repository works too. Outside git, they are read from
the package root. A file that can't be read is an error (exit 1); an empty one means nothing
changed. Through the plugin, pass a file: SwiftPM gives a command plugin's tool no standard input, so
`-` is an error there.

**`--model`** reads either the output of `swift package describe --type json`, saved with
`swift package describe --type json > package.json`, or the tool's own model, which is how the plugin
passes the package in. The file's paths are absolute: make it from the checkout the tool runs on, at
the same path, and again when `Package.swift` changes. A file from another commit or another
directory selects against targets that aren't there. A file of neither format is an error (exit 1)
that says what each format found wrong:

```
error: package.json is no package model: as the model the plugin writes, no "root"; as the output of `swift package describe --type json`, no "path"
```

### Scanners

The tool reads each test file's imports and test declarations with one of two scanners:

- **`--scanner syntax`**, the default: `SyntaxScanner` parses the file with SwiftParser and reads
  the syntax tree, so raw strings, regex literals, string interpolation, `#if` blocks and qualified
  attributes such as `@Testing.Test` are read as the compiler reads them.
- **`--scanner token`**: `TokenScanner` blanks comments and strings, then reads tokens and brace
  depth, with no parser. It is the tool's first scanner, kept for comparison and for those who don't
  want swift-syntax.

`SyntaxScanner` is built into the tool only with the package's `SyntaxScanner` trait, which is on by
default. Without the trait, `--scanner syntax`, and a run that names no scanner, fail with an error
that says so; the tool doesn't fall back to the token scanner.

Both find the same facts for ordinary code, and `ScannersTests` checks each expectation for both.
The token scanner also blanks regex literals, telling a bare `/…/` from division as Swift's lexer
does, by whether the `/` is bound to the token before it or the one after; `RegexLiteralTests`
checks that against swift-syntax's lexer for every Swift keyword. It reads a keyword after `.` as a
member name, sees qualified attributes such as `@Testing.Test`, and counts `XCTestCase` only as a
superclass or an extended type. The words and scalars these rules read are listed in
`Sources/AffectedTestsCore/TokenRules.swift`, where a rule grows when a case turns up. Without a
parser it remains a set of rules for the common cases, so for code it doesn't foresee, trust the
syntax scanner.

## Other ways to install

Two packages offer the plugin, with the same verb and the same options:

- **[swift-affected-tests-plugin](https://github.com/snofla/swift-affected-tests-plugin)**, in the
  [quick start](#quick-start), holds only the plugin and the tool prebuilt, from a release's artifact
  bundle. Its first run downloads the bundle, which SwiftPM checks against the checksum in its
  manifest, and builds nothing; SwiftPM doesn't fetch swift-syntax at all. Its version is the
  version of the tool it holds.
- **This package** builds the tool from source. Use it to run a branch or a local copy of the tool,
  or to build the tool instead of downloading it.

Both need Swift 6.2 or later, the tools version of their manifests. The package that uses them may
stay on an older tools version.

### Building from source

Add this package as a dependency, from a release, a path or a branch:

```swift
dependencies: [
    .package(url: "https://github.com/snofla/swift-affected-tests.git", from: "0.4.1"),
    // or .package(path: "../affected-tests"), or .package(url: "…", branch: "main")
],
```

The tool depends on [swift-syntax](https://github.com/swiftlang/swift-syntax), which SwiftPM fetches
from GitHub and builds with it, so the plugin's first run takes longer; later runs reuse the build.
The package's default trait, `SyntaxScanner`, brings it in. Turn the trait off, which needs tools
version 6.1 or later in the package that uses it, and the tool is built without swift-syntax and
without its default scanner, so every run then needs `--scanner token`. SwiftPM still fetches
swift-syntax, but doesn't build it:

```swift
dependencies: [
    .package(path: "../affected-tests", traits: []),
],
```

### From a release

Each release on GitHub carries the tool prebuilt, so that CI can run it without building
swift-syntax:
- one universal binary for macOS, arm64 and x86_64;
- one for Linux on x86_64 and one on aarch64, linked statically, so that they run on any
  distribution.

All are stripped. Each archive holds the binary and the license. `SHA256SUMS` lists their checksums,
and each has a build provenance attestation that `gh attestation verify` checks:

```sh
VERSION=0.4.1
ARCHIVE=affected-tests-$VERSION-linux-x86_64.tar.gz   # or -linux-aarch64, -macos
gh release download "$VERSION" --repo snofla/swift-affected-tests \
  --pattern "$ARCHIVE" --pattern SHA256SUMS
grep " $ARCHIVE\$" SHA256SUMS | shasum -a 256 -c -
gh attestation verify "$ARCHIVE" --repo snofla/swift-affected-tests
tar -xzf "$ARCHIVE" affected-tests
./affected-tests --version
```

Without `gh`, the same files are at
`https://github.com/snofla/swift-affected-tests/releases/download/$VERSION/$ARCHIVE`. The binary
still runs `swift package describe`, so it needs a Swift toolchain on the machine. The releases are
built and tested with Swift 6.2.

### As a standalone tool

```sh
swift build -c release --package-path path/to/affected-tests
AT=path/to/affected-tests/.build/release/affected-tests

$AT --package-path . --base origin/main --explain
```

Add `--disable-default-traits` to the build for a tool without swift-syntax, and pass
`--scanner token` on every run. The standalone tool reads the package with
`swift package describe --type json`.

## Known limits

- **Granularity is per file**, not per test: a selected file runs all its suites.
- **Imports are a proxy.** A test file that imports `Feature` is selected when anything in `Feature`,
  or in its dependencies, changes, whether or not the test touches the changed code.
- **Transitive visibility.** A file importing only `Feature` that uses a type re-exported from `Core`
  is still covered, because `Feature` depends on `Core` and so counts as affected.
- **Macros.** A changed macro target affects the targets that depend on it, and so their importers.
  Changes to the `Testing` library itself or to external dependencies are caught only through
  `Package.resolved`.
- **A test that runs a program** of the package, an executable or a dynamic library it loads from
  the build folder, is reached through no import. Declare the target as a dependency of the test
  target, `.testTarget(name: "ToolTests", dependencies: ["tool"])`, which SwiftPM accepts and which
  also builds it before the tests, and a change that affects it runs the whole test target. Or name
  the test in [`.affected-tests.json`](#declaring-what-a-path-affects).
- **Local path dependencies**, other packages in the repository, are not followed yet; changes there
  are ignored. A change there runs everything only when the dependency lies inside the package's
  folder, as any file there that no target owns does. A file outside it is ignored unless
  [`.affected-tests.json`](#declaring-what-a-path-affects) maps it.
- **SwiftPM only.** Xcode projects and workspaces are not supported in this version.
- **Swift scanning is syntactic.** The scanner reads each file on its own, with no types resolved
  (see [Scanners](#scanners)). When it finds no test names, the tool runs the whole test target.
- **Hard cases**, where a file says too little and the tool runs more tests than it needs, such as
  an XCTest base class in another file: `affected-tests --help cases` lists each, with how to
  resolve and check it, and [Documentation/cases.md](Documentation/cases.md) holds the same text.

[KNOWN-ISSUES.md](KNOWN-ISSUES.md) says what the tool does that costs more than it should, with what
was measured.

Ideas for the next version: local path-dependency packages, and Xcode projects
(`xcodebuild -only-testing`).

## SwiftPM's plugins, and what was measured

**What a plugin can do.**
- On macOS the plugin runs inside SwiftPM's sandbox, and `git` works there, so `--disable-sandbox` is
  not needed. Measured on GitHub's macOS runner with Swift 6.2, with Homebrew's `git` and with
  Apple's `/usr/bin/git`.
- SwiftPM exits with 1 whenever a plugin fails, whatever status the plugin ends with, and prints
  `error: no affected tests` for `--format regex`'s 3. Measured with Swift 6.2.4 on Linux.
- SwiftPM shows everything a plugin writes on its own standard output, and only the plugin's
  diagnostics on standard error. So the plugin reports the tool's errors and warnings as
  diagnostics, on standard error, and standard output holds only the result. `--explain`'s
  explanation, which the tool writes on standard error, comes out of the plugin on standard output,
  after the result: don't capture the output of a run with `--explain`.
- A package on tools version 5.9 can use the plugin, with Swift 6.2.

**How long it takes.** A first run, and a build of the tool, are in
[KNOWN-ISSUES.md](KNOWN-ISSUES.md#a-first-run-and-a-build), with what was measured.

**The shell.** Both pitfalls under [Feeding it to `swift test`](#feeding-it-to-swift-test) were
measured through the plugin with Swift 6.2.4 on Linux, where `--skip .*` ran no tests and exited 0.

## Development

```sh
swift test             # 277 Swift Testing tests
swift test --disable-default-traits    # 278: the tool without SyntaxScanner
Scripts/coverage.sh    # coverage of the whole package; --help for options
Scripts/coverage.sh --uncovered    # and, per file, what no test runs yet
```

Coverage must reach 90% of lines, regions and functions. GitHub Actions checks it: on Linux for every
push, on macOS for every pull request. On a pull request, the Linux job first runs the tests that the
package's own plugin selects against the base branch, with this repository's own
[`.affected-tests.json`](.affected-tests.json): its documents, scripts and CI configuration affect no
tests, and the README, the changelog and the help documents in `Documentation/` affect the tests that
read them. Code follows the rules in [CONVENTIONS.md](CONVENTIONS.md);
agents also follow [AGENTS.md](AGENTS.md).

Built and tested with Swift 6.2 on Linux and macOS by GitHub Actions. Run by hand on Linux, as a
plugin and as a standalone tool, on a sample package mixing Swift Testing and XCTest. Every target
but the plugin builds in the Swift 6 language mode, with complete concurrency checking. Not yet
tested: Xcode-generated test IDs.

The selector reaches the scanner through protocols, one per kind of fact (`ImportScanning`,
`TestDeclarationScanning`, composed into `SourceScanning`), and is generic over it. `SyntaxScanner`
is in the `AffectedTestsSyntax` library, so a library user who needs only `TokenScanner` doesn't
build swift-syntax.

## Releases

A release is a tag such as `0.1.0`: a semantic version, below 1.0 while the interface settles, so
that a minor version may break it and a patch never does. The version covers the command's options,
output formats and exit codes, the `--format json` schema, the plugin's verb, and the public Swift
API of the libraries. `--version` prints it, and [CHANGELOG.md](CHANGELOG.md) says what each release
changes.

Every release after 0.1.0 also holds the binaries as one SwiftPM artifact bundle, and its notes end
with the `binaryTarget` that names it. After each release, swift-affected-tests-plugin takes the
bundle in a pull request of its own, and is tagged with the same version.

## License

MIT; see [LICENSE](LICENSE).
