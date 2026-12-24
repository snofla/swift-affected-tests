# Known issues

What the tool does that costs more than it should, or that a user may trip over, with what was
measured. The README's [Known limits](README.md#known-limits) say what the tool doesn't do.

## Performance

### Checking the map's paths

`--explain`, `--format explain` and `--format json` check each path of
[`.affected-tests.json`](README.md#declaring-what-a-path-affects) against the files git tracks and
the changed files, and report one that matches none (row 77). Only those outputs check, and only
when the map has `paths` or `unaffectedPaths`, so `--format args`, `--format regex` and
`--format list` pay nothing.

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
  run from the same program, best of 5, which is why the check asks git. On this repository, 78
  files, the walk took 6 ms and git 53 ms; on swift-syntax's checkout, 843 files, 53 ms and 54 ms.
  A package in no git repository gets no report.
