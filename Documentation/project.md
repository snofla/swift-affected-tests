# The project model

How test selection sees the code it selects tests for: a project made of
units, each with its own targets. This is for a reader of the source, and for
a Swift program that uses `AffectedTestsCore` itself. The file that `--model`
reads holds the same model, as [model.md](model.md) shows.

The types are in the namespace `Project`, an enum without cases, in
`Sources/AffectedTestsCore/Project.swift` and
`Sources/AffectedTestsCore/SwiftPackageReader.swift`. They came with row 88,
which follows a change into the packages that a package depends on by path.

## What a unit is

A **unit** is a part of a project that has a description of its own. It is the
smallest thing that the selection asks "which of your files describe you, and
which did your build write?". A Swift package is one: its `Package.swift`
describes it, `.build/` holds what its build wrote, and its targets are what
it builds.

A unit has four things:

- **a folder**, which holds its description and, usually, its files;
- **a description**, the files that define its targets, its manifest:
  `Package.swift` for a package. A change there can change any of its targets,
  so it runs every test;
- **build output**, the files that its build writes, which never count as a
  change;
- **targets**, the modules it builds, each with its files and the targets it
  depends on, in its own unit or in another.

**The description** is the file or files that say what a unit's targets are,
which files each target has, and what each depends on. Everything else the
model knows about the unit is read from them. SwiftPM calls them the manifest:
`Package.swift` imports `PackageDescription`, and `swift package describe`
reads it. The model says description rather than manifest because the word has
to fit every kind of unit, and Xcode doesn't call its project file a manifest.
For each kind:

| Kind | Its description | `Project.Unit.isDescription(_:)` |
|---|---|---|
| `package` | `Package.swift`, and a versioned manifest beside it such as `Package@swift-6.0.swift` | true for those files in the unit's folder, not in a subfolder |
| Xcode project (row 87, not yet) | `project.pbxproj`, and probably its schemes and test plans, which decide which tests run | |

