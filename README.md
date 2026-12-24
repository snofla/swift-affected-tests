# affected-tests

[![Linux](https://github.com/snofla/swift-affected-tests/actions/workflows/linux.yml/badge.svg?branch=main)](https://github.com/snofla/swift-affected-tests/actions/workflows/linux.yml)
[![macOS](https://github.com/snofla/swift-affected-tests/actions/workflows/macos.yml/badge.svg?event=pull_request)](https://github.com/snofla/swift-affected-tests/actions/workflows/macos.yml)
[![Linux coverage](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Fsnofla%2Fswift-affected-tests%2Fbadges%2Fcoverage-linux.json)](https://github.com/snofla/swift-affected-tests/actions/workflows/linux.yml)

Run only the tests that a change can affect, for SwiftPM packages using Swift Testing and/or XCTest.

This is the **coarse first version**: it correlates *imports* with *tests*. It does no
semantic analysis, so it errs on the side of running more tests than strictly needed.

## How it selects

1. **Changed files → targets.** Each changed file (from `git diff`) is mapped to the target whose
   directory contains it. Resources count as a change to their target.
2. **Targets → affected modules.** Changed source targets plus every target that depends on them,
   transitively (change `Core`, and `Feature` that depends on `Core` is affected too).
3. **Affected modules → test files.** A test file is selected when it `import`s (or `@testable import`s)
   an affected module, or when the test file itself changed.
4. **Test files → filter.** A selected file contributes its top-level suites / `XCTestCase` classes
   and top-level `@Test` functions, giving a regex for `swift test --filter`:

   ```
   ^CoreTests\.(?:AddTests)/|^CoreTests\.(?:freeAdd)\(|^FeatureTests\.(?:DoubleTests)/
   ```

### Safety rules (when it widens the selection)

| Change | Result |
|---|---|
| `Package.swift`, `Package@swift-*.swift`, `Package.resolved` | run **everything** |
| Helper file in a test target (no `@Test`/`@Suite`/`XCTestCase`/`func test…`) | run the **whole test target** |
| Test file that also declares a helper: a top-level function, variable, type or extension that holds no tests and isn't `private` or `fileprivate` | run the **whole test target**, as another file's tests may call it |
| Non-Swift file in a test target (fixtures, JSON, …) | run the **whole test target** |
| Test helper file, or test file with a helper, that imports an affected module | run the **whole test target** |
| Selected file where no suite/test names could be found | run the **whole test target** |
| Executable target, or target of a dynamic library, that a test target declares as a dependency, changed or affected | run the **whole test target**: its tests run the program or load the library, and import neither |
| File that the package's [`.affected-tests.json`](#declaring-what-a-path-affects) maps | run what its entry names, besides what the file's target selects |
| File outside every target (README, CI config, …) | ignored; inside the package's folder, run everything with `--run-all-on-unowned`; anywhere in the repository, name it in [`.affected-tests.json`](#declaring-what-a-path-affects) |
| `.build/`, `.swiftpm/` | always ignored |

## Usage

### As a SwiftPM command plugin

Two packages offer the plugin, with the same verb and the same options:

- [swift-affected-tests-plugin](https://github.com/snofla/swift-affected-tests-plugin)
  holds only the plugin and the tool prebuilt, from a release's artifact
  bundle (see [Releases](#releases)). Its first run downloads the bundle, which
  SwiftPM checks against the checksum in its manifest, and builds nothing;
  SwiftPM doesn't fetch swift-syntax at all. Measured on Linux with Swift
  6.2.4, from a sample package's clean first `swift package affected-tests`:
  8 s, of which 5.5 s is the 52.6 MB download; on GitHub's runners the
  download took 2.5 s to 3.8 s, on macOS and on Linux. Its CI runs the plugin
  on macOS and on Linux, x86_64 and arm64, after every change.

  ```swift
  dependencies: [
      .package(url: "https://github.com/snofla/swift-affected-tests-plugin.git", from: "0.1.1"),
  ],
  ```

  Its version is the version of the tool it holds.
- This package builds the tool from source, as below. Use it to run a branch
  or a local copy of the tool, or to build the tool instead of downloading it.

Both need Swift 6.2 or later, the tools version of their manifests. The
package that uses them may stay on an older tools version (measured: 5.9,
with Swift 6.2).

Built from source, the tool depends on
[swift-syntax](https://github.com/swiftlang/swift-syntax), which SwiftPM
fetches from GitHub and builds with it, so the plugin's first run takes
longer. The package's default trait, `SyntaxScanner`, brings it in; turn
the trait off and the tool is built without swift-syntax and without its
default scanner, so every run then needs `--scanner token` (see
[Scanners](#scanners)). SwiftPM still fetches swift-syntax, but doesn't build
it. Measured on Linux with 4 cores, from a sample package's clean first
`swift package affected-tests`, which builds the tool for debugging: 63.7 s
with the trait, 7.9 s without it. Later runs reuse the build.

To build it from source, add this package as a dependency, from a release
(see [Releases](#releases)), a path or a branch:

```swift
dependencies: [
    .package(url: "https://github.com/snofla/swift-affected-tests.git", from: "0.1.3"),
    // or .package(path: "../affected-tests"), or .package(url: "…", branch: "main")
],
```

Or, without swift-syntax, which needs tools version 6.1 or later in the package
that uses it:

```swift
dependencies: [
    .package(path: "../affected-tests", traits: []),
],
```

Then:

```sh
# Local loop: uncommitted + untracked changes vs HEAD
swift package affected-tests --explain

# CI / pull request: everything since the merge base with main
swift package affected-tests --base origin/main --explain
```

On macOS the plugin runs inside SwiftPM's sandbox, and `git` works there, so
`--disable-sandbox` is not needed. That was measured on GitHub's macOS runner
with Swift 6.2, with Homebrew's `git` and with Apple's `/usr/bin/git`.

SwiftPM exits with 1 whenever a plugin fails, whatever status the plugin
ends with. So `--format regex`'s exit status 3, "no tests are affected", comes
out of the plugin as 1, like an error (measured with Swift 6.2.4 on Linux).
Through the plugin, use `--format args` (the default) or `--format json`
instead: both say on standard output whether to run all tests, some or none,
and exit 0 in all three cases, so exit 1 means an error and nothing else.

SwiftPM shows everything a plugin writes on its own standard output, and only
the plugin's diagnostics on standard error. So the plugin reports the tool's
errors and warnings as diagnostics, on standard error, and standard output
holds only the result. `--explain`'s explanation, which the tool writes to standard error,
comes out of the plugin on standard output, after the result: don't capture
the output of a run with `--explain`.

### From a release

Each release on GitHub carries the tool prebuilt, so that CI can run it
without building swift-syntax: one universal binary for macOS (arm64 and
x86_64), and one for Linux on x86_64 and on aarch64, linked statically, so
that it runs on any distribution; all are stripped. Each archive holds the
binary and the license; `SHA256SUMS` lists their checksums, and each has a
build provenance attestation that `gh attestation verify` checks:

```sh
VERSION=0.1.3
ARCHIVE=affected-tests-$VERSION-linux-x86_64.tar.gz   # or -linux-aarch64, -macos
gh release download "$VERSION" --repo snofla/swift-affected-tests \
  --pattern "$ARCHIVE" --pattern SHA256SUMS
grep " $ARCHIVE\$" SHA256SUMS | shasum -a 256 -c -
gh attestation verify "$ARCHIVE" --repo snofla/swift-affected-tests
tar -xzf "$ARCHIVE" affected-tests
./affected-tests --version
```

Without `gh`, the same files are at
`https://github.com/snofla/swift-affected-tests/releases/download/$VERSION/$ARCHIVE`.
The binary still runs your own `swift package describe`, so it needs a Swift
toolchain on the machine; the releases are built and tested with Swift 6.2.
[swift-affected-tests-plugin](https://github.com/snofla/swift-affected-tests-plugin)
runs these binaries through the plugin; this package's own plugin builds the
tool from source.

### As a standalone tool

```sh
swift build -c release --package-path path/to/affected-tests
AT=path/to/affected-tests/.build/release/affected-tests

$AT --package-path . --base origin/main --explain
```

Add `--disable-default-traits` to the build for a tool without swift-syntax,
and pass `--scanner token` on every run. Measured on Linux with 4 cores, a clean
release build of the tool takes 9.2 s that way and 313.4 s with the trait, and
the binary is 0.9 MB instead of 38.5 MB.

The standalone tool reads the package with `swift package describe --type json`.

### Feeding the result to `swift test`

The default output (`--format args`) is one `swift test` argument per line:

| Output | Meaning |
|---|---|
| *(nothing)* | run all tests |
| `--filter` + regex | run the selected tests |
| `--skip` + `.*` | nothing affected, run no tests |

Write it to a file first and stop on an error, then read it into an array so
that the regex is not word-split and `.*` is not glob-expanded:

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

Don't read it straight from a process substitution, `< <(swift package
affected-tests …)`: the shell drops its exit status, so an error reads as empty
output, which means "run all tests". And don't pass it unquoted: the shell
expands `--skip .*` into the names of the hidden files in the directory, and
`swift test` fails. Both measured through the plugin with Swift 6.2.4 on Linux,
where `--skip .*` ran no tests and exited 0.

When nothing is selected and changed files were ignored because no target owns them, the tool
warns on standard error and names them, up to ten, so that "no test depends on this" and "the tool
doesn't know these files" read differently:

```
warning: no tests selected; 2 changed files belong to no target and were ignored: ../golden/hard.stdout, docs/guide.md
```

The output and the exit status stay the same. `--explain` and `--format explain` list the files on
their *Ignored (no target)* line instead, and a `--changed-files` list that misses the package gets
only its own warning. A file a test depends on can be named in
[`.affected-tests.json`](#declaring-what-a-path-affects).

Other formats:

- `--format regex`: just the regex; prints nothing and exits **3** when no tests are affected,
  prints nothing and exits 0 when everything must run. Through the plugin, SwiftPM turns the 3
  into **1**, the status of any error, and prints `error: no affected tests`; where a script
  needs to tell the two apart, use `--format args` or `--format json`, or run the tool directly.
- `--format json`: the full selection, with reasons per test target. A `runAllReason`, which is left
  out otherwise, means run all tests; else a `filter` means run those, and `"filter": null`
  means run none.
  `swiftTestArguments` holds what `--format args` prints. `testDeclarations` counts the tests the
  selection runs, of all the package's, as `{"selected": 739, "total": 1013}`.
- `--format explain` / `--explain`: a human-readable explanation (`--explain` writes it to stderr).
  It starts with the same count, as `Test declarations selected: 739 of 1,013`.

The count shows at a glance what selecting saved. It counts declarations, read from the test files:
each function marked `@Test`, and each `func test…()` without parameters, as XCTest runs them. So a
parameterized test counts once, however many arguments it runs with, and a test in a branch of `#if`
counts whether or not that branch is compiled: on this package, Swift Testing runs two tests fewer
than the count, or one fewer without the default trait. Only these two formats count, since that
reads every test file; `args` and `regex` don't.

Every output names a file relative to the package, with `../` for a file outside it: `README.md`,
`../AR.md`. That holds for the JSON's `ignoredFiles`, the explanation's *Ignored (no target)* line
and its reasons, and the warning above.

### Other inputs

- `--changed-files <file>` or `--changed-files -` (stdin): supply the changed paths yourself, e.g. from
  your CI provider. Relative paths are resolved against the top level of the git repository that holds
  the package, as `git diff --name-only` and CI providers give them, so a package in a subdirectory of
  its repository works too; outside git, against the package root. A file that can't be read is an
  error (exit 1); an empty one means nothing changed. Through the plugin, pass a file: SwiftPM gives a
  command plugin's tool no standard input, so `-` is an error there. When the list names paths and none of them is
  inside the package, the tool selects nothing, as for any change elsewhere, and warns on stderr,
  naming the package root and what relative paths were read from:

  ```
  warning: no path in the --changed-files list (3 read) is inside the package at /repo/tools/affected; relative paths are read from /repo
  ```

  The output and the exit status stay the same. The files git reports get no such warning: git names
  them from its own top level, so they can't miss the package by being relative to another directory.
- `--model <file>`: read the package from a file instead of running `swift package describe`:
  either that command's output, `swift package describe --type json > package.json`, or the tool's
  own model, which is how the plugin passes the package in. Its paths are absolute, so make the file
  from the checkout the tool runs on, at the same path, and again when `Package.swift` changes: a
  file from another commit or another directory selects against targets that aren't there. A file
  that is neither format is an error (exit 1) that says what each format found wrong:

  ```
  error: package.json is no package model: as the model the plugin writes, no "root"; as the output of `swift package describe --type json`, no "path"
  ```

### Declaring what a path affects

Some files change what tests check without belonging to the target those tests import: expected
output in `golden/`, samples a test reads from `../samples/`, a target the tests run as a separate
program. A package declares them in `.affected-tests.json` at its root, which the tool and the
plugin read by themselves:

```json
{
  "entries": [
    { "paths": ["../golden/**/*.stdout"], "testFiles": ["Tests/KitTests/OutputTests.swift"] },
    { "paths": ["Sources/analyze", "../samples"], "testTargets": ["Analyze*Tests"] }
  ]
}
```

- **A path** is relative to the package root and written as in `.gitignore`: `*` matches within
  one name, `?` one character, `**` any number of names, and a path matches what it names and
  everything inside it.
- **A path may leave the package with `..`, but never the git repository that holds it**, or the
  package itself when it is in none. Its part before the first wildcard is resolved, symlinks
  included, and the tool refuses the file when that leads elsewhere; `.` and `..` after a wildcard
  are refused too, since where they lead isn't known. A path can only match files inside that
  boundary.
- **An entry names** whole test targets (`testTargets`), test files (`testFiles`), or both, and
  each is a pattern too. A target's name takes `*` and `?`: `*IntegrationTests`. A test file is a
  path pattern relative to the package root that stays inside the package, and matches the Swift
  sources of test targets: `Tests/KitTests/Output*Tests.swift`, or `Tests/KitTests` for all of
  them. A pattern that matches nothing is an error, so a typo can't select nothing unnoticed. A
  test file selects its suites and free tests; a helper file runs its whole target.
- **A mapped file still counts where it is**: a source file in a target also selects that target's
  importers. A mapped file outside every target isn't unowned, so `--run-all-on-unowned` doesn't run
  everything for it.
- **A file that can't be read** (not JSON, an entry with no paths or no tests, a pattern that
  matches no test target or no test file, a path out of the repository) is an error (exit 1), not an empty
  map. With `--explain`, each reason names the pattern that matched; a file outside the package is
  named relative to the package, as the pattern is:

  ```
  Tests/KitTests/OutputTests.swift: ../golden/cases/hard.stdout changed, which .affected-tests.json maps with "../golden/**/*.stdout" to it
  ```

### Scanners

The tool reads each test file's imports and test declarations with one of two scanners:

- `--scanner syntax` (the default): `SyntaxScanner` parses the file with SwiftParser and reads the
  syntax tree, so raw strings, regex literals, string interpolation, `#if` blocks and qualified
  attributes such as `@Testing.Test` are read as the compiler reads them.
- `--scanner token`: `TokenScanner` blanks comments and strings, then reads tokens and brace depth,
  with no parser. It is the tool's first scanner, kept for comparison and for those who don't want
  swift-syntax.

`SyntaxScanner` is built into the tool only with the package's `SyntaxScanner` trait, which is on
by default. Without the trait, `--scanner syntax`, and a run that names no scanner, fail with an
error that says so; the tool doesn't fall back to the token scanner.

Both find the same facts for ordinary code, and `ScannersTests` runs each expectation for both. The
token scanner also blanks regex literals, telling a bare `/…/` from division as Swift's lexer does,
by whether the `/` is bound to the token before it or the one after; `RegexLiteralTests` checks that
against swift-syntax's lexer for every Swift keyword. It reads a keyword after `.` as a member name,
sees qualified attributes such as `@Testing.Test`, and counts `XCTestCase` only as a superclass or
an extended type. The words and scalars these rules read are listed in
`Sources/AffectedTestsCore/TokenRules.swift`, where a rule grows when a case turns up. Without a
parser it remains a set of rules for the common cases, so for code it doesn't foresee, the syntax
scanner is the one to trust.

## Known limits of the import heuristic

- **Granularity is per file**, not per test: a selected file runs all its suites.
- **Imports are a proxy.** A test file that imports `Feature` is selected when anything in `Feature`
  (or its dependencies) changes, whether or not the test touches the changed code.
- **Transitive visibility.** A file importing only `Feature` that uses a type re-exported from `Core`
  is still covered, because `Feature` depends on `Core` and so counts as affected.
- **Macros.** A changed macro target affects targets that depend on it, and thus their importers.
  Changes to the `Testing` library itself or to external dependencies are only caught via
  `Package.resolved`.
- **A test that runs a program** of the package, an executable or a dynamic library it loads from
  the build folder, is reached through no import. Declare the target as a dependency of the test
  target (`.testTarget(name: "ToolTests", dependencies: ["tool"])`), which SwiftPM accepts and which
  also builds it before the tests, and a change that affects it runs the whole test target; or name
  the test in [`.affected-tests.json`](#declaring-what-a-path-affects).
- **Local path dependencies** (other packages in the repo) are not followed yet; changes there are
  ignored. `--run-all-on-unowned` runs everything for them only when the dependency lies inside the
  package's folder: it covers files inside the package, and a file outside it is ignored unless
  [`.affected-tests.json`](#declaring-what-a-path-affects) maps it; `"testTargets": ["*"]` there runs
  every test target.
- **SwiftPM only.** Xcode projects / workspaces are not supported in this version.
- **Swift scanning is syntactic.** The scanner reads each file on its own, with no types resolved:
  `SyntaxScanner` parses it, `TokenScanner` reads its tokens (see [Scanners](#scanners)). When no
  test names are found, the tool falls back to running the whole test target. The selector reaches
  the scanner through protocols, one per kind of fact (`ImportScanning`, `TestDeclarationScanning`,
  composed into `SourceScanning`), and is generic over it; `SyntaxScanner` is in the
  `AffectedTestsSyntax` library, so a library user who needs only `TokenScanner` doesn't build
  swift-syntax.

Keep a full test run on `main` (or nightly) as the safety net.

## Development

```sh
swift test             # 207 Swift Testing tests
swift test --disable-default-traits    # 208: the tool without SyntaxScanner
Scripts/coverage.sh    # coverage of the whole package; --help for options
Scripts/coverage.sh --uncovered    # and, per file, what no test runs yet
```

Coverage must reach 90% of lines, regions and functions. GitHub Actions checks
it: on Linux for every push, on macOS for every pull request. Code follows the
rules in [CONVENTIONS.md](CONVENTIONS.md); agents also follow
[AGENTS.md](AGENTS.md).

Built and tested with Swift 6.2 on Linux and macOS by GitHub Actions. Run by hand on Linux, as a
plugin and as a standalone tool, on a sample package mixing Swift Testing and XCTest. Every target
but the plugin builds in the Swift 6 language mode, with complete concurrency checking. Not yet
tested: Xcode-generated test IDs.

## Ideas for the next version

- Local path-dependency packages and Xcode projects (`xcodebuild -only-testing`).

## Releases

A release is a tag such as `0.1.0`: a semantic version, below 1.0 while the
interface settles, so that a minor version may break it and a patch never
does. The version covers the command's options, output formats and exit
codes, the `--format json` schema, the plugin's verb, and the public Swift API
of the libraries. `--version` prints it, and [CHANGELOG.md](CHANGELOG.md) says
what each release changes. Every release after 0.1.0 also holds the binaries
as one SwiftPM artifact bundle, and its notes end with the `binaryTarget` that
names it. After each release, swift-affected-tests-plugin takes the bundle in
a pull request of its own, and is tagged with the same version.

## License

MIT; see [LICENSE](LICENSE).
