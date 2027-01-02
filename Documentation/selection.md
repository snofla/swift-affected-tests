# How affected-tests selects

What a change selects, and why: the four steps, the safety rules where an import
says too little, the map in `.affected-tests.json` key by key, and what the tool
doesn't do.

## How it selects

1. **Changed files → targets.** Each changed file is mapped to the target whose
   directory holds it, in the package or in a package it depends on by path. A
   resource counts as a change to its target.
2. **Targets → affected modules.** The changed source targets, and every target
   that depends on them, transitively: change `Core`, and `Feature`, which
   depends on `Core`, is affected too.
3. **Affected modules → test files.** A test file is selected when it changed,
   or when it `import`s, or `@testable import`s, an affected module.
4. **Test files → filter.** A selected file contributes its top-level suites,
   `XCTestCase` classes and free `@Test` functions to the regex for `swift test
   --filter`.

### Safety rules

Where an import says too little, the tool selects more. Where the build graph
can't be read for sure, it runs every test of the ambiguous subgraph, and warns
on every run: the Maintainer prefers that to a guess.
[`--check`](usage.md#checking-the-project) lists those parts of the graph,
whatever changed.

| Change | Result |
|---|---|
| `Package.swift`, `Package@swift-*.swift`, [`.affected-tests.json`](#declaring-what-a-path-affects) | run **everything** |
| `Package.resolved` | run what the targets that use a product of a package whose pin moved run, as [a changed source file of theirs](#a-changed-packageresolved) does; **everything** when that can't be told |
| `Package.swift` or `Package@swift-*.swift` of a package it depends on by path | run **everything** |
| Helper file in a test target (no `@Test`, `@Suite`, `XCTestCase`, or `func test…()` that XCTest runs: no parameters, not `static`, in a test case or an extension of one) | run the tests of the [files that use what it declares](#following-a-helper-to-its-users); when a class inherits a base class from another file, or an extension is in a file of its own, name it in the map's [`xcTestCases`](#declaring-what-a-path-affects) |
| Test file that also declares a helper: a top-level function, variable, type or extension that holds no tests and isn't `private` or `fileprivate` | run its own tests, and those of the [files that use what it declares](#following-a-helper-to-its-users) |
| Non-Swift file in a test target (fixtures, JSON, …) | run the **whole test target** |
| Test helper file, or test file with a helper, that imports an affected module | run what a change to it runs |
| Selected file where no suite or test names could be found | run the **whole test target** |
| Executable target, or target of a dynamic library, that a test target declares as a dependency, changed or affected | run the **whole test target**: its tests run the program or load the library, and import neither |
| File that the package's [`.affected-tests.json`](#declaring-what-a-path-affects) maps | run what its entry names, besides what the file's target selects |
| File outside every target (README, fixtures, scripts, CI configuration, …) | inside the package's folder, run **everything**, or nothing with `--ignore-unowned`; outside it, ignored; anywhere in the repository, map it, or name it in `unaffectedPaths`, in [`.affected-tests.json`](#declaring-what-a-path-affects) |
| File of a package it depends on by path that no target owns, that package's own tests included | ignored, with a warning, unless the map names it: no test of the package can see it |
| `.build/`, `.swiftpm/`, of the package or of a package it depends on by path | always ignored |
| Swift file of a target whose change touches only comments and white space, and that the map doesn't name | [left out](#leaving-out-a-change-to-comments), with a [warning](usage.md#warnings) |
| Through the plugin, an executable target, or a file in a package's `Plugins` folder, which may be a build-tool plugin's or its tool's | with [`--read-manifests`](#a-build-tool-plugin), what it reaches, as a changed source file does; without it, **every test target whole**, with a [warning](usage.md#warnings) |
| Change that reaches a dependency the tool can't tell for sure: a product name that two local packages have, which `describe` gives without its package, or a target name that two packages have, as module aliases allow | run the **whole test targets** that depend on the ambiguous target, and [warn](usage.md#warnings) on every run |

### Following a helper to its users

A change to a file of helpers, or to a test file that declares a helper, runs
the file's own tests, and those of the test files of its target that use what
it declares (row 64). A use is a name: a test file that names a function, type,
variable or extension member that the changed file declares uses it, and so
does one that names a declaration of another file of the target that names it,
followed until no further file is reached. A name in a comment or a string
doesn't count; one in a string's interpolation does. `--explain` says which
names lead each file there:

```text
FeatureTests: SharedTests, UsingTests
  - Tests/FeatureTests/SharedTests.swift: test file with helpers changed
  - Tests/FeatureTests/UsingTests.swift: uses makeShared, which leads to Tests/FeatureTests/SharedTests.swift
```

Where names can't lead to every use, the **whole test target** runs, and the
reason says why: when the changed file, or a file it reaches, declares an
operator, a precedence group, a subscript, `callAsFunction` or an override,
which code uses without naming them; when the changed file declares a
conformance for a type that another file declares, which code uses where it
compares, prints or passes a value; when it extends a type that a file of the
target gives a conformance, or a subclass of it with more entries in its
inheritance clause, since a member may meet a requirement that code calls
through the protocol; when the scanner finds no declarations in the file; and
when a file it reaches holds `test…()` methods that XCTest runs only if the map
says so. An extension's members are otherwise followed by their names, those of
an extension of `XCTestCase` included.

### Leaving out a change to comments

A changed Swift file whose change touches only its comments and white space
changes no test, and is left out (row 62). Each scanner reads what the change
touches its own way, and counts a change to the code where it is unsure:

- **`--scanner syntax`** compares the two versions' syntax trees: every node,
  each token by its kind and text. Comments and white space are trivia, and no
  part of them, except where white space changes how the code parses: `a -b`
  and `a - b`, or a parenthesis on a line of its own, which no longer calls
  what is before it.
- **`--scanner token`** compares the tokens, each literal whole with its white
  space, and the white space before each punctuation mark and after an
  operator: whether it is none, spaces or a line break, which is how the code
  parses in those cases. A comment counts as white space.

A change inside a string literal, a multi-line one's indentation included,
counts as a change to the code. A comment that adds or removes a line moves the
code below it, which counts only where the file uses where its code is: `#line`,
`#column`, `#sourceLocation` or `SourceLocation`. There, moving code, or the
white space within a line, counts.

A file that [the map](#declaring-what-a-path-affects) names is never left out:
a test may read it as text, where its comments matter. How the tool finds the
version to compare with is in [usage.md](usage.md#which-changes).

## A changed `Package.resolved`

`Package.resolved` pins the version of each package fetched from a URL or a
registry. A change to the package's own compares its pins with its version at
the merge base of `--base` and HEAD, or at HEAD, as a
[change to comments](#leaving-out-a-change-to-comments) is compared, and
selects what the pins that it adds, removes or moves reach (row 33):

- **A pin reaches each target that uses a product of its package,** and, where
  the model says what that package depends on, one of a package that depends on
  it. A source target it reaches counts as changed, so the tests of what
  imports it, directly or not, run; a test target it reaches runs whole.
- **The plugin knows each product's package** and the packages each depends on,
  from SwiftPM's context, and writes them in the model. A pin that no target
  reaches then runs every test: a target may use a build-tool plugin of it,
  which the context doesn't show.
- **Without the plugin,** `swift package describe` names a product without its
  package, and nothing the tool reads says what the packages depend on. Any of
  them may depend on a moved pin's package, so the pin may reach any target
  that uses another package's product, even where one target names its package:
  their subgraph runs, as an [ambiguous dependency's](#safety-rules) does, with
  a [warning](usage.md#warnings) on every run that moves a pin (row 96). Row 33
  selected only the targets that name the package, which missed one that
  reaches it through another package. So does a model from `swift package
  describe --type json`.
- **Every test runs** when there is no version to compare with, as with
  `--changed-files` and no `--base`, or outside git; or when a version holds no
  pins that can be read, as one of a version after 3.
- **A change that moves no pin,** such as one to `originHash` alone, selects
  nothing. Adding `Package.resolved` adds each of its pins, and deleting it
  removes each.

With `--explain`, a line names each changed pin and the targets it reaches:

```
Changed pins in Package.resolved: swift-argument-parser (Cli)
```

A local package's `Package.resolved` isn't used when the root builds, and
doesn't run this.

## A build-tool plugin

A target that uses a build-tool plugin, `plugins: ["GenPlugin"]` in its
manifest, builds with what the plugin generates, so a change to the plugin's
target, or to a target it depends on, such as the tool it runs, reaches the
targets that use it (row 32). Measured with Swift 6.2 on Linux and macOS:

- **`swift package describe`** lists the plugin among the target's
  dependencies: one of its own package in `target_dependencies`, and one of
  another package in `product_dependencies`. Without the plugin, the tool
  follows them as any dependency: a change to the plugin, or to its tool,
  selects the tests of what imports the targets that use it.
- **SwiftPM's context shows the plugin neither**: no plugin target, no plugin
  product, and no target's use of a plugin. So, through the plugin, a change to
  an executable target, which may be a plugin's tool, or to a file in a
  package's `Plugins` folder, where SwiftPM looks for a plugin target's
  sources, may reach any target. Every test target runs whole, with a
  [warning](usage.md#warnings) on every run that changes such a file.
- **`--read-manifests`** reads them, through the plugin, from `swift package
  --ignore-lock --disable-sandbox dump-package` in each package's folder: in
  0.2 to 0.7 s a package. It runs while the plugin's SwiftPM holds the build
  folder's lock, which it would otherwise wait for without end, and without
  SwiftPM's sandbox of the manifest, which can't start inside the plugin's on
  macOS. The plugin's sandbox still holds it. It is off by default: it adds a
  SwiftPM run for each package to every run of the plugin.

A plugin of a package fetched from a URL changes only with its pin in
`Package.resolved`. A file that a plugin reads from outside the target that
uses it, such as a configuration file at the package's root, belongs to no
target: map it in [`.affected-tests.json`](#declaring-what-a-path-affects) to
the tests it affects. A plugin target with a `path:` of its own, outside
`Plugins`, is found only with `--read-manifests` or without the plugin.

## Declaring what a path affects

Some files change what tests check without belonging to a target those tests
import: expected output in `golden/`, samples a test reads from `../samples/`, a
target the tests run as a separate program. A package declares them in
`.affected-tests.json` at its root, which the tool and the plugin read by
themselves:

```json
{
  "entries": [
    { "paths": ["../golden/**/*.stdout"], "testFiles": ["Tests/KitTests/OutputTests.swift"] },
    { "paths": ["../golden/hard"], "tests": ["KitTests.OutputTests/hardCase()"] },
    { "paths": ["Sources/analyze", "../samples"], "testTargets": ["Analyze*Tests"] }
  ]
}
```

- **A path** is relative to the package root and written as in `.gitignore`: `*`
  matches within one name, `?` one character, `**` any number of names. A path
  matches what it names and everything inside it.
- **A path may leave the package with `..`, but never the git repository that
  holds it**, or the package itself when it is in none. The part before the
  first wildcard is resolved, symlinks included, and the tool refuses the file
  when that leads elsewhere. `.` and `..` after a wildcard are refused too,
  since where they lead isn't known. A path only matches files inside that
  boundary.
- **An entry names** whole test targets (`testTargets`), test files
  (`testFiles`), or both, and each is a pattern too. A target's name takes `*`
  and `?`: `*IntegrationTests`. A test file is a path pattern relative to the
  package root that stays inside the package, and matches the Swift sources of
  test targets: `Tests/KitTests/Output*Tests.swift`, or `Tests/KitTests` for all
  of them. A pattern that matches nothing is an error, so a typo can't select
  nothing unnoticed. A test file selects its suites and free tests, also when it
  declares a helper: the file didn't change, so the helper widens nothing, and
  tests in other files that reach the paths through it need an entry of their
  own. A file of helpers alone runs its whole target.
- **`tests` names single suites and tests** (row 66), as `swift test list` names
  them, after their test target's module: `KitTests.OutputTests` for a suite,
  `KitTests.OutputTests/Inner` for one nested in it,
  `KitTests.OutputTests/hardCase()` for a test in a suite, with its argument
  labels, as in `sized(value:)`, `KitTests.freeCheck()` for a free test, and
  `KitTests.LegacyTests/testHard` for an XCTest method. A raw identifier keeps
  its backticks, as the ID does: ``KitTests.`Output checks`/`hard case`()``, and
  a name that needs none loses them, as `` `default` `` is `default()` (row 34).
  A golden file that one test reads then runs that test alone. A name takes no
  wildcards, and one that its target's files don't declare is an error: the tool
  reads them on every run when the map names a test.
- **`"testTargets": ["*"]` runs every test target** for the paths of its entry.
- **`"unaffectedPaths": ["*.md", "../.github"]`**, beside `entries`, names files
  that no target owns and that affect no tests, in paths written as an entry's
  are. A change to one doesn't run everything, gets no warning, and isn't listed
  in `ignoredFiles`. A file that a target owns, or that an entry maps, counts as
  such whatever it says. This repository's own
  [`.affected-tests.json`](https://github.com/snofla/swift-affected-tests/blob/main/.affected-tests.json)
  names its documents, scripts and CI configuration there, and maps the README,
  the changelog and the help documents to the tests that read them.
- **A mapped file still counts where it is**: a source file in a target also
  selects that target's importers. A mapped file outside every target isn't
  unowned, so it runs what its entries name, not everything.
- **A path that matches no file isn't an error**, since a change may delete the
  last file it matched. In a git repository, `--explain` and `--format json`
  report one that matches no file git tracks and no changed file, since its
  entry then never applies: `Warning: in .affected-tests.json, the path
  "../dta/**" matches no file`. One `git ls-files` lists the files;
  [KNOWN-ISSUES.md](../KNOWN-ISSUES.md#checking-the-maps-paths) says what the
  check costs.
- **A test that reads a file beside it is pointed out.** `--explain` and
  `--format json` warn of a test file that uses `#filePath` or `#file`, as such
  a test does, and that no entry names, by its `testFiles` or by its target in
  `testTargets`, since a change to the file it reads selects nothing for it:
  `Warning: Tests/KitTests/GoldenTests.swift uses #filePath, and no entry of
  .affected-tests.json names it, so a change to a file it reads that way doesn't
  select it`. So is a test file that reaches a macro through a helper of another
  file, in its own target or in one its test target depends on: a top-level
  declaration that holds the macro marks its name, so does one that uses a
  marked name, and a test file that uses a marked name is reported with the
  files that hold the macros, `uses #filePath through
  Tests/Support/Files.swift` (row 91). Names are matched alone, so a name two
  declarations share may report a file too many. Name it in an entry with the
  paths it reads. A `#filePath` that only passes a source location on, as a
  parameter's default value (`file: StaticString = #filePath`) or an argument
  labelled `file` or `filePath`, isn't counted; `URL(filePath: #filePath)`,
  which makes a URL to read beside the file, is (row 90). This repository's own
  map names its two such tests.
- **A change to the map itself runs everything**, as one to `Package.swift`
  does, and so does deleting it: a change that narrows the map would otherwise
  run nothing.
- **A file that can't be read** is an error (exit 1), not an empty map: one that
  isn't JSON, an entry with no paths or no tests, a pattern that matches no test
  target or no test file, a path out of the repository.

With `--explain`, each reason names the pattern that matched:

```
Tests/KitTests/OutputTests.swift: ../golden/cases/hard.stdout changed, which .affected-tests.json maps with "../golden/**/*.stdout" to it
```

The map also names XCTest test cases that a file doesn't show, in
`"xcTestCases": ["BaseTestCase"]`, and Swift Testing tags whose tests run
whatever the change selects (row 38):

- **`alwaysRunTags`:** the suites and tests a tag of it marks join every
  selection that runs something, in each test target, as the map's `tests`
  names them. A change that selects nothing still runs nothing.
- **`neverSkipTags`:** those a tag of it marks run also when nothing else is
  selected, for tests that depend on what the tool can't see.
- A tag marks the `@Test` or the `@Suite` whose `.tags(...)` names it, as
  `.smoke` or `Tag.smoke`, and a suite's tags take in everything in it, so a
  tagged suite runs whole and its tests aren't named again; nor is a test the
  selection already runs. Both scanners read the tags, from every test file on
  each run when the map names a tag that applies. When every test runs, the
  tags add nothing.

`affected-tests --help map` describes the whole file, `xcTestCases` and the
tags included, and [Documentation/map.md](map.md) holds the same text.
## Known limits

- **Granularity is per file**, not per test: a selected file runs all its
  suites. Only [the map's `tests`](#declaring-what-a-path-affects) runs a
  single test.
- **A raw identifier**, as in `` @Test func `adds two numbers`() ``, is named
  with its backticks, as `swift test` names it (row 34). XCTest can't run a
  class or a method named so: on macOS the compiler finds no Objective-C name
  for it, and on Linux the code SwiftPM generates to find the tests doesn't
  compile. An escaped keyword, as in `` struct `class` `` or
  `` func `init`() ``, is a name to both scanners (row 95).
- **A helper is followed by its names**, without types: a test file that uses
  the same name for something else is selected too, and one that reaches a
  helper only through a string, as `NSClassFromString` or key-value coding do,
  is missed.
- **Imports are a proxy.** A test file that imports `Feature` is selected when
  anything in `Feature`, or in its dependencies, changes, whether or not the
  test touches the changed code.
- **Transitive visibility.** A file importing only `Feature` that uses a type
  re-exported from `Core` is still covered, because `Feature` depends on `Core`
  and so counts as affected.
- **Macros.** A changed macro target affects the targets that depend on it, and
  so their importers. Changes to the `Testing` library itself or to external
  dependencies are caught only through `Package.resolved`.
- **A test that runs a program** of the package, an executable or a dynamic
  library it loads from the build folder, is reached through no import. Declare
  the target as a dependency of the test target, `.testTarget(name: "ToolTests",
  dependencies: ["tool"])`, which SwiftPM accepts and which also builds it
  before the tests, and a change that affects it runs the whole test target. Or
  name the test in [`.affected-tests.json`](#declaring-what-a-path-affects).
- **Local path dependencies** are followed, as
  [project.md](project.md#how-the-selector-uses-it) says: their targets join the
  package's, and a change there selects the tests that import what it affects.
  When two local packages have a product of the same name, the standalone tool
  can't tell which one a target uses, and runs the tests that depend on it
  whole, as
  [KNOWN-ISSUES.md](../KNOWN-ISSUES.md#a-product-name-in-two-local-packages)
  shows; so does a target name that two packages have, which module aliases
  allow.
- **A test that reads a file by a relative path** isn't pointed out. `swift
  test` runs the tests in the package's folder, so `String(contentsOfFile:
  "data/answer.txt")` reads a file there with no `#filePath`. By default a
  change to such a file still runs the test, since a file in the package that
  no target owns runs everything, and one in a test target's folder runs that
  target whole; with `--ignore-unowned`, `unaffectedPaths`, or an entry that
  maps the file to other tests, it doesn't. Run every test with the data files
  taken away after the build to find such tests, as
  [KNOWN-ISSUES.md](../KNOWN-ISSUES.md#a-test-that-reads-a-file-by-a-relative-path)
  shows (row 92).
- **A test that reads a Swift file as text** isn't selected when the file's
  change touches only comments and white space, which the tool
  [leaves out](#leaving-out-a-change-to-comments). The warning names the file;
  name it in the map, and it counts as changed.
- **SwiftPM only.** Xcode projects and workspaces are not supported in this
  version.
- **Swift scanning is syntactic.** The scanner reads each file on its own, with
  no types resolved (see [Scanners](usage.md#scanners)). When it finds no test
  names, the tool runs the whole test target.
- **Hard cases**, where a file says too little and the tool runs more tests than
  it needs, such as an XCTest base class in another file: `affected-tests --help
  cases` lists each, with how to resolve and check it, and
  [Documentation/cases.md](cases.md) holds the same text.

[KNOWN-ISSUES.md](../KNOWN-ISSUES.md) says what the tool does that costs more
than it should, with what was measured.

Ideas for the next version: Xcode projects (`xcodebuild -only-testing`), as
[project.md](project.md#a-new-kind-of-unit) sketches.
