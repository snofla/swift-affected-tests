/// A topic that `--help <topic>` prints, beyond the usage (row 71).
/// `Documentation/` holds a copy of each, which `HelpTopicTests` keeps
/// equal to it.
enum HelpTopic: String, CaseIterable, Equatable {
    case map
    case cases
    case model

    /// The topic's text.
    var text: String {
        switch self {
        case .map:
            Self.mapText
        case .cases:
            Self.casesText
        case .model:
            Self.modelText
        }
    }

    /// The topics' names, as a sentence lists them: `map, cases and model`.
    static var names: String {
        let names = Self.allCases.map(\.rawValue)
        return names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
    }

    static let mapText = """
    THE MAP: .affected-tests.json

    A package declares in .affected-tests.json, at its root, what its targets don't show: which
    tests a path affects, and which classes are XCTest test cases. The tool and the plugin read it
    by themselves.

    {
      "entries": [
        { "paths": ["../golden/**/*.stdout"], "testFiles": ["Tests/KitTests/OutputTests.swift"] },
        { "paths": ["Sources/analyze", "../samples"], "testTargets": ["Analyze*Tests"] }
      ],
      "xcTestCases": ["BaseTestCase", "*Tests"]
    }

    Both keys may be left out. Any other key is an error, so that a misspelt one can't leave the
    map empty unnoticed; so is a file that isn't JSON, and every error below. An error exits 1.

    ENTRIES
      A change to one of an entry's paths runs the tests it names, besides what the changed file's
      own target selects. An entry needs paths, and testTargets or testFiles, or both.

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
                    all of them. A test file runs its suites and free tests; a helper file, its
                    whole target.

      A name in testTargets or testFiles that matches nothing is an error, so that a typo can't
      select nothing. A mapped file outside every target isn't unowned: --run-all-on-unowned
      doesn't run everything for it.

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

    With --explain, each reason that the map gives names the pattern that matched:

      Tests/KitTests/OutputTests.swift: ../golden/cases/hard.stdout changed, which
      .affected-tests.json maps with "../golden/**/*.stdout" to it
    """

    static let casesText = """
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

    A HELPER IN A TEST FILE
      Shows     Tests/KitTests/OutputTests.swift: test file with helpers changed
      Why       A top-level function, variable, type or extension that holds no tests, and isn't
                private or fileprivate, may be called by other files' tests, so the file's change
                runs its whole target.
      Resolve   Make it private or fileprivate when only its file uses it. Or move it to a file of
                helpers: a change to that file still runs the whole target, but a change to the
                test file then selects only its tests.
      Check     A change to the test file selects its suites.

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
      Shows     warning: no tests selected; 1 changed file belongs to no target and was ignored:
                ../golden/hard.stdout
      Why       Expected output, samples and scripts belong to no target, so no import reaches
                them.
      Resolve   Map them to the tests that read them in an entry of .affected-tests.json:
                { "paths": ["../golden/**"], "testFiles": ["Tests/KitTests/OutputTests.swift"] }.
                For files inside the package's folder, --run-all-on-unowned runs everything
                instead.
      Check     A change to the file selects the tests the entry names.

    A FILE WHERE NO TEST NAMES COULD BE FOUND
      Shows     …: no test containers found, running the whole target
      Why       The scanner found tests in the file, but no top-level type or free @Test
                function that a filter can name them by.
      Resolve   Declare the tests in a top-level suite, class or free @Test function.
      Check     A change to the file selects its suites.

    affected-tests --help map describes .affected-tests.json in full.
    """

    static let modelText = """
    THE MODEL: --model <file>

    --model reads the package from a file instead of running swift package describe, which builds
    the package's manifest. The file holds either format below; when it holds neither, the error
    says what each one found wrong. Its paths are absolute: make it from this checkout, at this
    path.

    THE OUTPUT OF swift package describe --type json
      swift package describe --type json > model.json

      The tool reads its "path", each target's "name", "c99name", "type", "path", "sources" and
      "target_dependencies", and each product's "type" and "targets", which tell the dynamic
      libraries.

    THE TOOL'S OWN MODEL, AS THE PLUGIN WRITES IT
      {
        "root": "/repo/pkg",
        "targets": [
          {
            "name": "Core",
            "moduleName": "Core",
            "kind": "library",
            "directory": "/repo/pkg/Sources/Core",
            "sources": ["/repo/pkg/Sources/Core/Core.swift"],
            "dependencies": [],
            "isInDynamicLibrary": false
          }
        ]
      }

      root                 The package's root.
      targets              Every target of the package.
      name                 The target's name, as Package.swift writes it.
      moduleName           Its module's name, as an import and a test's identifier spell it.
      kind                 library, executable, test, macro, plugin, snippet or other.
      directory            The target's directory.
      sources              The target's source files.
      dependencies         The names of the package's targets it depends on.
      isInDynamicLibrary   True when a dynamic library product of the package holds the target,
                           which a test may load from the build folder. May be left out: false.
    """
}
