# conventions

Checks the Swift files of this repository against the rules of
[CONVENTIONS.md](../../CONVENTIONS.md) that a program can check. It is a
package of its own, so that the tool's package doesn't build it, and it reads
the code with swift-syntax, at the version the tool takes. Item 42 of
TODOs-Archive.md.

```sh
swift run --package-path Tools/Conventions conventions Sources Plugins Tests Package.swift Tools/Conventions
swift run --package-path Tools/Conventions conventions --list
swift test --package-path Tools/Conventions
```

It prints each violation as `path:line:column: [Rule] message`, and exits 1
when there are any, 0 when there are none and 2 when it can't run. CI runs its
tests and then the checker, on Linux.

`--only=<path>`, once per file or folder, checks only those files. The checker
still reads every path, because a few rules need what the other files
declare: a type's members in an extension elsewhere, or whether a protocol
inherits `Sendable`. CI passes the Swift files that a change touches, and
checks every file on a push to main or when the checker itself changes: a
change to one file can break a rule in another, which only a full run finds.

Measured in row 42, on 4 cores: this repository's 76 files of code and tests
take 0.6 seconds and 78 MB. Forty copies of them, 3,040 files, take 25 seconds
and 2.2 GB, and 9.9 seconds with `--only` for one file; memory stays, since
every file is parsed for what it declares.

## Before a commit

`.githooks/pre-commit` runs the checker on the staged Swift files, and refuses
the commit on a violation. The README's *Working on this package* says how a
clone turns it on, once:

```sh
git config core.hooksPath .githooks
```

It builds the checker in git's common directory, `conventions-build`, so that
every worktree of the clone shares one build, and from a copy of
`Tools/Conventions` there: SwiftPM builds a package again when it finds it at
another path, which took 10 seconds a commit between worktrees. A release
build takes about five minutes the first time, so the first commits use a
debug build, which takes 40 seconds to build and about 8 to check, while the
release build runs in the background; after that a commit takes about a
second (measured in the swift:6.2 image, row 97). It builds release again when
`Package.resolved` changes. Where Swift isn't installed, as in a cloud
session, it lets the commit through and says so, and CI checks it.
`git commit --no-verify` skips it. `Scripts/test-pre-commit.sh` tests it
(row 97).

## Allowing a violation

Where the code breaks a rule on purpose, as CONVENTIONS.md allows for a force
unwrap that can't fail, a comment on the line of the violation, or on the line
above it, names the rule and, after ` -- `, says why:

```swift
// conventions:disable ForceUnwrap -- the pattern is a literal, which compiles.
let pattern = try! Regex("[a-z]+")
```

It reads as SwiftLint's `swiftlint:disable`, but it covers only its own line
and the next, never the rest of the file, so no `enable` follows it.
`grep -rn 'conventions:disable' Sources Plugins Tests` lists every one.

An allowance that names no rule, says no reason or allows nothing is a
violation itself, so a stale one shows.

## Adding a rule

A rule is a type of its own, in the folder of its group under
`Sources/ConventionsCore`, with a test suite of its own in the same folder
under `Tests/ConventionsCoreTests`:

1. Write a struct that conforms to `Rule`. `violations(in:index:)` returns
   where a file breaks the rule; `group` is its `RuleGroup`, and `section` the
   heading of the section of CONVENTIONS.md it checks, which `RulesTests`
   checks the document has. Its name, the type's, is what a violation and an
   allowance write.
2. Add it to `Rules.all`, with the rules of its group.
3. Write its suite, `<Rule>Tests`, with `Check.violations(of:in:)` or
   `Check.lines(of:in:)`: what it finds, and what it leaves alone.
4. Run it over the repository, and fix or allow what it finds, in a commit
   of its own.
5. In CONVENTIONS.md, say in the section's **Check:** that the rule checks it.

`SourceFile` parses a file once, with the standard operators folded, and gives
a rule its lines, its tokens, every node of a kind (`file.nodes(_:)`), its
comments, and the lines inside string literals and block comments, which the
layout rules leave alone. `Index` holds what all the checked files declare
about each type: its members, its inherited types, whether it writes an
initializer and whether it is a namespace, for a rule about a type whose
extensions are in other files. `Syntax+Conventions.swift` holds the helpers
more than one rule uses.

A rule that only one kind of node needs reads those nodes and maps them to
violations:

```swift
struct ForceUnwrap: Rule {
    func violations(in file: SourceFile, index: Index) -> [Violation] {
        file.nodes(ForceUnwrapExprSyntax.self).map { unwrap in
            self.violation(in: file, at: unwrap.exclamationMark.positionAfterSkippingLeadingTrivia, "no force unwrap")
        }
    }

    var group: RuleGroup {
        .optionals
    }

    var section: String {
        "Force unwrapping is allowed only very seldom"
    }
}
```
