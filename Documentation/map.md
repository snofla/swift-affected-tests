# The map: `.affected-tests.json`

`affected-tests --help map` prints this: what `.affected-tests.json` declares: the tests a path affects, the XCTest test cases the files don't show, and the tagged tests that always run. Through the plugin, `swift package affected-tests --help map` prints the same. A test keeps this copy equal to what the tool prints.

```text
THE MAP: .affected-tests.json

A package declares in .affected-tests.json, at its root, what its targets don't show: which
tests a path affects, which paths affect no tests, which classes are XCTest test cases, and
which tagged tests always run. The tool and the plugin read it by themselves.

{
  "alwaysRunTags": ["smoke"],
  "entries": [
    { "paths": ["../golden/**/*.stdout"], "testFiles": ["Tests/KitTests/OutputTests.swift"] },
    { "paths": ["../golden/hard"], "tests": ["KitTests.OutputTests/hardCase()"] },
    { "paths": ["Sources/analyze", "../samples"], "testTargets": ["Analyze*Tests"] }
  ],
  "neverSkipTags": ["readsFiles"],
  "unaffectedPaths": ["*.md", "../.github"],
  "xcTestCases": ["BaseTestCase", "*Tests"]
}

Every key may be left out. Any other key is an error, so that a misspelt one can't leave the
map empty unnoticed; so is a file that isn't JSON, and every error below. An error exits 1.

A change to .affected-tests.json itself runs every test, as one to Package.swift does, and so
does deleting it: the map decides what a change selects, so a change that narrows it would
otherwise run nothing.

ENTRIES
  A change to one of an entry's paths runs the tests it names, besides what the changed file's
  own target selects. An entry needs paths, and testTargets, testFiles or tests, or more than
  one.

  paths         Paths relative to the package root, written as in .gitignore: * matches
                within one name, ? one character, ** any number of names. A path matches what
                it names and everything inside it. It may leave the package with .., but never
                the git repository that holds the package, or the package when it is in
                none: the part before the first wildcard is resolved, symlinks included, and
                must stay inside. . and .. after a wildcard are refused, since where they lead
                isn't known.
  testTargets   Names of test targets, with * and ?: "*IntegrationTests". "*" runs every test
                target.
  testFiles     Paths relative to the package root, inside the package, that match Swift files
                of test targets: "Tests/KitTests/Output*Tests.swift", or "Tests/KitTests" for
                all of them. A test file runs its suites and free tests, also when it declares
                a helper; tests in other files that reach the paths through that helper need
                an entry of their own. A file of helpers alone runs its whole target.
  tests         Suites and tests, named as swift test list names them, after their test
                target's module: "KitTests.OutputTests" for a suite, "KitTests.OutputTests/Inner"
                for one nested in it, "KitTests.OutputTests/hardCase()" for a test in a suite,
                with its argument labels, as in "sized(value:)", "KitTests.freeCheck()" for a
                free test, and "KitTests.LegacyTests/testHard" for an XCTest method. A raw
                identifier keeps its backticks, as in "KitTests.`Output checks`/`hard case`()",
                and a name that needs none loses them. A name takes no wildcards, and runs just
                what it names.

  A name in testTargets or testFiles that matches nothing is an error, so that a typo can't
  select nothing, and so is one in tests that its target's files don't declare: the tool reads
  them on every run when the map names a test. A mapped file outside every target isn't
  unowned: it runs the tests its entries name, not every test.

  A path that matches nothing isn't an error, since a change may delete the last file it
  matched; --explain and --format json report it, in a git repository, when it matches no file
  that git tracks and no changed file, since its entry then never applies:

  Warning: in .affected-tests.json, the path "../dta/**" matches no file

  A test file that uses #filePath or #file, as a test that reads a file beside it does, and
  that no entry names, by its testFiles or by its target in testTargets, is reported by the
  same outputs, since a change to what it reads that way selects nothing:

  Warning: Tests/KitTests/GoldenTests.swift uses #filePath, and no entry of
  .affected-tests.json names it, so a change to a file it reads that way doesn't select it

  So is one that reaches a macro through a helper of another file, such as an enum of a support
  target that its test target depends on. A top-level declaration that holds #filePath or #file
  marks its name, and so does one that uses a marked name; a test file that uses a marked name
  is reported with the files that hold the macros:

  Warning: Tests/KitTests/HelperTests.swift uses #filePath through Tests/Support/Files.swift,
  and no entry of .affected-tests.json names it, so a change to a file it reads that way
  doesn't select it

  Names are matched alone, so a name that two declarations share may report a file too many.

  Name it in an entry with the paths it reads. One that is a parameter's default value, as in
  file: StaticString = #filePath, or an argument labelled file or filePath, passes a source
  location on and isn't reported; URL(filePath: #filePath) makes a URL to read beside the file,
  and is. A test that reads a file by a path relative to the package's folder, where swift test
  runs it, uses neither macro and isn't seen: run every test with the data files taken away after
  the build to find such tests.

UNAFFECTEDPATHS
  Paths, written as an entry's paths are, of files that no target owns and that affect no
  tests, such as a README or a CI configuration. Any other changed file inside the package
  that no target owns runs every test, since a test may read it, and one outside the package
  is warned of; a change to one of these is left out without a word. With --ignore-unowned,
  the files inside the package are warned of too, as before 0.4.0. A file that a target owns,
  or that an entry maps, counts as such, whatever unaffectedPaths says. Its paths are
  reported as an entry's are when they match no file.

XCTESTCASES
  Names of classes, with * and ?, that are XCTest test cases although the files don't show
  it: a base class that another file declares, or the class that an extension in a file of
  its own extends. affected-tests --help cases says when that is needed.

  A class is a test case when it inherits XCTestCase, a test case of its own file, or a class
  named here, or when a name here matches the class's own name; a class that inherits nothing
  never is. An extension is one when it extends a test case of its own file, or a type whose
  name a name here matches. Only a test case's test…() methods are tests: no parameters,
  neither static nor class.

  "BaseTestCase"   Every class that inherits BaseTestCase is a test case. An extension of one
                   in a file of its own isn't: that file doesn't show what the class inherits.
  "*Tests"         Every class whose name ends in Tests, and that inherits something, is one,
                   and so is every extension of a type whose name ends in Tests.

  A name is the last part of a qualified one: BaseTestCase for Kit.BaseTestCase. It holds
  letters, digits, _, * and ?; anything else is an error. --explain and --format json report
  each name that matches no class, superclass or extension of the test targets, since it
  narrows nothing.

ALWAYSRUNTAGS AND NEVERSKIPTAGS
  Swift Testing tags, written as .tags(...) writes them without the leading dot: "smoke" for
  .tags(.smoke) and .tags(Tag.smoke), "Area.parsing" for a tag declared in a type nested in
  Tag. A tag marks the @Test or the @Suite whose .tags(...) names it, and a suite's tags take
  in every suite and test in it.

  alwaysRunTags    The tests they mark join every selection that runs something, as smoke
                   tests may. A change that selects nothing still runs nothing.
  neverSkipTags    The tests they mark run whatever the selection, also when nothing else is
                   selected, as tests that depend on what the tool can't see may: files
                   they read from disk, or a service.

  Both scanners read the tags. The tool reads every test file on each run when the map
  names a tag that applies; when every test runs, the tags add nothing. A tag passed as a
  variable, as in .tags(chosen), isn't seen. --explain gives the tag as the reason:

  KitTests.SmokeTests: tagged .smoke, which alwaysRunTags in .affected-tests.json names

  A name holds letters, digits and _, in parts joined by dots; anything else is an error.
  --explain, --format json and --check report each tag that marks no suite or test, since
  it adds nothing, and --check fails on it:

  Warning: in .affected-tests.json's alwaysRunTags and neverSkipTags, "smok" marks no
  suite or test in the test targets

With --explain, each reason that the map gives names the pattern that matched:

  Tests/KitTests/OutputTests.swift: ../golden/cases/hard.stdout changed, which
  .affected-tests.json maps with "../golden/**/*.stdout" to it
```
