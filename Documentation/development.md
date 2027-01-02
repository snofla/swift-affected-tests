# Developing affected-tests

What SwiftPM's plugins can do, as measured, how this package is built and
tested, and how a release is made.

## SwiftPM's plugins, and what was measured

**What a plugin can do.**
- On macOS the plugin runs inside SwiftPM's sandbox, and `git` works there, so
  `--disable-sandbox` is not needed. Measured on GitHub's macOS runner with
  Swift 6.2, with Homebrew's `git` and with Apple's `/usr/bin/git`.
- SwiftPM exits with 1 whenever a plugin fails, whatever status the plugin ends
  with, and prints `error: no affected tests` for `--format regex`'s 3. Measured
  with Swift 6.2.4 on Linux.
- SwiftPM shows everything a plugin writes on its own standard output, and only
  the plugin's diagnostics on standard error. So the plugin reports the tool's
  errors and warnings as diagnostics, on standard error, and standard output
  holds only the result. `--explain`'s explanation, which the tool writes on
  standard error, comes out of the plugin on standard output, after the result:
  don't capture the output of a run with `--explain`.
- A package on tools version 5.9 can use the plugin, with Swift 6.2.

**How long it takes.** A first run, and a build of the tool, are in
[KNOWN-ISSUES.md](../KNOWN-ISSUES.md#a-first-run-and-a-build), with what was
measured.

**The shell.** Both pitfalls under [Feeding it to `swift
test`](usage.md#feeding-it-to-swift-test) were measured through the plugin with
Swift 6.2.4 on Linux, where `--skip .*` ran no tests and exited 0.

## Development

```sh
swift test             # every test; the last line gives the count
swift test --disable-default-traits    # the tool without SyntaxScanner
Scripts/coverage.sh    # coverage of the whole package; --help for options
Scripts/coverage.sh --uncovered    # and, per file, what no test runs yet
```

Coverage must reach 90% of lines, regions and functions. GitHub Actions checks
it: on Linux for every push, on macOS for every pull request. On a pull request,
the Linux job first runs the tests that the package's own plugin selects against
the base branch, with this repository's own
[`.affected-tests.json`](https://github.com/snofla/swift-affected-tests/blob/main/.affected-tests.json):
its documents, scripts and CI configuration affect no tests, and the README, the
changelog and the help documents in `Documentation/` affect the tests that read
them. The full run that measures coverage still runs every test, and the run's
summary compares the two: how many tests were selected, their share of the full
run's time, and any test that failed in the full run though it wasn't selected,
which is what the selection missed. Code follows the rules in
[CONVENTIONS.md](https://github.com/snofla/swift-affected-tests/blob/main/CONVENTIONS.md);
agents also follow
[AGENTS.md](https://github.com/snofla/swift-affected-tests/blob/main/AGENTS.md).

Built and tested with Swift 6.2 on Linux and macOS by GitHub Actions. Run by
hand on Linux, as a plugin and as a standalone tool, on a sample package mixing
Swift Testing and XCTest. Every target but the plugin builds in the Swift 6
language mode, with complete concurrency checking. Not yet tested:
Xcode-generated test IDs.

The selector reaches the scanner through protocols, one per kind of fact
(`ImportScanning`, `TestDeclarationScanning`, composed into `SourceScanning`);
its initializer is generic over the scanner, `TokenScanner` unless another is
named. `SyntaxScanner` is in the `AffectedTestsSyntax` library,
so a library user who needs only `TokenScanner` doesn't build swift-syntax.

The selector works on a project: the package, as its root, and the packages it
depends on by path, as units. [project.md](project.md) describes the model,
what a unit is, and how a new kind of unit, such as an Xcode project, fits in.

## Releases

A release is a tag such as `0.1.0`: a semantic version, below 1.0 while the
interface settles, so that a minor version may break it and a patch never does.
The version covers the command's options, output formats and exit codes, the
`--format json` schema, the plugin's verb, and the public Swift API of the
libraries. `--version` prints it, and [CHANGELOG.md](../CHANGELOG.md) says what
each release changes.

Every release after 0.1.0 also holds the binaries as one SwiftPM artifact
bundle, and its notes end with the `binaryTarget` that names it. After each
release, swift-affected-tests-plugin takes the bundle in a pull request of its
own, and is tagged with the same version.
