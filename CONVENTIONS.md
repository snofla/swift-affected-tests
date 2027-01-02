# Code conventions

How code in this repository is written, beyond what the compiler already
enforces. Each rule says what it asks, why, and shows an example and a
counter-example. The rules hold for all Swift code here: `Sources/`, `Plugins/`
and `Tests/`.

They are adapted from the conventions of another framework, with that
project's history taken out. A rule is added, changed or dropped by editing
this file, saying why.

**The rules are guidelines.** Where keeping one would cost more than it gives,
the code departs from it, with a `//` comment at that place saying why, and the
rule lists the exception. Where the checker checks the rule, the comment is an
allowance, which names the rule: `// conventions:disable ForceUnwrap -- <why>`.
A place that departs from a rule without that is a bug to fix. Today there are
no exceptions.

**How to read an example.** An example labeled with a method is this
repository's own code. An unlabeled one is a sketch of the shape. A
counter-example labeled with a method is that code as it was before these
conventions were applied, at commit `da5d668`. *Check* says how a rule is
checked: by the compiler, by reading, or by `conventions`, the checker in
`Tools/Conventions`, with the name of its rule. CI runs the checker over
`Sources/`, `Plugins/`, `Tests/` and the checker itself (row 42), and
`Tools/Conventions/README.md` says how to run it and how to add a rule.

## Contents

