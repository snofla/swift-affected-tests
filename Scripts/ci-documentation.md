# Documentation in CI

A change in which every file is documentation is not built or tested in CI:
`Scripts/ci-changes.sh` reads this file and tells the workflows so. The rows
check still runs on every change, and the jobs still report, so the checks
main's ruleset requires pass. Item 21 of TODOs-Archive.md. The format:

- Each pattern is an extended regular expression (POSIX ERE, as bash's `=~`
  reads it), matched against a changed file's path from the repository's
  root, such as `Docs/TODOs.md`. It matches anywhere in the path unless it is
  anchored with `^` or `$`.
- A path that a pattern under **Not documentation** matches is code, whatever
  else matches it. Otherwise a path that a pattern under **Documentation**
  matches is documentation. Any other path is code.
- **Every pattern needs a reason**, on `#` lines directly above it. Patterns
  on consecutive lines share the reason above them; an empty line ends it. A
  pattern without a reason, an invalid pattern, or a `##` section other than
  the two below makes the script exit 2, and the CI job fails.
- This file is under `Scripts/`, so changing it is not a documentation-only
  change: the list is tested the first time it changes.

The list is the Maintainer's to decide.

Everything above the first section is documentation and is not read as a
rule.

## Documentation
# Markdown: AGENTS.md, the row files and the workflow's own files. The
# README and CONVENTIONS.md are read, below.
\.md$

# The license text.
^LICENSE$

# The workflow's copies. Docs/check-rows.py is code, but the rows check runs on
# every change anyway.
^Docs/

# Documents for readers, such as Documentation/overview.html (row 69): no
# target, test or script reads them but installing.md, below.
^Documentation/

# GitHub Pages' switch to serve the files as they are, without Jekyll, so
# that the overview renders (#99): no target, test or script reads it.
^\.nojekyll$

## Not documentation
# Scripts/coverage.sh reads Scripts/coverage-exclusions.md, and this file
# decides what CI skips, so every file under Scripts/ is code.
^Scripts/

# The workflows themselves.
^\.github/

# VersionTests reads CHANGELOG.md, whose newest release must be the version
# that --version prints. Item 28 of TODOs-Archive.md.
^CHANGELOG\.md$

# VersionTests reads them too: the README may name no release of
# swift-affected-tests-plugin later than this package's (row 47), and
# installing.md names this package's version (row 86). Skipped as
# documentation, a change to either was tested only by the checks a session
# ran on main after a merge.
^README\.md$
^Documentation/installing\.md$

# The conventions checker's RulesTests reads it: every rule names the section
# of CONVENTIONS.md it checks, which must be there, so that renaming a section
# shows. Item 42 of TODOs-Archive.md.
^CONVENTIONS\.md$
