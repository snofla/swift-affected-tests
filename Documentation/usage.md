# Using affected-tests

The reference for running the tool: which changes it reads, its output and
formats, the JSON, its warnings, every option, and its two scanners. [The
README](https://github.com/snofla/swift-affected-tests#readme) shows the common
cases.

## Which changes

- **By default**, the uncommitted and untracked changes against `HEAD`.
- **`--base <ref>`**: the commits since the merge base of `HEAD` and `<ref>`,
  such as `origin/main`. Add `--include-uncommitted` to take the uncommitted and
  untracked changes too.
- **`--changed-files <file>`**: the paths in a file, one per line, for instance
  from your CI provider. See [Options](#options).

A changed Swift file whose change touches only comments and white space is left
out, with a [warning](#warnings). The tool compares it with its version at the
merge base, or at `HEAD` without `--base`, and with what the change takes: the
working tree, or `HEAD` with `--base` and no `--include-uncommitted`. A
`--changed-files` list names no base, so its files are compared only when
`--base` names one too, and outside git never.
[selection.md](selection.md#leaving-out-a-change-to-comments) says what counts
as a change to the code.

## Reading the output

The default output, `--format args`, is one `swift test` argument per line:

| Output | Meaning |
|---|---|
| *(nothing)* | run all tests |
| `--filter` and a regex | run the selected tests |
| `--skip` and `.*` | nothing is affected: run no tests |

The regex names the selected suites, `XCTestCase` classes and free `@Test`
functions:

```
^CoreTests\.(?:AddTests)/|^CoreTests\.(?:freeAdd)\(|^FeatureTests\.(?:DoubleTests)/
```

`--explain` writes on standard error why each test was selected, and what was
ignored:

```
Test declarations selected: 8 of 209
AffectedTestsCoreTests: PathsTests
  - Tests/AffectedTestsCoreTests/PathsTests.swift: test file changed
Ignored (no target): ../golden/hard.stdout
```

The first line counts the selected test declarations against the package's: each
function marked `@Test`, and each `func test…()` that XCTest runs. A
parameterized test counts once, and a test in a branch of `#if` counts whether
or not that branch is compiled, so Swift Testing may run a different number.

**How long they take.** A count misleads when a few tests take most of the time:
845 of 1,119 tests saved 2 of 50 seconds in one package. Record a whole run
once, with each test's time, and pass the file with `--timings`; the explanation
then says how long the selected tests took in that run:

```sh
swift test --no-parallel --xunit-output timings.xml     # writes timings-swift-testing.xml
swift package affected-tests --base origin/main --format explain --timings timings-swift-testing.xml
```

```
Test time selected: 48.2 of 50.1 s, summed over 1,119 timed tests
```

Swift Testing writes `timings-swift-testing.xml`; XCTest writes `timings.xml`,
on Linux only from a run with `--parallel`. Give `--timings` once for each file.
The time is each test's summed, so record without `--parallel` where you can: in
a parallel run a test's time includes waiting for the others, and the sum
exceeds the run's. A selected suite, test or target the file has no time for is
counted on the same line, so a file older than the tests shows. The selection
itself doesn't change.

Every output names a file relative to the package, with `../` for a file outside
it: `README.md`, `../AR.md`.

## Feeding it to `swift test`

Write the output to a file and stop on an error, then read the file into an
array, so that the regex isn't split into words and `.*` isn't expanded:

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

- **Don't read the output from a process substitution**, `< <(swift package
  affected-tests …)`. The shell drops its exit status, so an error reads as
  empty output, which means "run all tests".
- **Don't pass the output unquoted.** The shell expands `.*` into the hidden
  files of the directory, and `swift test` fails.

## Other formats

| Format | Output |
|---|---|
| `--format args` | the default, above |
| `--format regex` | the regex alone; nothing and exit 0 to run all tests, nothing and exit **3** to run none |
| `--format json` | the whole selection, with the reasons for each test target |
| `--format explain` | the explanation, on standard output |
| `--format targets` | one line for each test target that runs: its name, a tab, and its filter |
| `--format targets-json` | the same, as one JSON object on each line |

In the JSON:
- `runAllReason`, present only when all tests must run, says why.
- Otherwise `filter` is the regex, or `null` to run nothing.
- `changedModules` lists the source targets whose files changed, and
  `affectedModules` those and every target that depends on them, directly or
  not, in any local package; both are sorted, and hold no test targets.
- `affectedProducts` lists the package's products that a change reaches, in
  the order `Package.swift` declares them: each with a target among
  `affectedModules`. When every test runs, or every test target runs whole
  for a file that may be a build-tool plugin's, it lists every product. It
  names libraries, executables and plugins alike, and only the package's own:
  a product of a package it depends on by path is listed when the tool runs
  in that package. [Build only the affected apps](#build-only-the-affected-apps)
  reads it.
- `swiftTestArguments` holds what `--format args` prints.
- `testDeclarations` is the count, as `{"selected": 739, "total": 1013}`.
- `testTime`, present only with `--timings`, is the time in seconds, as
  `{"selected": 48.24, "total": 50.06, "timedTests": 1119, "untimed": 0}`.
- Each of `testTargets` holds `tests`, present only when there are any: the
  single tests and nested suites that the map's
  [`tests`](selection.md#declaring-what-a-path-affects) names, as `swift test
  list` names them within the module.
- `ignoredFiles` lists the changed files no target owns, but for those the map's
  [`unaffectedPaths`](selection.md#declaring-what-a-path-affects) names.
- `triviaOnlyFiles`, present only when there are any, lists the changed Swift
  files whose change touches only comments and white space, which were left
  out unless every test runs.
- `changedPins`, present only when there are any and not every test runs,
  lists the pins that a changed `Package.resolved` added, removed or moved:
  each one's `package`, its identity, and the `targets` it reaches, as
  [selection.md](selection.md#a-changed-packageresolved) says. `isSubgraph`,
  present only when true, says that the model doesn't say what the packages
  depend on, so `targets` are every target that uses another package's
  product, and their subgraph runs.
- `pluginFiles`, present only when there are any and not every test runs,
  lists the changed files that may be a build-tool plugin's or its tool's, in a
  model that doesn't list plugins, as the plugin's doesn't, for which every
  test target runs whole, as
  [selection.md](selection.md#a-build-tool-plugin) says.
- `unusedXCTestCases`, present only when there are any, lists the names in the
  map's `xcTestCases` that match no class, superclass or extension of the test
  targets.
- `unusedTags`, present only when there are any, lists the tags in the map's
  `alwaysRunTags` and `neverSkipTags` that mark no suite or test of the test
  targets.
- `unmatchedPaths`, present only when there are any, lists the map's paths that
  match no file git tracks and no changed file.
- `hiddenInputs`, present only when there are any, lists the test files that use
  `#filePath` or `#file`, themselves or through a helper of another file, and
  that no entry of the map names, as `{"file":
  "Tests/KitTests/GoldenTests.swift", "macros": ["#filePath"]}`; `through`,
  present only for a file that reaches a macro through a helper, lists the
  files that hold the macros, as `"through": ["Tests/Support/Files.swift"]`.

`--format targets` and `--format targets-json` are for a runner that starts a
`swift test` process for each test target (row 56). Each line holds the filter
that runs the target's selected tests, the part of `--format regex`'s regex
that names the target, as in `KitTests<tab>^KitTests\.(?:OutputTests)/`; a
target that runs whole has `^KitTests\.`. When every test runs, every test
target of the package runs whole, each on its line; when none runs, the output
is empty. Both exit 0. A line of `--format targets-json` is
`{"all":false,"filter":"^KitTests\\.(?:OutputTests)/","target":"KitTests"}`:
`all` says whether the target runs whole. The targets that don't run are left
out; `--format json` lists the ones that do, with their reasons.
[Run only those tests](../README.md#run-only-those-tests) in the README shows a
runner.

### Build only the affected apps

An app that links the package's products, such as an Xcode project beside it,
has no tests that the tool selects, but it needs building when a change reaches
a product it links. `affectedProducts` says which; a runner builds each app
whose products are among them, and skips the rest. With
[jq](https://jqlang.org), which macOS has since macOS 15:

```sh
swift package affected-tests --base origin/main --format json > affected.json || exit 1
links() {   # true when the change reaches one of the products named
  for product in "$@"; do
    jq -e --arg p "$product" '.affectedProducts | index($p)' affected.json > /dev/null && return 0
  done
  return 1
}
if links KitUI Kit; then xcodebuild -project App.xcodeproj -scheme App build; fi
if links KitEditor; then xcodebuild -project Editor.xcodeproj -scheme Editor build; fi
```

The products an app links are in its project, which the tool doesn't read
(row 87), so the runner names them. A change to a test target reaches no
product, and `Package.swift` or the map reaches every one. `--format explain`
and `--explain` say them in a line, `Products affected: Kit, KitUI`, when there
are any.

Only `--format json`, `--format explain` and `--explain` count the test
declarations, look for hidden inputs and read `--timings`, since that reads
every test file, and check the map's paths, with one `git ls-files`.

Through the plugin, `--format regex`'s exit status 3 comes out as 1, the status
of any error. Where a script must tell "none" from an error, use `--format args`
or `--format json`, which exit 0 whether all, some or no tests run, or run the
tool directly.

## Warnings

The tool warns on standard error, and keeps its output and exit status, in six
cases.

**Changed files outside the package were ignored because no target owns them.**
A changed file inside the package that no target owns runs every test, since a
test may read it, unless [the map](selection.md#declaring-what-a-path-affects)
names it. One outside the package, such as `../golden/hard.stdout` beside it in
the repository, is ignored, and so is one inside with `--ignore-unowned`. The
warning names them, up to ten: a test that reads such a file isn't selected,
whether or not other changes select some tests. When nothing is selected, it
says so first, so that "no test depends on this" and "the tool doesn't know
these files" read differently:

```
warning: 1 changed file belongs to no target and was ignored: ../golden/hard.stdout
warning: no tests selected; 2 changed files belong to no target and were ignored: ../golden/hard.stdout, ../docs/guide.md
```

It gives none when every test runs anyway. `--explain` and `--format explain`
list the files on their *Ignored (no target)* line instead, or on a *No target*
line when every test runs, since one of them may be why. If tests depend on such
a file, map it to them in
[`.affected-tests.json`](selection.md#declaring-what-a-path-affects); if none
do, as for a README, name it in the map's `unaffectedPaths`, and the tool leaves
it out without a word.

**Changed Swift files were left out because their changes touch only comments
and white space.** A test that reads such a file as text isn't selected, so the
warning names them, up to ten, as the one above does, and gives none when every
test runs anyway:

```
warning: 1 changed Swift file changes only comments and white space and was left out: Sources/Kit/Kit.swift
```

`--explain` and `--format explain` list the files on their *Left out (comments
and white space only)* line instead. If a test reads such a file, map the file
to it in [`.affected-tests.json`](selection.md#declaring-what-a-path-affects):
a file the map names always counts as changed.

**A `--changed-files` list names no path inside the package.** The paths may be
relative to another directory, or come from another checkout:

```
warning: no path in the --changed-files list (3 read) is inside the package at /repo/tools/affected; relative paths are read from /repo
```

Such a list gets only this warning. The files git reports never get it: git
names them from its own top level, so they can't miss the package by being
relative to another directory.

**A dependency can't be told for sure.** Two local packages have a product of
the same name, which `swift package describe` gives without its package, or two
packages have a target of the same name, as module aliases allow. A change that
reaches it runs every test target that depends on the ambiguous target whole,
and the warning comes on every run, whatever changed, so that a team whose runs
take long finds why:

```
warning: the product Shared, which ACore uses, is in more than one local package (../B, ../C), so which one it uses is unknown: a change that reaches it runs every test target that depends on ACore whole
```

[KNOWN-ISSUES.md](../KNOWN-ISSUES.md#a-product-name-in-two-local-packages) shows
the case. Through the plugin, which knows each product's package, a product name
never warns. [`--check`](#checking-the-project) lists each such dependency,
whatever changed, with the test targets it runs whole.

**A changed pin's reach can't be told for sure.** Without the plugin, the tool
knows which products of other packages each target uses, but not what those
packages depend on. A pin of `Package.resolved` that moved may then reach any
target that uses another package's product, even where one target names its
package: another package may depend on it. The test targets that depend on
those run whole, and the warning comes on every run that moves a pin, with
`--explain` too, as [selection.md](selection.md#a-changed-packageresolved) says:

```
warning: Package.resolved changed the pin of swift-collections, and the model doesn't give what packages depend on, so which of the targets that use another package's products it reaches is unknown: the test targets that depend on Cli, Core run whole
```

Through the plugin, which gives what each package depends on, a pin never warns.

**A change may be a build-tool plugin's.** SwiftPM shows the plugin neither the
package's plugin targets nor which targets use them, so, through the plugin, a
change to an executable target, which may be a plugin's tool, or to a file in a
package's `Plugins` folder, may reach any target. Every test target runs whole,
and the warning comes on every run that changes such a file, as
[selection.md](selection.md#a-build-tool-plugin) says:

```
warning: Sources/Gen/main.swift may be a build-tool plugin's or its tool's, and the model doesn't list which targets use plugins, which --read-manifests reads: every test target runs whole
```

With `--read-manifests`, the tool reads them from each package's manifest, and
such a change selects what it reaches. When that fails, a warning says why,
and every test target runs whole, as without it. Without the plugin,
`describe` lists them, and such a change never warns.

## Checking the project

`--check` reads the project and selects nothing. Whatever changed, it lists:

- the units it reads the project as, with their targets: the package, and each
  package it depends on by path;
- each dependency it can't tell for sure, with the targets it may depend on, its
  subgraph, which is the ambiguous target and every target that depends on it,
  directly or not, and the test targets that run whole when a change reaches it,
  as [Warnings](#warnings) says;
- the paths of [`.affected-tests.json`](map.md) that match no file git tracks,
  which aren't checked outside git, the names of its `xcTestCases` that match
  no class, superclass or extension of the test targets, and the tags of its
  `alwaysRunTags` and `neverSkipTags` that mark no suite or test;
- the test files that use `#filePath` or `#file`, themselves or through a
  helper of another file, and that no entry of the map names; where there are
  none, it says that a test that reads a file by a path relative to the
  package's folder isn't seen.

It exits with **4** when it finds an ambiguous dependency, or a path, a name or
a tag of the map that matches nothing, and with 0 otherwise; the hidden inputs
are listed, and fail nothing. A CI step fails on the pull request that brings
one, rather than every run after it taking longer. On the sample of
[KNOWN-ISSUES.md](../KNOWN-ISSUES.md#a-product-name-in-two-local-packages), with
a map whose path matches no file, and with the line of the tool's own package
left out, which the sample depends on to run the plugin:

```
$ affected-tests --check
Project, read with swift package describe:
  . (package A): ACoreTests, ACore
  ../B (package B): BShared
  ../C (package C): CShared
Ambiguous dependencies: 1
  ACore: the product Shared, which ACore uses, is in more than one local package (../B, ../C), so which one it uses is unknown
    may depend on: BShared, CShared
    subgraph: ACore
    test targets that run whole when a change reaches it: ACoreTests
Paths of .affected-tests.json that match no file: 1
  "Fixtures/**"
Names in xcTestCases of .affected-tests.json that match no class or extension: none
Tags in alwaysRunTags and neverSkipTags of .affected-tests.json that mark no suite or test: none
Test files with hidden inputs (#filePath or #file, themselves or through another file), which no entry of .affected-tests.json names: 1
  Tests/ACoreTests/PlainTests.swift: #filePath
Check failed: 1 ambiguous dependency, 1 path that matches no file.
```

`--format json` gives the same as one object: `units`, `ambiguities`, each with
its `target`, `candidates`, `reason`, `subgraph` and `testTargets`,
`unmatchedPaths`, absent when they weren't checked, `unusedXCTestCases`,
`unusedTags`, present only when there are any, `hiddenInputs`, `source`, which
names what read the project, and `passed`.

`--check` takes `--package-path`, `--model`, `--scanner` and `--format json`. An
option that only selecting uses, and `--format regex`, are an error (exit 1),
rather than ignored. The warnings of every run are left out: the output lists
them. Through the plugin, which knows each product's package, a product name in
two local packages is no ambiguity, and SwiftPM exits with 1 for the 4, as for
the 3 of `--format regex`; its error line names the 4.

## Options

| Option | What it does |
|---|---|
| `--base <ref>` | Take the commits since the merge base of `HEAD` and `<ref>`. With `--changed-files`, compare its Swift files with that merge base, to leave out a change to comments. |
| `--include-uncommitted` | Also take uncommitted and untracked files; the default without `--base`. |
| `--changed-files <file>` | Read the changed paths from a file, one per line; `-` reads standard input. |
| `--package-path <dir>` | The package root; the current directory by default. |
| `--model <file>` | Read the package, and the packages it depends on by path, from a file instead of running `swift package describe`. |
| `--read-manifests` | Read the build-tool plugins, and the targets that use them, with `swift package dump-package` in each package, when the model doesn't list them, as the plugin's doesn't. [selection.md](selection.md#a-build-tool-plugin) says why. |
| `--run-all-on-unowned` | The default: run everything when a changed file in the package belongs to no target, and the map neither maps it nor names it in `unaffectedPaths`. |
| `--ignore-unowned` | Ignore such a file instead, and warn of it, as before 0.4.0. |
| `--scanner syntax` | The default: read each Swift file's imports and tests from its syntax tree. |
| `--scanner token` | Read them from its tokens, with no parser. |
| `--format args`, `regex`, `json`, `explain`, `targets`, `targets-json` | The output, as [Other formats](#other-formats) says. |
| `--explain` | Also write the explanation on standard error. |
| `--timings <file>` | With `json`, `explain` or `--explain`, also say how long the selected tests took in a recorded run, from a file that `swift test --xunit-output` wrote; once for each file. |
| `--check` | Check the project instead of selecting, as [Checking the project](#checking-the-project) says. |
| `--version` | Print the version. |
| `-h`, `--help` | Print the usage. |
| `--help map`, `--help cases`, `--help model`, `--help ci` | Print a topic: [the map](map.md), [the hard cases](cases.md), [the `--model` formats](model.md), [the tool in CI](ci.md). |

The exit status is 0 for success, 1 for an error, 3 when `--format regex` has
nothing to run, and 4 when `--check` finds a problem.

**`--changed-files`** takes the paths your CI provider gives. Relative paths are
read from the top level of the git repository that holds the package, as `git
diff --name-only` and CI providers name files, so a package in a subdirectory of
its repository works too. Outside git, they are read from the package root. A
file that can't be read is an error (exit 1); an empty one means nothing
changed. Through the plugin, pass a file: SwiftPM gives a command plugin's tool
no standard input, so `-` is an error there.

**`--model`** reads either the output of `swift package describe --type json`,
saved with `swift package describe --type json > package.json`, or the tool's
own model, which is how the plugin passes the package in, with the packages it
depends on by path. `describe`'s output gives the package alone. The file's
paths are absolute: make it from the checkout the tool runs on, at the same
path, and again when `Package.swift` changes. A file from another commit or
another directory selects against targets that aren't there. A file of neither
format is an error (exit 1) that says what each format found wrong:

```
error: package.json is no package model: as the model the plugin writes, no "root"; as the output of `swift package describe --type json`, no "path"
```

## Scanners

The tool reads each test file's imports and test declarations with one of two
scanners:

- **`--scanner syntax`**, the default: `SyntaxScanner` parses the file with
  SwiftParser and reads the syntax tree, so raw strings, regex literals, string
  interpolation, `#if` blocks and qualified attributes such as `@Testing.Test`
  are read as the compiler reads them.
- **`--scanner token`**: `TokenScanner` blanks comments and strings, then reads
  tokens and brace depth, with no parser. It is the tool's first scanner, kept
  for comparison and for those who don't want swift-syntax.

`SyntaxScanner` is built into the tool only with the package's `SyntaxScanner`
trait, which is on by default. Without the trait, `--scanner syntax`, and a run
that names no scanner, fail with an error that says so; the tool doesn't fall
back to the token scanner.

Both find the same facts for ordinary code, and `ScannersTests` checks each
expectation for both. The token scanner also blanks regex literals, telling a
bare `/…/` from division as Swift's lexer does, by whether the `/` is bound to
the token before it or the one after; `RegexLiteralTests` checks that against
swift-syntax's lexer for every Swift keyword. It reads a keyword after `.` as a
member name, sees qualified attributes such as `@Testing.Test`, and counts
`XCTestCase` only as a superclass or an extended type. The words and scalars
these rules read are listed in `Sources/AffectedTestsCore/TokenRules.swift`,
where a rule grows when a case turns up. Without a parser it remains a set of
rules for the common cases, so for code it doesn't foresee, trust the syntax
scanner.
