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
| Non-Swift file in a test target (fixtures, JSON, …) | run the **whole test target** |
| Test helper file that imports an affected module | run the **whole test target** |
| Selected file where no suite/test names could be found | run the **whole test target** |
| File outside every target (README, CI config, …) | ignored, or run everything with `--run-all-on-unowned` |
| `.build/`, `.swiftpm/` | always ignored |

## Usage

### As a SwiftPM command plugin

Add the package as a dependency (path or git URL):

```swift
dependencies: [
    .package(path: "../affected-tests"),   // or .package(url: "…", branch: "main")
],
```

Then:

```sh
# Local loop: uncommitted + untracked changes vs HEAD
swift package affected-tests --explain

# CI / pull request: everything since the merge base with main
swift package affected-tests --base origin/main --explain
```

If the plugin sandbox (macOS) blocks `git`, add `--disable-sandbox`:
`swift package --disable-sandbox affected-tests …`

SwiftPM exits with 1 whenever a plugin fails, whatever status the plugin
ends with. So `--format regex`'s exit status 3, "no tests are affected", comes
out of the plugin as 1, like an error (measured with Swift 6.2.4 on Linux).

SwiftPM shows everything a plugin writes on its own standard output, and only
the plugin's diagnostics on standard error. So the plugin reports the tool's
errors as a diagnostic, on standard error, and standard output holds only the
result. `--explain`'s explanation, which the tool writes to standard error,
comes out of the plugin on standard output, after the result: don't capture
the output of a run with `--explain`.

### As a standalone tool

```sh
swift build -c release --package-path path/to/affected-tests
AT=path/to/affected-tests/.build/release/affected-tests

$AT --package-path . --base origin/main --explain
```

The standalone tool reads the package with `swift package describe --type json`.

### Feeding the result to `swift test`

The default output (`--format args`) is one `swift test` argument per line:

| Output | Meaning |
|---|---|
| *(nothing)* | run all tests |
| `--filter` + regex | run the selected tests |
| `--skip` + `.*` | nothing affected, run no tests |

Read it into an array so the regex is not word-split or glob-expanded:

```sh
mapfile -t args < <(swift package affected-tests --base origin/main)   # bash 4+
swift test "${args[@]}"
```

On macOS's default bash 3.2, or in zsh:

```sh
args=(); while IFS= read -r line; do args+=("$line"); done < <(swift package affected-tests --base origin/main)
swift test "${args[@]}"
```

Other formats:

- `--format regex`: just the regex; prints nothing and exits **3** when no tests are affected,
  prints nothing and exits 0 when everything must run. Through the plugin, SwiftPM turns the 3
  into **1**, the status of any error, and prints `error: no affected tests`; run the tool
  directly where a script needs to tell the two apart.
- `--format json`: the full selection, with reasons per test target.
- `--format explain` / `--explain`: a human-readable explanation (`--explain` writes it to stderr).

### Other inputs

- `--changed-files <file>` or `--changed-files -` (stdin): supply the changed paths yourself, e.g. from
  your CI provider. Relative paths are resolved against the package root. A file that can't be read
  is an error (exit 1); an empty one means nothing changed.
- `--model <file>`: supply the package model as JSON (this is how the plugin passes it in).

## Known limits of the import heuristic

- **Granularity is per file**, not per test: a selected file runs all its suites.
- **Imports are a proxy.** A test file that imports `Feature` is selected when anything in `Feature`
  (or its dependencies) changes, whether or not the test touches the changed code.
- **Transitive visibility.** A file importing only `Feature` that uses a type re-exported from `Core`
  is still covered, because `Feature` depends on `Core` and so counts as affected.
- **Macros.** A changed macro target affects targets that depend on it, and thus their importers.
  Changes to the `Testing` library itself or to external dependencies are only caught via
  `Package.resolved`.
- **Local path dependencies** (other packages in the repo) are not followed yet; changes there are
  ignored unless you pass `--run-all-on-unowned`.
- **SwiftPM only.** Xcode projects / workspaces are not supported in this version.
- **Swift scanning is syntactic.** Comments and strings are stripped; the scanner looks at tokens and
  brace depth. Unusual code (e.g. `#if` around a type's opening brace) can confuse it; when no test
  names are found it falls back to running the whole test target.

Keep a full test run on `main` (or nightly) as the safety net.

## Development

```sh
swift test             # 71 Swift Testing tests (probe)
Scripts/coverage.sh    # coverage of the whole package; --help for options
Scripts/coverage.sh --uncovered    # and, per file, what no test runs yet
```

Coverage must reach 90% of lines, regions and functions. GitHub Actions checks
it: on Linux for every push, on macOS for every pull request. Code follows the
rules in [CONVENTIONS.md](CONVENTIONS.md); agents also follow
[AGENTS.md](AGENTS.md).

Built and tested with Swift 6.2 on Linux and macOS by GitHub Actions. Run by hand on Linux, as a
plugin and as a standalone tool, on a sample package mixing Swift Testing and XCTest. Not yet tested:
the plugin inside SwiftPM's sandbox on macOS, and Xcode-generated test IDs.

## Ideas for the next version

- Per-symbol selection with IndexStoreDB (changed declarations → references → tests).
- Per-test coverage maps from a nightly run, to narrow within files.
- Local path-dependency packages and Xcode projects (`xcodebuild -only-testing`).

## License

MIT; see [LICENSE](LICENSE).
