# Cases the files don't settle

`affected-tests --help cases` prints this: the cases where the tool runs more tests than it needs, and how to resolve each. Through the plugin, `swift package affected-tests --help cases` prints the same. A test keeps this copy equal to what the tool prints.

```text
CASES THE FILES DON'T SETTLE

The tool reads each Swift file on its own, with no types resolved. Where a file says too little,
it selects more, never less: the case is safe, but runs more tests than it needs. Each case says
what --explain shows, why, how to resolve it, and how to check that it is resolved.

To check, give the tool the file that changed, as git names it, and read what it selects:

  echo Tests/KitTests/OutputTests.swift | affected-tests --changed-files - --format explain

A BASE CLASS IN ANOTHER FILE
  Shows     Tests/KitTests/OutputTests.swift: helper file changed; its test…() methods in
            OutputTests run as tests only if .affected-tests.json's xcTestCases names
            OutputTests or its superclass, BaseTestCase
  Why       class OutputTests: BaseTestCase is a test case if BaseTestCase inherits XCTestCase,
            which another file declares, or a plain class whose methods are named test…. The
            file is taken for a helper's, and its whole target runs.
  Resolve   Name the base class in .affected-tests.json: "xcTestCases": ["BaseTestCase"]. Or
            name the test cases, which also covers their extensions in files of their own:
            "xcTestCases": ["*Tests"].
  Check     A change to the file selects OutputTests, and a change to a module it imports
            selects it with the module's other importers.

AN EXTENSION IN A FILE OF ITS OWN
  Shows     Tests/KitTests/OutputTests+Errors.swift: helper file changed; its test…() methods
            in OutputTests run as tests only if .affected-tests.json's xcTestCases names
            OutputTests
  Why       extension OutputTests { func testError() {} } adds tests only if OutputTests is a
            test case, which another file declares.
  Resolve   Name the class in xcTestCases, or a pattern that matches it: "*Tests". Naming its
            base class isn't enough, since the extension's file doesn't show it.
  Check     A change to the file selects OutputTests.

A HELPER THAT CODE USES WITHOUT ITS NAME
  Shows     Tests/KitTests/Fixtures.swift: helper file changed; it declares the operator ==,
            which code can use without naming it; running the whole target
  Why       A change to a file of helpers, or to a test file that declares a helper, runs its
            own tests and those of the test files of its target that use what it declares, by
            name, directly or through other files' declarations. An operator, a precedence
            group, a subscript, callAsFunction or an override is used without its name, and so
            is a conformance it declares for a type of another file, and a member of an
            extension of a type that a file of the target gives a conformance, since it may
            meet one of its requirements. The reason names the declaration, and the file that
            holds it when the helper reaches it.
  Resolve   Move the declaration to a file of its own: a change to that file still runs the
            whole target, but a change to the other helpers then selects only their users.
  Check     A change to the helper file selects the suites that use it.

A FUNCTION NAMED test… THAT ISN'T A TEST
  Shows     …: helper file changed
  Why       XCTest runs a test case's test…() methods by their names, so a test…() method in a
            class that inherits something, or in an extension, may be a test. Swift Testing's
            tests are marked @Test, whatever their names; a free func testParse() without
            @Test is a helper.
  Resolve   Mark Swift Testing's tests @Test. Name XCTest's test cases in xcTestCases.
  Check     A change to the file selects its suites.

A TEST THAT RUNS A PROGRAM OF THE PACKAGE
  Shows     Nothing: a change to the program selects no test that runs it.
  Why       A test that runs an executable, or loads a dynamic library from the build folder,
            imports neither.
  Resolve   Declare the target a dependency of the test target, which SwiftPM accepts and
            which also builds it before the tests:
            .testTarget(name: "ToolTests", dependencies: ["tool"]). A change that affects it
            then runs the whole test target. Or map the program's sources in an entry of
            .affected-tests.json.
  Check     A change to the program's sources selects ToolTests.

A FILE THAT NO TARGET OWNS
  Shows     Inside the package, every test runs: README.md belongs to no target
            (unaffectedPaths in .affected-tests.json leaves it out). Outside it, or with
            --ignore-unowned: warning: 1 changed file belongs to no target and was ignored:
            ../golden/hard.stdout
  Why       Expected output, samples, scripts and documents belong to no target, so no
            import reaches them, and a test may read them.
  Resolve   Map them to the tests that read them in an entry of .affected-tests.json:
            { "paths": ["../golden/**"], "testFiles": ["Tests/KitTests/OutputTests.swift"] }.
            When the file affects no tests, as a README doesn't, name it in
            "unaffectedPaths" instead: { "unaffectedPaths": ["*.md", ".github"] }.
  Check     A change to the file selects the tests the entry names, or none for one that
            unaffectedPaths names.

A TEST THAT READS A FILE BESIDE IT
  Shows     Warning: Tests/KitTests/GoldenTests.swift uses #filePath, and no entry of
            .affected-tests.json names it, so a change to a file it reads that way doesn't
            select it (with --explain, --format explain and --format json)
  Why       A test that finds a file through #filePath or #file, itself or through a helper of
            another file, reads it at run time, which no import shows; a change to the file
            selects its own target's importers, or nothing, but not this test.
  Resolve   Map the paths it reads to it in an entry of .affected-tests.json:
            { "paths": ["../golden/**"], "testFiles": ["Tests/KitTests/GoldenTests.swift"] }.
            A test that reads only its own target's files needs none, since a change there
            runs its whole target; an entry with those paths ends the warning.
  Check     The warning is gone, and a change to the file selects the test.

A BUILD-TOOL PLUGIN, THROUGH THE PLUGIN
  Shows     warning: Sources/Gen/main.swift may be a build-tool plugin's or its tool's, and the
            model doesn't list which targets use plugins, which --read-manifests reads: every
            test target runs whole
  Why       SwiftPM's context shows the plugin no plugin target and no target's use of one, so
            a change to an executable, which may be a plugin's tool, or to a file in a
            package's Plugins folder may reach any target.
  Resolve   Pass --read-manifests: swift package affected-tests --read-manifests. The tool
            reads the plugins and their uses from each package's manifest, with swift package
            dump-package, at 0.2 to 0.7 s a package.
  Check     The warning is gone, and a change to the plugin's tool selects the tests of what
            imports the targets that use the plugin.

A FILE WHERE NO TEST NAMES COULD BE FOUND
  Shows     …: no test containers found, running the whole target
  Why       The scanner found tests in the file, but no top-level type or free @Test
            function that a filter can name them by.
  Resolve   Declare the tests in a top-level suite, class or free @Test function.
  Check     A change to the file selects its suites.

affected-tests --help map describes .affected-tests.json in full.
```
