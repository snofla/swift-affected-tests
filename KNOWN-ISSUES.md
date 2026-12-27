# Known issues

What the tool does that costs more than it should, or that a user may trip over, with what was
measured. [Known
limits](https://github.com/snofla/swift-affected-tests/blob/main/Documentation/selection.md#known-limits),
in swift-affected-tests' `Documentation/selection.md`, says what the tool doesn't do.
swift-affected-tests-plugin keeps a copy of this file, taken from each release; its links lead to
swift-affected-tests.

## Performance

### A first run, and a build

- swift-affected-tests-plugin, from a sample package's clean first `swift package affected-tests`, on
  Linux with Swift 6.2.4: 8 s, of which 5.5 s is the 52.6 MB download. On GitHub's runners the
  download took 2.5 s to 3.8 s, on macOS and on Linux. Its CI runs the plugin on macOS and on Linux,
  x86_64 and arm64, after every change.
- swift-affected-tests' own plugin, from the same clean first run, which builds the tool for
  debugging, on Linux with 4 cores: 63.7 s with the `SyntaxScanner` trait, 7.9 s without it.
- The standalone tool, in a clean release build on Linux with 4 cores: 313.4 s with the trait and
  9.2 s without it; the binary is 38.5 MB with it and 0.9 MB without.

### Checking the map's paths

`--explain`, `--format explain` and `--format json` check each path of
[`.affected-tests.json`](https://github.com/snofla/swift-affected-tests/blob/main/Documentation/selection.md#declaring-what-a-path-affects)
against the files git tracks and the changed files, and report one that matches none (row 77). Only
those outputs check, and only when the map has `paths` or `unaffectedPaths`, so `--format args`,
`--format regex` and `--format list` pay nothing.

Measured on Linux in Docker, with a release build and the token scanner, in a git repository of
60,000 files, 200 in each of 300 directories, best of 3:

| Map | Run | Added by the check |
|---|---|---|
| none | 0.12 s | |
| `"Sources"` | 0.27 s | 0.15 s |
| `"Sources/M1/Sub1"` | 0.26 s | 0.14 s |
| `"dta/**"`, which matches nothing | 0.27 s | 0.15 s |
| `"*.md"` | 0.39 s | 0.27 s |
| `"**/*.txt"`, which matches nothing | 0.48 s | 0.36 s |
| `Sources/M1/Sub1`, `**/*.txt` and `dta/**`, with `*.md` in `unaffectedPaths` | 0.63 s | 0.51 s |

- **Two `git` processes cost about 0.12 s** of every check, measured once on their own:
  `git rev-parse --show-toplevel` took 56 ms to start and finish, and `git ls-files -z`, which
  lists the 60,000 files, 69 ms. Most of that is starting a process through Foundation on Linux;
  `git ls-files` itself took 10 ms.
- **A path with a wildcard costs more**, since every file below its fixed part is split into names
  and matched: `**/*.txt` is matched against each of the 60,000. A path without a wildcard compares
  the files' prefixes only.
- **Walking the files on disk instead** took 2.8 s for the 60,000, against 95 ms for `git ls-files`
  run from the same program, best of 5, which is why the check asks git. On swift-affected-tests, 78
  files, the walk took 6 ms and git 53 ms; on swift-syntax's checkout, 843 files, 53 ms and 54 ms.
  A package in no git repository gets no report.

## Selection

### A product name in two local packages

When two packages that a package depends on by path each have a product of the same name, the
standalone tool can't tell which one a target uses. A change that reaches either product then runs
every test target that depends on that target whole, and the tool warns of it on every run. The
plugin knows which package the product comes from, and selects as usual.

The scenario: A depends by path on B and on C, which each have a library product named `Shared`,
and A's `ACore` uses B's. `ACoreTests` has two files: one imports `ACore`, the other imports
nothing of A.

```text
Packages/
├── A/   ACore, ACoreTests        .package(path: "../B"), .package(path: "../C")
├── B/   BShared                  .library(name: "Shared", targets: ["BShared"])
└── C/   CShared                  .library(name: "Shared", targets: ["CShared"])
```

```swift
// A's Package.swift
.target(name: "ACore", dependencies: [.product(name: "Shared", package: "B")]),
.testTarget(name: "ACoreTests", dependencies: ["ACore"]),
```

| Changed | The plugin | The standalone tool |
|---|---|---|
| `../B/Sources/BShared/BShared.swift` | `ACoreTests`: the file that imports `ACore`, 1 of 2 tests | `ACoreTests` whole, 2 of 2 |
| `../C/Sources/CShared/CShared.swift` | no test: `ACore` doesn't use C | `ACoreTests` whole, 2 of 2 |

On every run, whatever changed, the standalone tool warns:

```
warning: the product Shared, which ACore uses, is in more than one local package (../B, ../C), so which one it uses is unknown: a change that reaches it runs every test target that depends on ACore whole
```

and `--explain` gives the reason under the test target:

```
ACoreTests: all tests
  - the product Shared, which ACore uses, is in more than one local package (../B, ../C), so which one it uses is unknown; running the whole target
```

The manifest names the package, `package: "B"`, but `swift package describe --type json`, which the
standalone tool reads, and `--model` with its output, gives the product's name alone:
`"product_dependencies" : ["Shared"]`. Rather than guess, the tool runs every test of the ambiguous
subgraph, `ACore` and the targets that depend on it, and warns, so that a team whose runs take long
finds why: the Maintainer's decision on 2026-12-27 (row 88). Renaming one of the products, or
using the plugin, ends it. A target name that two packages have, which module aliases allow, is
treated the same way, with a warning that names the target.

`affected-tests --check` lists the ambiguity, whatever changed, with its subgraph, `ACore`, and
the test target it runs whole, `ACoreTests`, and exits with 4; through the plugin it lists none
(row 89).

Measured with Swift 6.2 on Linux: SwiftPM builds this package, whether `ACore` uses B's product
alone or both, and `describe` gives `["Shared"]` for it; the table is what the tool and the plugin
selected for each change, with `--explain`.

### A test that reads a file by a relative path

`swift test` runs the tests in the package's folder, so a test can read a fixture there by a
relative path, with no `#filePath` or `#file`, and the test works. The check for hidden inputs looks
for those two macros only, in a test file or in a declaration it uses through another file (rows
83, 90 and 91), so such a test isn't reported. By default that costs nothing in safety: a changed
fixture in the package's folder that no target owns runs every test, and one in a test target's
folder runs that target whole. The test is left out where a change to the fixture runs less than
that, and the report would have told you to name it:

| A change to `data/answer.txt`, which `RelativeTests` reads | Selected |
|---|---|
| By default, with `{}` as the map | every test, 4 of 4 |
| In the test target's folder instead, `Tests/KitTests/Fixtures/` | the whole test target |
| With `--ignore-unowned` | nothing, with a warning |
| With an entry that maps `data/**` to `OlderTests.swift` alone | `older()`, 1 of 4 |
| With `data/**` in `unaffectedPaths` | nothing |

A fixture outside the package's folder is ignored with a warning unless the map maps it, and one in
another target's folder selects what that target's change selects; neither reaches such a test.

```swift
// Tests/KitTests/RelativeTests.swift: not reported
#expect(try String(contentsOfFile: "data/answer.txt", encoding: .utf8) == "\(answer())\n")
```

A string literal that starts with `../` or `./` would find some such tests, but would miss this one
and name tests that only build paths; rather than guess in a warning, the Maintainer chose on
2026-12-27 to document it (row 92). `--check` says so where it finds no hidden inputs.

To find such tests, build them, take the data files away, and run every test:

```sh
swift build --build-tests
mv data /tmp/data-away
swift test --skip-build     # every test that reads data/ fails
mv /tmp/data-away data
```

Measured with Swift 6.2 on Linux, on a package with `data/answer.txt` and four tests that read it:
through `URL(fileURLWithPath: #filePath)`, `URL(filePath: #filePath)`, a helper of a support target,
and the relative path above. `affected-tests --check` reports the first three, with either
scanner; with `data/` taken away after the build, all four fail. The table is what
`affected-tests --explain --include-uncommitted` selected with `data/answer.txt` changed, and with
the fixture moved into the test target's folder and changed there.