- [Formatting](#formatting)
  - [Four spaces, no tabs, no trailing whitespace](#four-spaces-no-tabs-no-trailing-whitespace)
  - [Blank lines](#blank-lines)
  - [No hard line length](#no-hard-line-length)
  - [A list that breaks puts one item on each line](#a-list-that-breaks-puts-one-item-on-each-line)
  - [An expression that breaks puts the operator first](#an-expression-that-breaks-puts-the-operator-first)
  - [No vertical alignment](#no-vertical-alignment)
- [Files](#files)
  - [The general comes first, the detail it uses follows](#the-general-comes-first-the-detail-it-uses-follows)
  - [A file's top-level code comes first](#a-files-top-level-code-comes-first)
- [Types](#types)
  - [A type lays out its members in groups](#a-type-lays-out-its-members-in-groups)
  - [A stored property is a `let`, set by an initializer the type writes out](#a-stored-property-is-a-let-set-by-an-initializer-the-type-writes-out)
  - [`Selector` is written in full where a type is named, outside its module](#selector-is-written-in-full-where-a-type-is-named-outside-its-module)
- [Comments](#comments)
  - [A comment says what the code does first](#a-comment-says-what-the-code-does-first)
- [Members and `self`](#members-and-self)
  - [A member is always qualified](#a-member-is-always-qualified)
- [Parameters](#parameters)
  - [A closure parameter is optional, and the body supplies the default](#a-closure-parameter-is-optional-and-the-body-supplies-the-default)
- [Guards](#guards)
  - [A guard comes first, never after a change of state](#a-guard-comes-first-never-after-a-change-of-state)
  - [A guard's else body is one statement](#a-guards-else-body-is-one-statement)
  - [A guard is never nested inside another conditional](#a-guard-is-never-nested-inside-another-conditional)
  - [An early exit is a guard, not an `if` inside an `if`](#an-early-exit-is-a-guard-not-an-if-inside-an-if)
  - [A guard in a loop skips an iteration or ends the loop](#a-guard-in-a-loop-skips-an-iteration-or-ends-the-loop)
- [`switch` and `case`](#switch-and-case)
  - [A case's condition is in its pattern](#a-cases-condition-is-in-its-pattern)
  - [A case that only returns comes first, where the patterns allow it](#a-case-that-only-returns-comes-first-where-the-patterns-allow-it)
  - [A value chosen per case is bound by a `switch` expression](#a-value-chosen-per-case-is-bound-by-a-switch-expression)
  - [A switch in every case on the same value is one switch on a tuple](#a-switch-in-every-case-on-the-same-value-is-one-switch-on-a-tuple)
  - [A case's body is on a line of its own](#a-cases-body-is-on-a-line-of-its-own)
  - [A case's comment follows its pattern](#a-cases-comment-follows-its-pattern)
- [Operators](#operators)
  - [An operator is spaced by its operands](#an-operator-is-spaced-by-its-operands)
  - [A range is written tight, and an expression operand is parenthesized](#a-range-is-written-tight-and-an-expression-operand-is-parenthesized)
- [Expressions](#expressions)
  - [One step per expression](#one-step-per-expression)
  - [A conversion is bound on a line of its own](#a-conversion-is-bound-on-a-line-of-its-own)
  - [A long ternary is an `if … else` expression over several lines](#a-long-ternary-is-an-if--else-expression-over-several-lines)
- [Optionals and errors](#optionals-and-errors)
  - [Force unwrapping is allowed only very seldom](#force-unwrapping-is-allowed-only-very-seldom)
- [Loops](#loops)
  - [A value-building loop is `map`, `flatMap` or `reduce(into:)`](#a-value-building-loop-is-map-flatmap-or-reduceinto)
  - [A loop's body stays shallow](#a-loops-body-stays-shallow)
- [Concurrency](#concurrency)
  - [Every target is checked completely, with Approachable Concurrency](#every-target-is-checked-completely-with-approachable-concurrency)
  - [A public type that holds values states `Sendable`](#a-public-type-that-holds-values-states-sendable)
  - [Concurrency is structured, and safety is never asserted](#concurrency-is-structured-and-safety-is-never-asserted)
- [Tests](#tests)
  - [Every public initializer, method and computed property has a test that calls it](#every-public-initializer-method-and-computed-property-has-a-test-that-calls-it)
- [Left out](#left-out)

## Formatting

### Four spaces, no tabs, no trailing whitespace

Indent by four spaces, never a tab. A line ends with its last character, and an
opening brace ends the line that opens the block. A short closure inside an
expression, as `{ $0.target < $1.target }`, may stay on its line.

**Why:** one indentation renders the same in every editor, diff and review
tool, and whitespace nobody can see makes changes nobody meant.

```swift
// Example: `Selector.reverseClosure(of:)`
while let next = queue.popLast() {
    for dependent in dependents[next] ?? [] {
        // …
    }
}

// Counter-example: `Paths.normalize(_:)`, before
while result.count > 1 && result.hasSuffix("/") { result.removeLast() }
```

**Check:** `conventions`: `Tabs`, `TrailingWhitespace` and `LoneBrace`.

### Blank lines

One blank line between a file's opening comment or imports and its first
declaration, and two between top-level declarations. A `// MARK:` comment
between top-level declarations takes the two blank lines above it. One blank
line between members. A namespace, an enum without cases such as `Project`,
holds types as a file does, so two blank lines go between the types it holds,
in it and in its extensions.

**Why:** the two blank lines mark where one top-level declaration ends and the
next begins, which a single blank line between members doesn't. A namespace's
types are top-level declarations in all but name. Decided by the Maintainer
in row 42.

```swift
// Example: `Selector.swift`
/// Selects test files by correlating imports with changed modules.
public struct Selector: Sendable {
    // …
}


public struct Selection: Codable, Equatable, Sendable {
    // …
}
```

**Check:** `conventions`: `BlankLines`, which lets stored properties, cases and
type aliases of the same kind stand on consecutive lines.

### No hard line length

A line has no column limit, in code or in comments. Break it where the break
helps the reader, and keep it whole where it reads at a glance.

**Why:** where a line breaks is decided by what reads best, since a fixed
column forces breaks in the middle of a phrase and hides the shape of the code;
and editors wrap soft, so a fixed column adds churn whenever a name changes.
This document is the exception: its prose is wrapped at 80 columns, so that it
reads the same in a terminal. Its headings, the links in its contents, the
commands and the counter-examples quoted as the code was are left whole.

### A list that breaks puts one item on each line

When a parameter or argument list doesn't fit a line, each parameter or
argument goes on a line of its own, indented four spaces from the line that
opens the list, and the closing parenthesis goes on a line of its own, at that
line's indentation. A type's conformance list stays on one line however long.

**Why:** a rename then changes one line, not every line aligned under it, so
the diff shows what changed, and every item starts at the same column whatever
the name before the parenthesis.

```swift
// Example: `Selector.init(project:options:scanner:readFile:)`
public init<Scanner: SourceScanning>(
    project: Project.Model,
    options: Options = .init(),
    scanner: Scanner.Type = TokenScanner.self,
    readFile: (@Sendable (String) -> SourceFacts?)? = nil
) {

// Counter-example: a target in `SelectorTests`, before
.init(name: "FeatureTests", moduleName: "FeatureTests", kind: .test, directory: "/pkg/Tests/FeatureTests",
      sources: [ … ],
      dependencies: ["Feature", "Other"]),
```

**Check:** `conventions`: `BrokenList` finds a parameter or argument list that
breaks otherwise, and `Indentation` a line indented by anything but a multiple
of four spaces, which is how a continuation aligned under a parenthesis shows.
The text of a multi-line string literal and of a block comment is left alone.

### An expression that breaks puts the operator first

When an expression breaks at a binary operator, the operator starts the
continuation line, indented four spaces.

**Why:** the reader sees at the left edge how the lines join, without reading
to the end of the line before.

```swift
// Example: `Project.Unit.isManifest(_:)`
relative == "Package.swift"
    || (relative.hasPrefix("Package@swift-") && relative.hasSuffix(".swift") && !relative.contains("/"))

// Counter-example
relative == "Package.swift" ||
    (relative.hasPrefix("Package@swift-") && /* … */)
```

**Check:** `conventions`: `OperatorFirst`.

### No vertical alignment

A run of lines is not padded into columns: no `=`, colon, case body or trailing
comment lined up with its neighbors. One space goes where the grammar wants
one. A code sample in a doc comment, and the usage text of `main.swift`, may
align, since they read as a table.

**Why:** a line reads by its own words and spacing, not by columns padded to
match its neighbors. And a rename in one line doesn't realign the lines around
it, so the diff holds only the change.

```swift
// Example
let stdout = out.fileHandleForReading.readDataToEndOfFile()
let stderr = err.fileHandleForReading.readDataToEndOfFile()

// Counter-example
let model     = self.model
let affected  = self.reverseClosure(of: changed)
```

**Check:** `conventions`: `Alignment` finds a run of spaces inside a line,
outside comments and string literals.

## Files

### The general comes first, the detail it uses follows

A file reads from the general to the detailed. Its main type, the one its
public API enters through, comes first; the types it uses follow; the detail,
often internal or private, comes last. Within a type, and within each group of
its members, a member comes above the members it calls, so a reader who wants
to know more reads on down.

Where the member groups would put a detail above the code that uses it, such as
a nested type or a static helper that only one method or property uses, the
detail moves into an extension further down the file. Its access stays as it
was: on each member, or once on the extension when all its members share it.
Moving code doesn't change its access.

A local function stays above the statements that call it, as Swift requires.

**Why:** a reader opening a file sees what it does first, and dives into how
only when they choose to, as in a C or C++ file, where the general
implementation is on top and the `static`, protected or private detail follows.
Detail that only the file needs gathers at the bottom, where it is out of the
way.

```swift
// Example: `Selector.swift`
public struct Selector: Sendable {
    public struct Options: Sendable {
        // …
    }

    public init<Scanner: SourceScanning>(
        // …
    ) {
        // …
    }

    public func select(changedFiles: [String]) -> Selection {
        // … calls classify, reverseClosure and testTargetSelections
    }

    // MARK: Changed files

    func classify(_ files: [String]) -> Changes {
        // …
    }

    // … the rest, down to `relative(_:)`, which the methods above call

    public let project: Project.Model
    // …
}

public struct Selection: Codable, Equatable {
    // …
}

extension Selector {
    /// The changed files, sorted by what they belong to.
    struct Changes {
        // …
    }
}

// Counter-example: `Output.swift`, before
extension Selection {
    /// "`label`: `items`", or nil when there are no items.
    static func line(_ label: String, listing items: [String]) -> String? {
        // … a helper, above the public API that uses it
    }

    public func json() throws -> String {
        // …
    }

    // …
}
```

**Check:** no `grep` reads what calls what, so this is kept by reading.

### A file's top-level code comes first

A file with top-level code, such as `main.swift`, starts with it, after its
`import`s. The types and functions that code uses follow, from the general to
the detailed. A value they read is not a global `let` but a `static let` on a
type, which is set the first time it is read. A global `let` in `main.swift` is
set only when the program reaches it.

**Why:** the program is what a reader looks at first, and it reads as an
outline; the details it calls on come after, as in a C or C++ file that puts
the general implementation on top. A `static let` stays safe to read from the
top of the file, where a global `let` declared further down is not yet set.

```swift
// Example: `main.swift`
import AffectedTestsCore
import Foundation

let arguments = Array(CommandLine.arguments.dropFirst())
let options = parse(arguments)
// … the rest of the program

struct Options {
    // …

    /// The text `--help` prints.
    static let usage = """
    USAGE: affected-tests [options]
    // …
    """
}

func parse(_ arguments: [String]) -> Options {
    // …
}

// Counter-example: `main.swift`, before
let usage = """
USAGE: affected-tests [options]
// …
"""

struct Options {
    // …
}

func parse(_ args: [String]) -> Options {
    // …
}

let options = parse(Array(CommandLine.arguments.dropFirst()))
// … the rest of the program
```

**Check:** `conventions`: `TopLevelCodeFirst` finds code, or a global variable,
after the first declaration of a `main.swift`.

## Types

### A type lays out its members in groups

Every struct, class, actor, protocol and extension lays out its members in
groups, in this order: nested types, initializers, methods, properties. Every
`let` and `var` is a property, computed ones included, so the properties are at
the bottom. A `typealias` is a nested type, `deinit` an initializer and a
`subscript` a method, and `static` doesn't change a member's group. An enum's
`case`s come before all of these. Within a group, members go from the general
to the detailed, as
[The general comes first](#the-general-comes-first-the-detail-it-uses-follows)
says; the stored properties keep the order their initializer takes them in. A
test suite is a type like any other: its fixtures are properties, below its
tests.

**Why:** a reader finds a member by what kind it is, without searching, and
every type has the same shape: what it contains and how it is made come first,
what it does next, and the values it holds last.

```swift
// Example: `Project.Unit`
public struct Unit: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        // …
    }

    public init(kind: Kind = .package, name: String? = nil, directory: String, targets: [Target]) {
        // …
    }

    public func target(named name: String) -> Target? {
        // …
    }

    public func normalized() -> Unit {
        // …
    }

    public let kind: Kind
    public let name: String
    /// Absolute path of the folder that holds its description.
    public let directory: String
    public let targets: [Target]
}

// Counter-example: `SelectorOptions`, before
public struct SelectorOptions {
    public var runAllOnUnownedFiles = false
    public var runAllFiles: [String] = ["Package.swift", "Package.resolved"]

    public init() {}
}
```

**Check:** `conventions`: `MemberOrder`. Which member is the more general is
kept by reading.

### A stored property is a `let`, set by an initializer the type writes out

Every stored property of every type is a `let`. A value that changes is a new
value: a method returns a copy with the change, as
`TestTargetSelection.runningAll(because:)` does, and a value built in steps is
built in local variables and made in one go at the end, as
`TokenScanner.testDeclarations(inTokens:)` makes its `TestDeclarations`. A function's local
variables may be `var`, and a computed property is declared with `var`, as
Swift requires.

Every type writes out its initializer, even where Swift's memberwise
initializer would do the same. A type that is only decoded, such as
`Project.SwiftPackageReader`'s `Describe`, relies on `Decodable`'s `init(from:)` instead.

**Why:** in the Maintainer's words, from the review of pull request #1: "They
can all be initialised using the initialiser." A value that can't change is
whole from the moment it is made, so no code sees it half built, and it can be
shared between tasks without a lock, which the move to Structured Concurrency
needs. A written-out initializer shows how a value is made, and still works
when the type is public, whose memberwise initializer is internal.

```swift
// Example: `Shell.Output`
struct Output {
    init(status: Int32, stdout: Data, stderr: Data) {
        self.status = status
        self.stdout = stdout
        self.stderr = stderr
    }

    let status: Int32
    let stdout: Data
    let stderr: Data
}

// Counter-example: the same type, before
struct Output {
    var status: Int32
    var stdout: Data
    var stderr: Data
}

// Example: `Selection.TestTargetSelection.runningAll(because:)`
func runningAll(because reason: String) -> Self {
    Self(
        target: self.target,
        // …
        all: true,
        // …
        reasons: self.reasons + [reason]
    )
}

// Counter-example: the same method, before
mutating func runAll(because reason: String) {
    self.all = true
    self.reasons.append(reason)
}
```

**Check:** `conventions`: `StoredLet` finds a stored `var` in a type, and
`WrittenInitializer` a struct with a stored property that has no value and no
initializer written out, in the struct or an extension, unless it is
`Decodable`.

### `Selector` is written in full where a type is named, outside its module

Outside `AffectedTestsCore`, a type annotation, a return type, a generic
argument or an array's element type names the selector as
`AffectedTestsCore.Selector`, and its nested types as
`AffectedTestsCore.Selector.Options`. A call, `Selector(…)`, may stay short.
Inside `AffectedTestsCore` the module's own `Selector` is meant, and nothing
needs the module's name.

**Why:** on macOS, Foundation brings in Objective-C's `Selector` type, so a
bare `Selector` where a type is named is ambiguous in a file that imports both
Foundation and `AffectedTestsCore`. Linux has no such type, so a build there
passes, and only the macOS build fails: #117's did, with "'Selector' is
ambiguous for type lookup in this context". A call still resolves on macOS, by
its labels.

```swift
// Example: `Command.checker`, after #117's fix
static func checker(_ options: Options, project: Project.Model, testMap: TestMap) -> AffectedTestsCore.Selector {
    // …
    return Selector(project: project, options: .init(testMap: testMap), scanner: TokenScanner.self)
}

// Counter-example: the same, as #117 first pushed it
static func checker(_ options: Options, project: Project.Model, testMap: TestMap) -> Selector {
    // …
}
```

**Check:** the compiler, in CI's macOS build. `macOS` runs on every pull
request that changes code, and fails with "'Selector' is ambiguous for type
lookup in this context" where a bare `Selector` names a type. A pull request is
ready only when `macOS` is green, as AGENTS.md says.

## Comments

### A comment says what the code does first

An ordinary `//` comment opens with a short paragraph saying what the code
does, in plain words. After it come only the reasons a maintainer needs at that
spot, one short line each, as a list. A history of the design goes in the
commit message, not the comment.

**Why:** a reader comes to a comment to learn what the code does; a reason they
need is easier to find on a line of its own, and a history mid-sentence buries
both.

```swift
// Example: `Paths.normalize(_:)`
// Resolves symlinks in the longest prefix that exists, and appends the
// rest unchanged.
// - A deleted file keeps its path this way.

// Counter-example: the same comment, before
// Resolve symlinks for the longest existing prefix; deleted files keep their tail.
```

## Members and `self`

### A member is always qualified

An instance member is written with `self.`, a static one with `Self.`. A call
through another type's name, as `Paths.normalize(_:)` or `Shell.run(_:in:)`
from `Git`, is qualified already.

**Why:** a member is told apart from a local or a parameter at a glance, and an
instance member from a static one, without looking up where the name is
declared. A parameter that shadows a property can't be mistaken for it.

```swift
// Example: `TokenScanner.parse(_:)`
let code = Self.stripCommentsAndStrings(source)
let lines = code.split(separator: "\n", omittingEmptySubsequences: false).map { line in
    Self.tokenize(String(line))
}

// Counter-example: `Selector.owningTarget(of:)`, before
if let t = model.targets.first(where: { $0.sources.contains(file) }) { return t }
```

**Check:** `conventions`: `SelfQualification`, as far as the checked files tell:
a bare name is a violation when the type, or one of its extensions among the
files, declares a property or a method of that name, and nothing around the use
binds it. A member from a protocol or a superclass isn't known to it.

## Parameters

### A closure parameter is optional, and the body supplies the default

A closure a caller may leave out is an optional parameter, `nil` by default,
and the body picks the closure with `??`. A closure, or a function named as
one, is never a parameter's default value.

**Why:** a default closure in a signature is code that no test of the caller
reaches, which makes it untestable coverage; it is also part of the ABI.

```swift
// Example: `Selector.init(project:options:scanner:readFile:)`
public init<Scanner: SourceScanning>(
    project: Project.Model,
    options: Options = .init(),
    scanner: Scanner.Type = TokenScanner.self,
    readFile: (@Sendable (String) -> SourceFacts?)? = nil
) {
    // …
    self.readFile = readFile ?? { path in
        Scanner.scan(fileAt: path, xcTestCases: xcTestCases)
    }
}

// Counter-example: the same initializer, before
public init(model: PackageModel, options: SelectorOptions = .init(), readFile: @escaping (String) -> SourceFacts? = SourceScanner.scan(fileAt:)) {
```

**Check:** `conventions`: `ClosureDefault`.

## Guards

A guard states a condition the rest of the function may assume. The rules
below keep it doing that. They hold for a function's body, a local function's
included, but not for a closure inside it: a closure is a small function of its
own, shaped by the code it serves.

### A guard comes first, never after a change of state

A guard comes first, or after declarations and other guards. It never follows
code that has changed state. A guard after a loop or a branch that changes
nothing is fine.

**Why:** a guard after a state change refuses after the function has already
acted, and the reader meets the refusal after the code it refuses.

```swift
// Example: `Shell.run(_:in:)`, with running the program in a step of its own
let output = try Self.execute(arguments, in: directory)
guard output.status == 0 else {
    throw ShellError(arguments: arguments, output: output)
}
return String(decoding: output.stdout, as: UTF8.self)

// Counter-example: the same method, before
try process.run()
// … reads the pipes
process.waitUntilExit()
guard process.terminationStatus == 0 else {
    throw ShellError(…)
}
```

### A guard's else body is one statement

Where the refusal is a single `return` and the condition binds nothing, invert
the guard. Otherwise the body calls a local function or a private method that
names the step. A named step followed by `return` is two statements: write
`return self.step(…)`, which Swift allows in a method that returns nothing
too.

**Why:** the else is the exit. When it is one line, the reader sees where the
function leaves and is back on the main path at once, and a named helper says
what the exit does.

```swift
// Example: `Selector.including(changedFile:in:)`
guard facts.declaresTests else {
    return selection.runningAll(because: "\(relative): helper file changed")
}

// Counter-example: `Selector.select(changedFiles:)`, before
guard let target = owningTarget(of: file) else {
    if options.runAllOnUnownedFiles && Paths.isInside(file, model.root) {
        selection.runAllReason = selection.runAllReason ?? "…"
    }
    selection.ignoredFiles.append(relative(file))
    continue
}
```

**Check:** `conventions`: `GuardElse`, outside loops and closures. Whether the
condition should be inverted is kept by reading.

### A guard is never nested inside another conditional

A guard isn't written inside an `if`, inside another guard's else body, or
inside a `case` (for that, see the `switch` rules).

**Why:** a guard reads as a precondition of the function it is in. Nested, it
is a precondition of nothing in particular, and the reader has to work out
which path it guards.

```swift
// Example: `Command.loadProject(_:packagePath:)`
guard let modelPath = options.modelPath else {
    return try Project.SwiftPackageReader().project(at: packagePath)
}
guard let data = FileManager.default.contents(atPath: modelPath) else {
    throw CommandError("cannot read \(modelPath)")
}

// Counter-example: the same code, before
if let modelPath = options.modelPath {
    guard let data = FileManager.default.contents(atPath: modelPath) else { fail("cannot read \(modelPath)") }
    model = try JSONDecoder().decode(PackageModel.self, from: data)
} else {
    model = try PackageModel.describe(packageAt: packagePath)
}
```

**Check:** `conventions`: `NestedGuard`.

### An early exit is a guard, not an `if` inside an `if`

**Why:** each nested `if` adds a level the reader carries to the end of the
block. A guard ends the function's interest in that case where it stands and
leaves the rest unindented.

```swift
// Example: `Paths.join(_:_:)`
guard !relative.hasPrefix("/") else {
    return relative
}

// Counter-example: the same method, before
if relative.hasPrefix("/") { return relative }
```

### A guard in a loop skips an iteration or ends the loop

A guard may stand inside a loop's body, where it exits with `continue` to skip
an iteration or `break` to end the loop. Its else body is that exit, and at
most one statement before it: a call that names the step the skip needs.

**Why:** inside a loop, a guard states what the rest of an iteration may
assume, as it states a function's precondition elsewhere, and the same reason
keeps its exit brief.

```swift
// Example
for file in files {
    guard file.hasSuffix(".swift") else {
        continue
    }
    // …
}
```

Today no loop here holds a guard: the loops of `Selector.select(changedFiles:)`
that did became `reduce` over named steps.

**Check:** `conventions`: `GuardInLoop`.

## `switch` and `case`

### A case's condition is in its pattern

A condition that decides whether a case applies goes in the case, as `case …
where`, never in a `guard` or an `if` inside its body.

**Why:** the patterns of a `switch` are where a reader looks to see which
values go where. A condition inside a case's body hides part of that decision
below the case it belongs to.

```swift
// Example: `TokenScanner.testDeclarations(inTokens:)`
case "@" where next == "Test" && depth == 0:
    declaresTests = true
    pendingTestAttribute = true
case "@" where next == "Test" || next == "Suite":
    declaresTests = true

// Counter-example: the same cases, before
case "@":
    if i + 1 < tokens.count {
        let attr = tokens[i + 1]
        if attr == "Test" || attr == "Suite" { facts.declaresTests = true }
        if attr == "Test" && depth == 0 { pendingTestAttribute = true }
    }
```

**Check:** `conventions`: `CaseCondition` finds an `if` without an else that
only exits, at the start of a case's body, and `NestedGuard` a guard in a case.

### A case that only returns comes first, where the patterns allow it

A case whose whole job is to return goes at the top of the `switch`, as a
`case … where` of its own, so the early exit is the first thing a reader
meets.

**Why:** an early exit has to catch the reader's eye, and an `if` buried in a
case's body doesn't.

**When it yields:** where the paths that do nothing are several and share no
pattern, putting each first means negating it into a case of its own. Prefer
one `default` that returns, with a comment naming the paths it covers; Swift
requires `default` last.

```swift
// Example: `Selector.classify(_:into:)`
switch (runAllFile, target) {
case _ where self.isBuildOutput(file):
    // Build output is never a source change, even when not git-ignored.
    return
case (let runAllFile?, _):
    // …
```

### A value chosen per case is bound by a `switch` expression

**Why:** a constant bound once can't be left unassigned on a path, and the
compiler says so if a case is missed.

```swift
// Example: `AffectedTestsPlugin.model(of:)`
let kind = switch module.kind {
case .test:
    "test"
// …
default:
    "library"
}

// Counter-example: the same code, before
let kind: String
switch module.kind {
case .test: kind = "test"
// …
default: kind = "library"
}
```

### A switch in every case on the same value is one switch on a tuple

When every case of a `switch` holds a `switch` on the same value, the two are
one `switch` on a tuple of both, with a case for each pair that matters.

**Why:** the nested switches put every case a level deeper and repeat the
inner cases in each outer one; the tuple's cases read as a table, and `_`
says where the inner value doesn't matter. The rule is SwiftLint's proposed
`unnest_switches_using_tuple` (realm/SwiftLint#6081), added in row 42 as the
first rule written after the checker.

**When it yields:** a case that binds the inner value's name itself, in its
pattern as `case .some(let b)` or in a statement before the inner `switch`,
switches on a value of its own, and stays nested.

```swift
// Example
switch (a, b) {
case (.one, .one):
    f()
case (.one, .two):
    g()
case (.two, _):
    h()
}

// Counter-example
switch a {
case .one:
    switch b {
    case .one:
        f()
    case .two:
        g()
    }
case .two:
    switch b {
    case .one, .two:
        h()
    }
}
```

**Check:** `conventions`: `NestedSwitch` finds a `switch` whose every case
holds, as one of its statements, one `switch` on the same name or member,
which the case doesn't bind itself. Today the code here has no such switch.

### A case's body is on a line of its own

Every `switch`, whether a statement or an expression, puts a case's body on the
line after its pattern, never after the colon.

**Why:** every `switch` has one shape. A body that grows by a statement or a
comment changes nothing else.

```swift
// Example
case "--base":
    options.base = value(argument)

// Counter-example: `parse(_:)` in `main.swift`, before
case "--base": o.base = value(arg)
```

**Check:** `conventions`: `CaseBody`.

### A case's comment follows its pattern

A comment about a case goes on the line after the case's pattern, inside its
body, never on the line above the `case` or after its body on the same line.

**Why:** the comment is read with the case it explains, after its pattern, as a
body's first line is. Above the `case`, it reads as the end of the case before;
and when cases are reordered, a comment inside its case moves with it.

```swift
// Example: `AffectedTestsPlugin.performCommand(context:arguments:)`
case 3:
    // `--format regex` found nothing to run.
    throw ExitCode(3)

// Counter-example: the same case, before
case 3: throw ExitCode(3)   // --format regex: nothing to run
```

**Check:** `conventions`: `CaseComment`.

## Operators

### An operator is spaced by its operands

A binary operator has a space on each side, and the ternary `? :` is spaced the
same way. A unary operator is written against its operand.

**Why:** spacing shows how an expression groups. A binary operator joins two
operands, so it stands between them; a unary operator belongs to its one
operand.

```swift
// Example
let hidden = self.ignoredFiles.count - 10
guard !names.isEmpty else {

// Counter-example
let hidden = self.ignoredFiles.count-10
```

**Check:** `conventions`: `OperatorSpacing`.

### A range is written tight, and an expression operand is parenthesized

A range is `a..<b` or `a...b`, with no space around the operator. An operand of
a range that is itself an expression is parenthesized, as `i..<(i + count)`.

**Why:** a range is one value, and written tight it reads as one. A tight range
beside a spaced operator suggests the wrong grouping: `i..<i + count` reads as
`(i..<i) + count`.

```swift
// Example: `skip(_:)` in `TokenScanner.stripCommentsAndStrings(_:)`
let blanks = s[i..<end].map(blanked)

// Counter-example
let blanks = s[i ..< i + count].map(blanked)
```

**Check:** `conventions`: `TightRange` and `RangeOperand`.

## Expressions

### One step per expression

A compound expression is split into named steps. Mapping or filtering a
collection is a loop's rule, and may chain.

**Why:** each step gets a name a reader can check on its own and a debugger can
stop on.

```swift
// Example: `Paths.isInside(_:_:)`
let prefix = directory.hasSuffix("/") ? directory : directory + "/"
return path == directory || path.hasPrefix(prefix)

// Counter-example: the same method, before
path == directory || path.hasPrefix(directory.hasSuffix("/") ? directory : directory + "/")
```

### A conversion is bound on a line of its own

A conversion such as `Int128(span)` is bound to a name before the expression
that uses it. A line whose whole job is converting and combining, as
`let total = Int128(units) * Int128(span)`, is one step.

**Why:** binding the conversion gives the converted value a name, so the
formula reads as the formula and not as type conversions.

```swift
// Example
let previous = Int128(self.previous)
let span = Int128(self.span)
return previous * left <= room * span

// Counter-example
return Int128(self.previous) * left <= room * Int128(self.span)
```

Today the code here has no numeric conversions inside a formula.

### A long ternary is an `if … else` expression over several lines

A short ternary stays on one line. One with a long arm is an `if … else`
expression, with `if` and `else` on lines of their own.

**Why:** dividing a complex choice over several lines, with `if` and `else`
each on a line of its own, makes it readable; a short choice reads at a glance
as a ternary and needs no more.

```swift
// Example: `AffectedTestsPlugin.ExitCode.description`
if self.status == 3 {
    "no affected tests"
} else {
    "affected-tests failed with exit code \(self.status)"
}

// Example: a short ternary, which stays
let separator = base.hasSuffix("/") ? "" : "/"

// Counter-example: the same description, before
var description: String { status == 3 ? "no affected tests" : "affected-tests failed with exit code \(status)" }
```

**Check:** `conventions`: `MultiLineTernary` finds a ternary over several lines.
Which arms of a ternary on one line are long is kept by reading.

## Optionals and errors

### Force unwrapping is allowed only very seldom

Don't force unwrap: no `!` after an optional, no `as!`, no `try!` and no
implicitly unwrapped optional (`T!`). A method that throws throws instead, a
method that returns an optional returns `nil`, and otherwise a `guard let`
names the case where the value is missing. Where a value can truly never be
missing and handling it would cost more than it gives, a force unwrap is the
exception: a `//` comment at that place says why it can't fail, and this rule
lists it. Today there are none. In a test, `try #require(…)` unwraps.

**Why:** in the Maintainer's words, from the review of pull request #1:
"remove force unwrap. method throws!" A force unwrap that fails stops the
process with no message the caller can act on, where a thrown error reaches the
caller, and from `main.swift` the user, with what went wrong.

```swift
// Example: `Selection.json()`, which encodes its JSON directly and has
// nothing to cast
let data = try encoder.encode(JSONDocument(selection: self))
return String(decoding: data, as: UTF8.self)

// Counter-example: the same method, before
var object = try JSONSerialization.jsonObject(with: encoded) as! [String: Any]

// Example: `TokenScanner.stripCommentsAndStrings(_:)`
while i < s.count, let context = stack.last {

// Counter-example: the same loop, before
while i < s.count {
    switch stack.last! {
```

**Check:** `conventions`: `ForceUnwrap`. The exception's comment is an
allowance, as [The rules are guidelines](#code-conventions) says.

## Loops

### A value-building loop is `map`, `flatMap` or `reduce(into:)`

`compactMap` and `filter` count too. A loop that returns early, accumulates more
than one thing across its iterations, or mutates storage in place stays a loop.

**Why:** the result is then a constant, and the call names what the loop does.
A loop that builds a value in a `var` makes the reader trace every iteration to
learn what comes out.

```swift
// Example: `Selection.filterRegex`
let alternatives = self.testTargets.flatMap(\.filterAlternatives)
return alternatives.joined(separator: "|")

// Counter-example: the same property, before
var alternatives: [String] = []
for t in testTargets {
    if t.all {
        alternatives.append("^\(module)\\.")
        continue
    }
    // …
}
```

### A loop's body stays shallow

**Why:** a loop's body is read once per iteration, so every level of nesting
inside it costs the reader on every pass. A condition a case needs goes in its
pattern, and a step goes in a named function.

```swift
// Example: `TokenScanner.stripCommentsAndStrings(_:)`
while i < s.count, let context = stack.last {
    switch context {
    case .code(let parens):
        stepInCode(interpolationParens: parens)
    case .string(let hashes, let multiline):
        stepInString(hashes: hashes, multiline: multiline)
    }
}
```

The counter-example is the same loop before: one `switch` whose cases held
`if`s, `while`s and a `repeat` up to four levels deep.

## Concurrency

### Every target is checked completely, with Approachable Concurrency

Every target but the plugin builds in the Swift 6 language mode, which the
tools version 6.2 turns on, with complete concurrency checking, and with the
two upcoming features of Approachable Concurrency that the language mode leaves
off:

- `NonisolatedNonsendingByDefault` (SE-0461): a `nonisolated` async function
  runs on its caller's actor instead of leaving it, so calling one doesn't
  send its arguments to another domain.
- `InferIsolatedConformances` (SE-0470): a conformance of an isolated type is
  isolated with it.

`Package.swift` turns them on in one loop over the targets, so a new target has
them too. The plugin is left out: SwiftPM builds it with settings of its own.
Nothing is isolated to the main actor by default (`defaultIsolation`): this is
a library and a command-line tool, with no UI whose state lives there.

**Why:** in the Maintainer's words, for items 2 and 12: "we need to enable
strict concurrency on our packages, and if possible, use Approachable
Structured Concurrency." The compiler then finds a data race before it
happens, and async code behaves as it reads: it stays where its caller is
unless it says otherwise.

```swift
// Example: `Package.swift`
for target in package.targets where target.type != .plugin {
    target.swiftSettings = [
        .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
        .enableUpcomingFeature("InferIsolatedConformances"),
    ]
}

// Counter-example: a setting on one target only, which the next one misses
.target(
    name: "AffectedTestsCore",
    swiftSettings: [.enableUpcomingFeature("NonisolatedNonsendingByDefault")]
),
```

**Check:** `head -1 Package.swift` says `swift-tools-version:6.2` or later, and
`grep -n swiftSettings Package.swift` finds the loop only.

### A public type that holds values states `Sendable`

Every public struct, and every public enum with cases, states its `Sendable`
conformance, and a public closure it holds is `@Sendable`. An `Error` is
`Sendable` already, and an enum without cases, such as `Git`, is a namespace
that holds nothing.

**Why:** Swift infers `Sendable` for an internal struct, but never for a public
one: a caller in another module can't share the type between tasks unless it
says so. Stating it also makes the compiler check that every value it holds is
`Sendable`, so a property that isn't fails where it is added, not in a caller.

```swift
// Example: `Selector`
public struct Selector: Sendable {
    // …
    public let readFile: @Sendable (String) -> SourceFacts?
}

// Counter-example: the same type, before
public struct Selector {
    // …
    public let readFile: (String) -> SourceFacts?
}
```

**Check:** `conventions`: `PublicSendable`, which knows the protocols the
checked files declare, and which of them inherit `Sendable`.

### Concurrency is structured, and safety is never asserted

Work that runs at the same time is structured: `async`/`await`, `async let`
and task groups, whose child tasks end before their scope does. No unstructured
`Task { }` or `Task.detached`, and no `DispatchQueue`. Nothing tells the
compiler that code is safe where it can't see it: no `@unchecked Sendable`, no
`nonisolated(unsafe)` and no `@preconcurrency import`. Where one can't be
avoided, it is an exception, with a `//` comment at that place saying why, and
the Maintainer agrees to it first. Today there are none, and nothing runs at
the same time.

**Why:** a structured task can't outlive the code that started it, so its
errors and its cancellation reach that code, and a test that awaits it has
waited for all of it. An assertion of safety turns off the check that the
language mode turns on, for every caller, and is wrong silently when the code
under it changes.

```swift
// Example: a sketch, two independent steps at the same time
async let changed = changedFiles(since: base)
async let model = packageModel()
let selection = try await selector(for: model).select(changedFiles: changed)

// Counter-example: the same steps, unstructured
var changed: [String] = []
Task.detached { changed = try await changedFiles(since: base) }
```

**Check:** `conventions`: `StructuredConcurrency`. An exception's comment is an
allowance.

## Tests

Coverage rules are to follow; until then, this one.

### Every public initializer, method and computed property has a test that calls it

A test calls each public initializer, method and computed property directly,
not only through other code. A stored property is covered by the tests that
read it. Internal code may be tested too, through `@testable import`, as
`PathsTests` tests `Paths`; it doesn't become public for that.

**Why:** in the Maintainer's words, from the review of pull request #1:
"Check if there's test that involves the `normalize`. If not … add tests."
Code that a test reaches only through other code is tested only for the inputs
that code happens to pass: `Paths.normalize(_:)` was called by every selector
test, but none of them gave it a symlink.

```swift
// Example: `ProjectUnitTests`
@Test func targetNamedFindsATargetByItsName() {
    let target = Project.Target(name: "Core", /* … */)
    let unit = Project.Unit(directory: "/pkg", targets: [target])
    #expect(unit.target(named: "Core") == target)
    #expect(unit.target(named: "Missing") == nil)
}
```

**Check:** no command lists what a test calls directly, so this is kept by
reading.

## Left out

One of the original's rules has nothing to hold here, and is left out until
it does: on a hot path, an array of existentials is walked by its indices.
Nothing here walks an array of existentials per decision, and the rule rests
on the original's measurements.
