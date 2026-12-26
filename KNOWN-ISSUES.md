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
