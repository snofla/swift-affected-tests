# affected-tests

[![Linux](https://github.com/snofla/swift-affected-tests/actions/workflows/linux.yml/badge.svg?branch=main)](https://github.com/snofla/swift-affected-tests/actions/workflows/linux.yml)
[![macOS](https://github.com/snofla/swift-affected-tests/actions/workflows/macos.yml/badge.svg?event=pull_request)](https://github.com/snofla/swift-affected-tests/actions/workflows/macos.yml)
[![Linux coverage](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Fsnofla%2Fswift-affected-tests%2Fbadges%2Fcoverage-linux.json)](https://github.com/snofla/swift-affected-tests/actions/workflows/linux.yml)

Run only the tests a change can affect, in a Swift package: any directory with a
`Package.swift`, whether that is your whole repository or one folder of it. Its
tests may use Swift Testing, XCTest or both.

`swift package affected-tests` looks at what changed in git, works out which of
your package's modules that touches, and prints the `swift test` arguments that
run just the tests that import them. It reads imports, not types, so it errs
toward running more tests than needed: keep a full test run on `main`, or
nightly, as the safety net.

```console
$ swift package affected-tests --explain
--filter
^CoreTests\.(?:addsTwoNumbers)\(|^FeatureTests\.(?:DoubleTests)/
Test declarations selected: 3 of 3
Changed modules: Core
Affected through dependencies: Feature
CoreTests: addsTwoNumbers()
  - Tests/CoreTests/AddTests.swift: imports Core
FeatureTests: DoubleTests
  - Tests/FeatureTests/DoubleTests.swift: imports Feature
```

Here a change to `Core` selects the tests that import `Core`, and the tests that
import `Feature`, which depends on it: in this small package, all three of its
tests.

- [Where it works](#where-it-works)
- [Add it to your package](#add-it-to-your-package)
- [Find the affected tests](#find-the-affected-tests)
- [Run only those tests](#run-only-those-tests)
- [Declare what a path affects](#declare-what-a-path-affects)
- [When the selection looks wrong](#when-the-selection-looks-wrong)
- [Documentation](#documentation)

## Where it works

**A package that is the whole repository**, such as a library or a server
written in Swift: on each pull request, CI runs the tests that the branch's
changes affect, with `--base origin/main`, and `main` keeps a full run. This
repository works that way.

**Your own changes, before you commit.** Without `--base`, the tool compares
your uncommitted and untracked changes with `HEAD`, so `swift test` can run what
you've touched while you work.

**A package in a folder of a larger repository**, such as `Packages/Core` beside
an app, or one of several packages side by side. Run the plugin from the
package's folder; git names the changed files from the top of the repository,
and the tool selects for those in the package, and those beside it that the map
names. Each package that should select its tests adds the plugin, and runs it on
its own.

**Packages that depend on each other by path**, such as an app's package that
uses `../Core` with `.package(path:)`. A change in `Core` selects the app's
tests that import what it affects, through every package in between, and a
change to `Core`'s `Package.swift` runs every test. `Core`'s own tests aren't
the app's: the tool selects them when it runs in `Core`.
[Documentation/project.md](Documentation/project.md) says how the tool models a
project of packages.

**An Xcode project whose code lives in packages.** Each package the project
uses, in a folder of its repository, selects its own tests, as long as `swift
test` can run them on macOS or Linux. The project needn't change.

**Tests that read files**, such as expected output or samples beside the
package: [the map](#declare-what-a-path-affects) declares which tests they
affect, and the tool warns of a test that seems to read one when no entry names
it.

**Linux and macOS alike**: the plugin brings the tool prebuilt for both, Linux
on x86_64 and aarch64.

It doesn't fit, or not yet:

- **The test targets of an Xcode project or workspace itself**, which only
  `xcodebuild` runs: the tool reads a package's `Package.swift`, and selects for
  `swift test`.

## Add it to your package

Add the plugin to your `Package.swift`'s dependencies; no target needs it:

```swift
dependencies: [
    .package(url: "https://github.com/snofla/swift-affected-tests-plugin.git", from: "9.9.9"),
],
```

[swift-affected-tests-plugin](https://github.com/snofla/swift-affected-tests-plugin)
holds the plugin with the tool prebuilt, so nothing is compiled. It needs Swift
6.2 or later, on macOS or on Linux; your package can stay on an older tools
version. [Documentation/installing.md](Documentation/installing.md) says how to
build the tool from this package's source instead, and how to install a
release's binary.

## Find the affected tests

While you work, compare your uncommitted and untracked changes with `HEAD`:

```sh
swift package affected-tests --explain
```

On a branch or in a pull request, compare everything since it left `main`:

```sh
swift package affected-tests --base origin/main --explain
```

The output is one `swift test` argument per line:

| Output | Meaning |
|---|---|
| `--filter` and a pattern | run the tests it names |
| *(nothing)* | run all tests |
| `--skip` and `.*` | nothing is affected: run no tests |

With `--explain`, the reasons follow the arguments: how many of the package's
test declarations run, which modules changed, which depend on them, and why each
test was chosen. Use it to look; leave it out when a script reads the output.

When it can't tell what a change affects, the tool runs everything: after a
change to `Package.swift` or `.affected-tests.json`, or to a file in your
package's folder that belongs to no target and that [the
map](#declare-what-a-path-affects) doesn't name. A change to `Package.resolved`
runs the tests of the targets that use the packages whose pins moved, as
[selection.md](Documentation/selection.md#a-changed-packageresolved) says:

```console
$ swift package affected-tests --explain
Run all tests: Package.swift changed.
Test declarations selected: 3 of 3
```

[Documentation/usage.md](Documentation/usage.md) describes every output format,
the JSON, the warnings and every option, such as `--timings`, which says how
long the selected tests took in a recorded run.

## Run only those tests

Save the output first, so that an error stops the script, then read it into an
array, so that the shell neither splits the pattern nor expands `.*`:

```sh
swift package affected-tests --base origin/main > affected.txt || exit 1
mapfile -t args < affected.txt   # bash 4 or later
swift test "${args[@]}"
```

macOS comes with bash 3.2, which has no `mapfile`. There, and in zsh, read the
lines one by one:

```sh
args=(); while IFS= read -r line; do args+=("$line"); done < affected.txt
```

Two shortcuts look fine but aren't:

- **Don't read the output straight from `< <(swift package affected-tests …)`.**
  The shell drops the command's exit status, so an error looks like empty
  output, which means "run all tests".
- **Don't pass `$(swift package affected-tests …)` unquoted.** The shell expands
  `--skip .*` into the names of hidden files, and `swift test` fails.

A runner that starts a `swift test` process for each test target reads
`--format targets`: one line for each test target that runs, its name, a tab,
and the filter that runs its selected tests:

```sh
swift build --build-tests || exit 1
swift package affected-tests --base origin/main --format targets > targets.txt || exit 1
pids=()
while IFS=$'\t' read -r target filter; do
  swift test --skip-build --ignore-lock --filter "$filter" > "$target.log" 2>&1 &
  pids+=($!)
done < targets.txt
status=0
for pid in "${pids[@]}"; do wait "$pid" || status=1; done
exit $status
```

Without `--ignore-lock`, each `swift test` waits until the one before it lets go
of `.build`, so the processes run one after the other. SwiftPM lists the option
only in `swift test --help-hidden`. When every test runs, every test target is a
line; when none runs, the file is empty. `--format targets-json` prints the same
as one JSON object on each line.

### Build only those test targets

`swift test --filter` runs the selected tests, but builds every test target and
the libraries they use. SwiftPM's options can't narrow that: `swift build
--target` doesn't link the test binary, which holds every test target, and
`swift build --product <Package>PackageTests` builds all of them. A package
that wants to skip the build of the rest can leave the other test targets out
of its manifest, by an environment variable:

```swift
let testTargets: [Target] = [
    .testTarget(name: "KitTests", dependencies: ["Kit"]),
    .testTarget(name: "EngineTests", dependencies: ["Engine"]),
]
// TEST_TARGETS, when set, names the test targets to build, with commas.
let selected = ProcessInfo.processInfo.environment["TEST_TARGETS"].map { names in
    names.split(separator: ",").map(String.init)
}

let package = Package(
    name: "MyPackage",
    targets: [
        .target(name: "Kit"),
        .target(name: "Engine"),
    ] + testTargets.filter { target in
        selected?.contains(target.name) ?? true
    }
)
```

The manifest imports `Foundation` for `ProcessInfo`. A script then sets the
variable from `--format targets`, after the selection and not before it, so
that the tool reads every test target:

```sh
swift package affected-tests --base origin/main --format targets > targets.txt || exit 1
if [ ! -s targets.txt ]; then echo "No tests to run"; exit 0; fi
export TEST_TARGETS=$(cut -f1 targets.txt | paste -sd, -)
filter=$(cut -f2 targets.txt | paste -sd'|' -)
swift build --product MyPackagePackageTests || exit 1
swift test --skip-build --filter "$filter"
```

The product is the package's name followed by `PackageTests`. Don't let the
script reach the build with nothing to run: with no test target left, the
product doesn't exist, and the build fails. A library that no selected test
target uses isn't compiled: on a build from nothing, with a library of 40
files that only the test target left out uses, 3.5 s in place of 12.7 s on
macOS, and 5.9 s in place of 8.6 s on Linux, with Swift 6.2.

`swift package affected-tests --help ci` says how to set up a CI job around
these lines, with a GitHub Actions workflow: which runs should select, the
history the checkout needs, and how to get the reasons into the log.
[Documentation/ci.md](Documentation/ci.md) holds the same text. This
repository's own Linux CI runs it that way on every pull request.

## Declare what a path affects

The tool follows imports, so it doesn't see a test that reads a file: expected
output, samples beside the package. Declare those in `.affected-tests.json`, at
your package's root, which the tool and the plugin read by themselves. Its
`unaffectedPaths` names the files that affect no tests, such as the README:

```json
{
  "entries": [
    { "paths": ["../data/**"], "testFiles": ["Tests/CoreTests/ExpectedSumTests.swift"] }
  ],
  "unaffectedPaths": ["README.md"]
}
```

A change to the data then selects the test that reads it, and a change to the
README runs nothing:

```console
$ echo 5 > ../data/expected.txt
$ swift package affected-tests --explain
--filter
^CoreTests\.(?:matchesTheExpectedSum)\(
Test declarations selected: 1 of 4
CoreTests: matchesTheExpectedSum()
  - Tests/CoreTests/ExpectedSumTests.swift: ../data/expected.txt changed, which .affected-tests.json maps with "../data/**" to it
```

`--explain` warns of a test file that uses `#filePath` or `#file`, itself or
through a helper of another file, and that no entry names, since such a test
usually reads a file beside it. `swift package
affected-tests --help map` describes every key, and
[Documentation/selection.md](Documentation/selection.md#declaring-what-a-path-affects)
says how each takes part in the selection. This repository's own
[`.affected-tests.json`](.affected-tests.json) is another example.

Tests that should run whatever the change selects are marked with Swift
Testing tags, which the map names. Those of an `alwaysRunTags` tag join every
selection that runs something, such as smoke tests; those of a `neverSkipTags`
tag run also when nothing else is selected, such as tests that read files the
tool can't see:

```swift
extension Tag {
    @Tag static var smoke: Self
    @Tag static var readsFiles: Self
}

@Suite(.tags(.smoke)) struct StartupTests {
    @Test func launches() {}
}

@Test(.tags(.readsFiles)) func matchesTheFixtures() {}
```

```json
{
  "alwaysRunTags": ["smoke"],
  "neverSkipTags": ["readsFiles"]
}
```

A suite's tags take in every suite and test in it. `--explain` gives the tag as
the reason, and `--check` fails on a tag that marks nothing.

## When the selection looks wrong

**Nothing is selected, although you changed something.** Run with `--explain`. A
changed file outside your package's folder, such as data at the top of the
repository, belongs to no target and is ignored, with a warning: map it to the
tests that read it. Without `--base`, only uncommitted and untracked changes
count, so a change you've committed needs `--base origin/main`.

**More is selected than you expected.** `--explain` says why. A test target's
fixture file, a helper that code can use without naming it, such as an
operator, or a test file whose tests can't be named, runs that whole test
target. `swift package affected-tests --help cases` lists the cases,
and how to narrow each, as [Documentation/cases.md](Documentation/cases.md)
does. `swift package affected-tests --check` lists, whatever changed, what
makes a selection run more or miss tests: each dependency the tool can't tell
for sure, with the test targets it runs whole, and each path, `xcTestCases`
name or tag of the map that matches nothing. Through the plugin, a change to an
executable target, or to a build-tool plugin, runs every test target whole,
with a warning: SwiftPM doesn't show the plugin which targets use plugins, and
`--read-manifests` reads that from each manifest.

**A test failed that wasn't selected.** Most often the test reads a file that no
target holds, or runs a program of your package, and no import shows that. Map
the file, and declare the program a dependency of the test target; `--help
cases` says how, case by case.

[Documentation/selection.md](Documentation/selection.md) holds the rules, and
what the tool doesn't do yet.

## Working on this package

Code follows [CONVENTIONS.md](CONVENTIONS.md), and a pre-commit hook checks
the Swift files of each commit against it. Git doesn't run the hooks a clone
brings, so turn it on once in your clone, which covers its worktrees too:

```sh
git config core.hooksPath .githooks    # on
git config core.hooksPath              # prints .githooks while it's on
git config --unset core.hooksPath      # off again
```

- It needs Swift 6.2: on macOS, an Xcode whose Swift is 6.2, chosen with
  `xcode-select` or `DEVELOPER_DIR`.
- The first commit with a Swift file builds the checker, and fetches
  swift-syntax to do so. Until the release build, about five minutes in the
  background, is ready, commits take about eight seconds; after that, about
  one.
- With `core.hooksPath` set, git no longer runs the hooks in `.git/hooks`.
- `git commit --no-verify` skips the check; CI checks every pull request all
  the same.

[`Tools/Conventions/README.md`](Tools/Conventions/README.md) says how the hook
caches its builds, and how to allow a violation.

## Documentation

- [`Documentation/usage.md`](Documentation/usage.md): which changes the tool
  reads, its output and formats, the JSON, its warnings, every option, and its
  two scanners.
- [`Documentation/selection.md`](Documentation/selection.md): how the tool
  selects, the safety rules where an import says too little, the map key by key,
  and the known limits.
- What `swift package affected-tests --help <topic>` prints, one file per topic:
  [`map`](Documentation/map.md), [`cases`](Documentation/cases.md),
  [`model`](Documentation/model.md), the files `--model` reads, and
  [`ci`](Documentation/ci.md).
- [The
  overview](https://snofla.github.io/swift-affected-tests/Documentation/overview.html),
  a page with diagrams: how the tool finds what a change affects, what each way
  misses, and what to improve first. GitHub Pages serves it from
  [`Documentation/overview.html`](Documentation/overview.html).
- [`Documentation/installing.md`](Documentation/installing.md): building the
  tool from this package's source, a release's binaries, and the tool on its
  own.
- [`Documentation/development.md`](Documentation/development.md): what SwiftPM's
  plugins were measured to do, building and testing this package, and how a
  release is made. Code follows [CONVENTIONS.md](CONVENTIONS.md); agents also
  follow [AGENTS.md](AGENTS.md).
- [`CHANGELOG.md`](CHANGELOG.md), what each release changes, and
  [`KNOWN-ISSUES.md`](KNOWN-ISSUES.md), what costs more than it should, with
  what was measured.

## License

MIT; see [LICENSE](LICENSE).
