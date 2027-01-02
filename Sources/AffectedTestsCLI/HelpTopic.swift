/// A topic that `--help <topic>` prints, beyond the usage (row 71).
/// `Documentation/` holds a copy of each, which `HelpTopicTests` keeps
/// equal to it.
enum HelpTopic: String, CaseIterable, Equatable {
    case map
    case cases
    case model
    case ci

    /// The topic's text.
    var text: String {
        switch self {
        case .map:
            Self.mapText
        case .cases:
            Self.casesText
        case .model:
            Self.modelText
        case .ci:
            Self.ciText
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
      libraries. It describes the package alone: the packages it depends on by path, which the
      tool otherwise reads as well, are left out. Its "product_dependencies" name a product
      without its package, so a changed pin of Package.resolved runs the subgraph of every
      target that uses another package's product with this model, as without the plugin.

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
            "isInDynamicLibrary": false,
            "packageProducts": [
              { "name": "Algorithms", "package": "swift-algorithms", "reaches": ["swift-numerics"] }
            ]
          }
        ],
        "units": [
          {
            "kind": "package",
            "name": "Shared",
            "directory": "/repo/Shared",
            "targets": [ … ]
          }
        ],
        "pluginsUnlisted": true
      }

      root                 The package's root.
      targets              Every target of the package.
      name                 The target's name, as Package.swift writes it.
      moduleName           Its module's name, as an import and a test's identifier spell it.
      kind                 library, executable, test, macro, plugin, snippet or other.
      directory            The target's directory.
      sources              The target's source files.
      dependencies         The names of the targets it depends on: in its own package, and the
                           targets of the products it uses from a unit.
      isInDynamicLibrary   True when a dynamic library product of the package holds the target,
                           which a test may load from the build folder. May be left out: false.
      packageProducts      The products it uses of packages fetched from a URL or a registry:
                           each one's "name", the identity of its "package", which
                           Package.resolved names its pin by, and the identities of the packages
                           that package depends on, directly or not, in "reaches". A changed pin
                           selects the targets that it reaches. Without a package or "reaches",
                           it may reach every target that uses another package's product, whose
                           subgraph then runs. May be left out: none.
      units                The packages the package depends on by path, directly or not, each
                           once: a change there is followed into the package's tests. Each has
                           its "kind", package, its "name" and "directory", and its "targets",
                           without its test targets. May be left out: none.
      pluginsUnlisted      True when the model lists neither the packages' plugin targets nor the
                           targets' uses of them, as SwiftPM's context gives the plugin neither. A
                           change to an executable, or to a file in a package's Plugins folder,
                           then runs every test target whole, with a warning; --read-manifests
                           reads them with swift package dump-package. May be left out: false.
    """

    static let ciText = """
    THE TOOL IN CI

    Select on pull requests only. A push to the main branch, and a release, run every test: what the
    tool can't see, such as a file a test reads that the map doesn't name, is caught there.

    1. GIVE THE CHECKOUT ITS HISTORY
      --base origin/main compares with the merge base of HEAD and origin/main, so the clone needs both,
      and the history back to where they part. A shallow clone, such as actions/checkout's default of
      one commit, has neither, and the tool stops with an error.

    2. CAPTURE THE ARGUMENTS, AND STOP ON AN ERROR
      Write the output to a file, stop when the tool fails, and read the file into an array, so that
      the regex isn't split into words and .* isn't expanded. Empty output means run every test, so
      an error that went unnoticed would read as run everything, and one in a process substitution,
      < <(…), does. Use --format args, the default: through the plugin, --format regex's exit status
      3, nothing to run, comes out as 1, the status of an error.

    3. WRITE THE REASONS TO THE LOG IN A RUN OF THEIR OWN
      Through the plugin, SwiftPM shows what the tool writes on standard error, --explain's reasons
      included, on standard output, after the arguments: don't capture a run with --explain. Run the
      plugin again with --format explain for the log; it is built by then. The tool run directly
      writes --explain's reasons on standard error, and its output can be captured with them.

    4. RUN THE TESTS
      swift test with the arguments: none runs every test, --filter <regex> the selected ones, and
      --skip .* none, after building the tests.

    GITHUB ACTIONS
      on:
        pull_request:
        push:
          branches: [main]
      jobs:
        test:
          runs-on: ubuntu-24.04
          container: swift:6.2
          steps:
            - uses: actions/checkout@v4
              with:
                fetch-depth: 0            # the history back to the merge base
            - run: git config --global --add safe.directory "$GITHUB_WORKSPACE"
            - name: Test
              shell: bash
              env:
                EVENT: ${{ github.event_name }}
                BASE: ${{ github.base_ref }}
              run: |
                args=()
                if [[ "$EVENT" == pull_request ]]; then
                  swift package affected-tests --base "origin/$BASE" > affected.txt || exit 1
                  mapfile -t args < affected.txt
                  swift package affected-tests --base "origin/$BASE" --format explain
                fi
                swift test "${args[@]}"

      In a container, git refuses a checkout that another user owns until safe.directory names it.

    ANY OTHER CI, IN BASH 4 OR LATER
      git fetch origin main         # and enough history to reach the merge base
      swift package affected-tests --base origin/main > affected.txt || exit 1
      mapfile -t args < affected.txt
      swift package affected-tests --base origin/main --format explain
      swift test "${args[@]}"

      Where the CI gives the changed files instead, write them to a file, one per line, relative to
      the repository's top level, and pass --changed-files <file> instead of --base. In bash 3.2 or
      zsh, read the file with: args=(); while IFS= read -r line; do args+=("$line"); done < affected.txt

    CHECKING THE SELECTION
      Keep the full run on the main branch. A test that fails there, after a pull request whose
      selected run passed, is one the selection missed: affected-tests --help cases says how to
      resolve the usual causes.

    CHECKING THE PROJECT
      affected-tests --check exits with 4 when a dependency can't be told for sure, which runs whole
      every test target that depends on it, or when a path or an xcTestCases name of
      .affected-tests.json matches nothing, and lists them. As a step of its own on pull requests, it
      stops the one that brings one:
        swift package affected-tests --check
      Through the plugin, SwiftPM exits with 1 and names the 4. The plugin knows which package each
      product comes from, so only the tool run directly finds a product name that two local packages
      have.
    """
}