`Package.resolved` is not a package's description: it pins the versions of the
packages fetched from a URL, and doesn't define a target. A change to the
root's selects the targets that its moved pins reach, through the products of
other packages that each target uses, which the model holds (row 33), as
[selection.md](selection.md#a-changed-packageresolved) says. A local
package's `Package.resolved` isn't used when the root is built.

So a unit sits between the other two levels:

```text
Project.Model    one selection: which tests to run for a change
  └── Unit       one description: a package, later an Xcode project (row 87)
        └── Target   one module: its files and what it depends on
```

- **A target belongs to one unit**, and depends on targets of any unit. Those
  dependencies are what joins the units into one graph, which a change is
  followed through.
- **A project has one root unit**, whose tests are selected and run, and the
  units the root depends on. The project is the root's view: read from B, the
  same folders give a project whose root is B, with only C as a unit.
- **A unit doesn't contain units.** Two units' folders can nest, as
  `Vendor/D` sits inside `A` below, but each file belongs to the deepest unit
  whose folder holds it, and the units stay side by side in the model.
- **What a kind of unit means for its files is the unit's business**, not the
  selector's. The selector asks each unit `isDescription(_:)` and
  `isBuildOutput(_:)`, so a new kind of unit brings its own answers, and the
  selection doesn't change.

**A unit is not a product.** A SwiftPM product is a named set of targets that
a package exports, as a library or an executable, for other packages to depend
on. A package may declare several products, or none, and a product is no
separate build: it names targets that are built anyway. A unit is the scope of
one description: its folder, its `Package.swift`, its build output, and all its
targets, including the ones that no product exports, such as internal targets
and tests. It can be handed to a build tool, as `swift build` in its folder,
but what is built are its targets, and products only expose them. Xcode is the
same: a project is no product, each of its targets makes one, such as an `.app`
or a `.framework`.

The selection works with targets, not products. A test imports a module, and a
module is a target, so a product is too coarse for the imports. And a change in
a target that no product exports must still be followed to the tests. So when a
target depends on another package's product, the reader puts the product's
targets in its place, and from then on the model holds only targets, grouped
into units.

## How it relates to other project models

Other build systems split a project in a similar way. The unit is the level
that has its own description file, and the model is the set of units one
build sees:

| | `Project.Model` | `Project.Unit` | `Project.Target` |
|---|---|---|---|
| **SwiftPM** | the root package and its package graph | a package: `Package.swift` | a target |
| **Xcode** (row 87, not yet) | a workspace, or a project alone | a project: `project.pbxproj`, and a package the workspace holds | a target |
| **Cargo** | a workspace | a package: `Cargo.toml` | a crate target: lib, bin, test |
| **Gradle** | a build | a project: `build.gradle` | a source set |
| **Bazel** | a repository | a package: a folder with a `BUILD` or `BUILD.bazel` file, without the subfolders that have their own | a rule, such as `//app/core:lib` |
| **CMake** | a build tree | a source directory added with `add_subdirectory()`: its `CMakeLists.txt` | `add_library()`, `add_executable()` |
| **Make** | the top-level make | a directory with its own `Makefile`, in a recursive make | a rule's target |

The comparison is a guide, not a promise. Only SwiftPM is read today.

- **SwiftPM's products are not in the model's dependencies.** A product is a
  name that other packages depend on, and it stands for some of its package's
  targets. The readers resolve it to those targets, so a dependency always
  names a target. Each unit keeps its products beside its targets all the
  same, as names of targets, so that the selection can list the root's
  products that a change reaches, for a runner that builds what links them
  (row 98).
- **SwiftPM's package graph also holds packages fetched from a URL.** They are
  not units. Their files are not in the checkout, so no change can be in them;
  a change of version shows in `Package.resolved`. A target holds the products
  it uses of them, and the plugin gives each one's package and the packages
  that depends on, which a changed pin reaches.
- **An Xcode workspace** would be the closest thing to a whole
  `Project.Model`: it holds projects, and packages by path, side by side. A
  project's schemes and test plans would be part of its description, since they
  decide which tests run.
- **A Bazel package is the closest match to a unit.** A file belongs to the
  package of the nearest folder above it with a `BUILD` file, as a file here
  belongs to the deepest unit whose folder holds it, and a package inside
  another's folder is not part of it. A label names both levels: `//app/core`
  is the package, `:lib` the target. External repositories are like the
  packages SwiftPM fetches from a URL.
- **A CMake source directory is close, with looser bounds.** A target defined
  in one `CMakeLists.txt` can be used across the whole build, as targets here
  depend on targets of any unit. But a target may list sources in another
  directory, so which directory owns a file is less clear than in Bazel or
  SwiftPM. The build output is in a build tree of its own, outside the source.
- **Make barely has units.** A `Makefile` describes rules for files, not
  modules; only a recursive make, with a `Makefile` in each directory, has
  something like units. A change to a `Makefile` remakes its targets only when
  a rule lists the `Makefile` as a prerequisite, which many projects add by
  hand.
- **A description is data in Bazel, and a program in SwiftPM.** Bazel can
  evaluate a `BUILD` file before and after a change and see which targets it
  changed; tools such as bazel-diff and target-determinator choose affected
  tests that way. `Package.swift` is Swift code, and what a change to it does
  shows only by running both versions, so here a change to a description runs
  every test.
- **Bazel and Buck** already answer which tests a change affects, with a query
  over their own graph, so they are not a kind of unit here.

## The types

```text
Project.Model                the units of a project
├── root: Project.Unit       the unit whose tests are selected
├── units: [Project.Unit]    the units it depends on, directly or not, each once
└── pluginsUnlisted          true when it lists no plugin target, and no use of one

Project.Unit                 a part with its own description and its own targets
├── kind: Unit.Kind          what describes it: so far only .package
├── name                     its name; its folder's when not given
├── directory                the folder that holds its description
├── targets: [Project.Target]
└── products: [Unit.Product] its products, each a name and its targets' names

Project.Target               a module, its files, and what it depends on
├── name, moduleName         as Package.swift writes it; as an import spells it
├── kind: Target.Kind        library, executable, test, macro, plugin, snippet or other
├── directory, sources       absolute paths
├── dependencies             names of the targets it depends on, in any unit
├── isInDynamicLibrary       true when a dynamic library product holds it
└── packageProducts          the products it uses of other packages, with theirs

Project.Reader               reads a project from its root's folder
└── Project.SwiftPackageReader   the reader for a Swift package

Project.Ambiguity            a dependency whose target can't be told for sure
├── target                   the target whose dependency is ambiguous
├── candidates               the targets it may depend on
└── reason                   why, as the warning says it

Project.ModelFileError       a file that --model names holds no project
```

**`Project.Model`** is a root and the units it depends on. Only the root's
tests are selected. The other units' targets join the graph that a change is
followed through, and their tests are not run: a build of the root doesn't
build them. `target(named:)` and `allTargets` look across every unit, the
root's targets first. `unit(containing:)` gives the unit other than the root
whose folder holds a file, the deepest one when one unit's folder is inside
another's, as `Vendor/D` is inside `A` in the example below.

**`Project.Unit`** knows what its kind means for its files:

| Asked | `.package` answers |
|---|---|
| `isDescription(_:)`: does this file describe the unit, so that its change can change any target? | `Package.swift`, or a versioned manifest such as `Package@swift-6.0.swift`, in the unit's folder |
| `isBuildOutput(_:)`: did a build of the unit write this file? | anything in its `.build/` or `.swiftpm/` |
| `contains(_:)`: is the file in the unit's folder? | the same for every kind |

A unit other than the root has no test targets: SwiftPM lists none for a
dependency, and the reader leaves them out.

**`Project.Target`** is a target as the selection needs it. Its
`dependencies` are target names: those in its own unit, and, for a product it
uses from another unit, the product's targets. Names are enough to tell targets
apart, since SwiftPM requires a target's name to be unique among all the
packages of a build. `runsOnItsOwn` is true for an executable target or one in
a dynamic library: a test can run such code without importing it (row 54).

**`Project.Reader`** is a protocol with one method, `project(at:)`, which
reads the project whose root is in a folder. There is a reader for each kind
of root.

## Where a project comes from

There are three ways, and all three give the same project for the same
package, but for its build-tool plugins, which only the reader lists by
default.

1. **`Project.SwiftPackageReader`**, which the command uses by default. It runs
   `swift package describe --type json` in the root's folder, then in the
   folder of each package that the output lists as a `fileSystem` dependency,
   breadth first, and each folder once. `describe` reads only the manifest:
   offline, with no side effects, in about 0.3 s per package. It names a
   product dependency only by the product's name, so the reader looks the name
   up among the local packages' products, and a target depends on the
   product's targets. A package fetched from a URL is not described, and its
   products name no targets, as before row 88.
2. **The plugin**, which builds the project from SwiftPM's own context.
   `context.package.dependencies` lists the local packages, transitively, with
   their targets and files. It writes the project to a file and passes it to the
   tool with `--model`. The context shows no plugin target, and no target's use
   of a plugin, so the project says `pluginsUnlisted`; with `--read-manifests`,
   the reader adds them from `swift package dump-package`, as
   [selection.md](selection.md#a-build-tool-plugin) says (row 32).
3. **`--model <file>`**, which reads the file, in the format that the plugin
   writes, or as `describe`'s output for a package alone. The file's format is
   in [model.md](model.md), and `Project.Model` is `Codable` in that format.

## How the selector uses it

`Selector(project:options:scanner:readFile:)` takes a `Project.Model`. For each
changed file, in this order:

1. **Build output** of any unit is left out.
2. **A file that runs everything** does so. That is the root's description,
   the map `.affected-tests.json`, and the description of any other unit,
   named by its path from the root, such as
   `Run all tests: ../B/Package.swift changed.` The root's `Package.resolved`
   selects what its moved pins reach, and runs everything when that can't be
   told.
3. **The owning target** is looked up in every unit: the target that lists the
   file as a source, or else the one with the deepest folder that holds it.
4. **A file that no target owns** goes to the tests that the map maps it to,
   when the map names it, or is left out when the map's `unaffectedPaths` names
   it. Otherwise:
   - in the root's own folder, outside every other unit's, it runs everything,
     unless `--ignore-unowned` is given, since a test may read it;
   - in another unit's folder, it is ignored, with a warning: no test of the
     root can see it. That includes the other unit's own tests and README.

The changed source targets, and every target that depends on them, through any
unit, are the affected targets. The root's tests that import an affected module
are selected, as for a package alone.

**Where the graph can't be read for sure, every test of that subgraph runs.**
The model's `allAmbiguities` lists each dependency whose target can't be told:
one on a product name that two local packages have, which the reader finds, and
one on a target name that two units have, as module aliases allow. The graph
follows every candidate. When a change reaches a candidate, the ambiguous
subgraph is the ambiguous target and every target that depends on it, directly
or not, and every test target that depends on the subgraph runs whole, with the
reason, and the command warns of each ambiguity on every run. The Maintainer
prefers that to a guess, and a warning to a silent full run.

## An example

```text
app/Packages/
├── A/              the root: ACore, ACoreTests, AOther, AOtherTests
│   └── Vendor/D/   a local package inside A's folder: DLib
├── B/              BLib, which uses C's product
└── C/              CLib
```

A depends on `../B` and `Vendor/D`, and B depends on `../C`. Read from A, the
project's root is A, and its units are B, D and C, without their tests. Run on
Linux with Swift 6.2, through the tool and through the plugin:

| Changed | Selected |
|---|---|
| `../C/Sources/CLib/C.swift` | `ACoreTests`, since `CLib` changed, and `BLib` and `ACore` depend on it |
| `Vendor/D/Sources/DLib/D.swift` | `AOtherTests` alone |
| `../B/Package.swift` | every test: `../B/Package.swift changed.` |
| `../B/Tests/BTests/BTests.swift` | no test, and the file is ignored: `Ignored (no target)` |

## From Swift

```swift
import AffectedTestsCore

let project = try Project.SwiftPackageReader().project(at: "/repo/app/Packages/A")
let selector = Selector(project: project)
let selection = selector.select(changedFiles: ["/repo/app/Packages/C/Sources/CLib/C.swift"])
```

A project can also be made by hand, as the tests do:

```swift
let core = Project.Target(
    name: "Core",
    moduleName: "Core",
    kind: .library,
    directory: "/pkg/Sources/Core",
    sources: ["/pkg/Sources/Core/Core.swift"],
    dependencies: []
)
let project = Project.Model(root: Project.Unit(directory: "/pkg", targets: [core]))
```

`Selector` uses `TokenScanner` unless the `scanner:` argument names another,
such as `SyntaxScanner` from `AffectedTestsSyntax`. On macOS, Foundation also
has a type named `Selector`, from Objective-C. In a file that imports
Foundation, name the type in full in a type position:
`AffectedTestsCore.Selector`.

## A new kind of unit

Row 87 would add an Xcode project's own test targets. In the model that is:

- a case of `Project.Unit.Kind`, with its answers to `isDescription(_:)` (for
  an Xcode project, `project.pbxproj`, its schemes and test plans) and to
  `isBuildOutput(_:)`;
- a reader, such as a `Project.XcodeProjectReader`, for a root of that kind;
- for a root of that kind, an output for the runner that runs its tests, such
  as `xcodebuild -only-testing:`.

The selection between the files and the tests stays as it is: it asks each
unit, and never names a kind's files itself.

## What it assumes

- **A target's name tells the target.** SwiftPM requires target names to be
  unique, but a module alias lets two packages have targets of the same name.
  The model then has an ambiguity, as above; module aliases themselves were not
  tried.
- **A product name that two local packages both have** is an ambiguity when
  `SwiftPackageReader` reads the project: `describe` gives a product dependency
  by its name alone. The plugin knows the package.
  [KNOWN-ISSUES.md](../KNOWN-ISSUES.md#a-product-name-in-two-local-packages)
  shows the case.
- **A local package's file that no target owns is ignored, with a warning.** It
  does not run every test, as a file of the root's does.
