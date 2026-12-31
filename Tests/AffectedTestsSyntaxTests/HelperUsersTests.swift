import AffectedTestsCore
import AffectedTestsSyntax
import Testing

/// What a change to a file that declares helpers selects: its own tests, and
/// those of the test files of its target that use what it declares, directly
/// or through a declaration of another file; or its whole target, where names
/// can't lead to every use (row 64). Checked for each scanner.
@Suite struct HelperUsersTests {
    @Test(arguments: Scanner.allCases)
    func aChangedHelperRunsTheTestsOfTheFilesThatUseIt(scanner: Scanner) {
        let s = Self.select(["Fixtures.swift"], files: Self.files, scanner: scanner)
        #expect(s.testTargets.map(\.target) == ["KitTests"])
        #expect(!s.testTargets[0].all)
        #expect(s.testTargets[0].types == ["BuilderTests", "KitTests", "PictureTests"])
        #expect(s.testTargets[0].reasons == [
            "Tests/KitTests/Fixtures.swift: helper file changed",
            "Tests/KitTests/BuilderTests.swift: uses makeBuilder, which leads to Tests/KitTests/Fixtures.swift",
            "Tests/KitTests/KitTests.swift: uses makeKit, which leads to Tests/KitTests/Fixtures.swift",
            "Tests/KitTests/PictureTests.swift: uses Fixtures, which leads to Tests/KitTests/Fixtures.swift",
        ])
    }

    /// A reason lists three of the names a file uses, then counts the rest;
    /// the names it declares itself are left out where others remain, and
    /// kept where they are all it uses: an overload of the helper's.
    @Test(arguments: Scanner.allCases)
    func aReasonListsTheNamesTheFileUses(scanner: Scanner) {
        let files = [
            "Fixtures.swift": "func one() {}\nfunc two() {}\nfunc three() {}\nfunc four() {}\nfunc five() {}\n",
            "ManyTests.swift": "import Testing\n@Suite struct ManyTests { @Test func many() { one(); two(); three(); four(); five() } }\n",
            "TwoTests.swift": "import Testing\nfunc helper() { one() }\n@Suite struct TwoTests { @Test func two() { helper(); two() } }\n",
            "OverloadTests.swift": "import Testing\nfunc one(_ n: Int) {}\n@Suite struct OverloadTests { @Test func overload() { one(1) } }\n",
        ]
        let s = Self.select(["Fixtures.swift"], files: files, scanner: scanner)
        #expect(s.testTargets.map(\.types) == [["ManyTests", "OverloadTests", "TwoTests"]])
        #expect(s.testTargets[0].reasons == [
            "Tests/KitTests/Fixtures.swift: helper file changed",
            "Tests/KitTests/ManyTests.swift: uses five, four, one and 2 more, which lead to Tests/KitTests/Fixtures.swift",
            "Tests/KitTests/OverloadTests.swift: uses one, which leads to Tests/KitTests/Fixtures.swift",
            "Tests/KitTests/TwoTests.swift: uses one, two, which lead to Tests/KitTests/Fixtures.swift",
        ])
    }

    /// The test file's own tests come first, and a name in a string's
    /// interpolation is a use.
    @Test(arguments: Scanner.allCases)
    func aChangedTestFileWithHelpersRunsItsOwnTestsAndThoseThatUseThem(scanner: Scanner) {
        let files = [
            "SharedTests.swift": "import Testing\n@Suite struct SharedTests { @Test func shared() {} }\nfunc makeShared() -> Int { 1 }\n",
            "UsingTests.swift": "import Testing\n@Suite struct UsingTests { @Test func uses() { #expect(\"\\(makeShared())\" == \"1\") } }\n",
            "OtherTests.swift": Self.files["OtherTests.swift"] ?? "",
        ]
        let s = Self.select(["SharedTests.swift"], files: files, scanner: scanner)
        #expect(s.testTargets.map(\.types) == [["SharedTests", "UsingTests"]])
        #expect(s.testTargets[0].reasons == [
            "Tests/KitTests/SharedTests.swift: test file with helpers changed",
            "Tests/KitTests/UsingTests.swift: uses makeShared, which leads to Tests/KitTests/SharedTests.swift",
        ])
    }

    @Test(arguments: Scanner.allCases)
    func aHelperThatImportsAnAffectedModuleRunsTheTestsThatUseIt(scanner: Scanner) {
        let files = Self.files.merging(["Fixtures.swift": "import Kit\n" + (Self.files["Fixtures.swift"] ?? "")]) { _, new in
            new
        }
        let s = Self.select(["/pkg/Sources/Kit/Kit.swift"], files: files, scanner: scanner)
        #expect(s.testTargets.map(\.types) == [["BuilderTests", "KitTests", "PictureTests"]])
        #expect(s.testTargets[0].reasons.first == "Tests/KitTests/Fixtures.swift: helper imports Kit")
    }

    /// An extension's members are followed by their names, an implicit
    /// member's included, and so are those of an extension of `XCTestCase`
    /// that no file gives a conformance. A file that extends `XCTestCase`
    /// counts as one that declares tests, so its own types run too, which
    /// select no test.
    @Test(arguments: Scanner.allCases)
    func anExtensionsMembersAreFollowedByTheirNames(scanner: Scanner) {
        let files = [
            "Helpers.swift": "import XCTest\nextension Picture { static let sample = Picture() }\nextension XCTestCase { func makeKit() -> Int { 1 } }\n",
            "PictureTests.swift": "import Testing\n@Suite struct PictureTests { @Test func picture() { let p: Picture = .sample } }\n",
            "LegacyTests.swift": "import XCTest\nfinal class LegacyTests: XCTestCase { func testKit() { _ = makeKit() } }\n",
            "OtherTests.swift": Self.files["OtherTests.swift"] ?? "",
        ]
        let s = Self.select(["Helpers.swift"], files: files, scanner: scanner)
        #expect(s.testTargets.map(\.types) == [["Picture", "XCTestCase", "LegacyTests", "PictureTests"]])
        #expect(s.testTargets[0].reasons.first == "Tests/KitTests/Helpers.swift: test file with helpers changed")
    }

    /// A declaration that holds what code can use without naming it runs the
    /// whole target, with what it is.
    @Test(arguments: Scanner.allCases, [
        ("func + (a: Picture, b: Picture) -> Picture { a }", "the operator +"),
        ("precedencegroup Tight { higherThan: MultiplicationPrecedence }", "the precedence group Tight"),
        ("extension Picture { subscript(i: Int) -> Int { i } }", "a subscript"),
        ("extension Picture { func callAsFunction() {} }", "callAsFunction"),
        ("extension Base { override func setUp() {} }", "an override of setUp"),
    ])
    func whatCodeCanUseWithoutANameRunsTheWholeTarget(scanner: Scanner, helper: (source: String, phrase: String)) {
        let files = ["Helpers.swift": helper.source, "OtherTests.swift": Self.files["OtherTests.swift"] ?? ""]
        let s = Self.select(["Helpers.swift"], files: files, scanner: scanner)
        #expect(s.testTargets.map(\.all) == [true])
        #expect(s.testTargets[0].reasons == [
            "Tests/KitTests/Helpers.swift: helper file changed; it declares \(helper.phrase), which code can use without naming it; running the whole target",
        ])
    }

    /// An extension of a type that a file of the target gives a conformance
    /// may meet one of its requirements, which code calls without naming
    /// it: by the type's declaration, an extension of it, or a subclass of it
    /// with more entries in its clause.
    @Test(arguments: Scanner.allCases, [
        ("Picture", "extension Picture { var description: String { \"\" } }", "extension Picture: CustomStringConvertible {}"),
        ("Picture", "extension Picture { var description: String { \"\" } }", "struct Picture: CustomStringConvertible {}"),
        ("XCTestCase", "import XCTest\nextension XCTestCase { var id: Int { 1 } }", "import XCTest\nfinal class LegacyTests: XCTestCase, Identifiable { func testKit() {} }"),
    ])
    func anExtensionOfATypeTheTargetGivesAConformanceRunsTheWholeTarget(scanner: Scanner, files pair: (type: String, helper: String, conformance: String)) {
        let files = ["Helpers.swift": pair.helper, "Conformances.swift": pair.conformance]
        let s = Self.select(["Helpers.swift"], files: files, scanner: scanner)
        let why = "it extends \(pair.type), which Tests/KitTests/Conformances.swift gives a conformance whose requirements code can call without naming them; running the whole target"
        #expect(s.testTargets.map(\.all) == [true])
        #expect(s.testTargets[0].reasons.count == 1)
        #expect(s.testTargets[0].reasons[0].hasPrefix("Tests/KitTests/Helpers.swift: "))
        #expect(s.testTargets[0].reasons[0].hasSuffix(" changed; \(why)"))
    }

    /// A conformance that the changed file gives a type of another file is
    /// used where code compares, prints or passes a value of it, naming
    /// nothing the file declares: alone, or beside helpers (row 94).
    @Test(arguments: Scanner.allCases, [
        "extension Picture: @retroactive CustomStringConvertible {}\n",
        "func makeKit() -> Int { 1 }\nextension Picture: Equatable, Hashable {}\n",
    ])
    func aConformanceTheFileDeclaresRunsTheWholeTarget(scanner: Scanner, helper: String) {
        let files = ["Conformances.swift": helper, "KitTests.swift": Self.files["KitTests.swift"] ?? ""]
        let s = Self.select(["Conformances.swift"], files: files, scanner: scanner)
        let protocols = helper.contains("Equatable") ? "Equatable, Hashable" : "CustomStringConvertible"
        #expect(s.testTargets.map(\.all) == [true])
        #expect(s.testTargets[0].reasons == [
            "Tests/KitTests/Conformances.swift: helper file changed; it declares a conformance of Picture to \(protocols), which code can use without naming it; running the whole target",
        ])
    }

    /// A type the helper declares itself is reached by its name wherever a
    /// value of it comes from, so a conformance of it elsewhere changes
    /// nothing.
    @Test(arguments: Scanner.allCases)
    func anExtensionOfATypeTheHelperDeclaresIsFollowedByName(scanner: Scanner) {
        let files = [
            "Helpers.swift": "struct Picture {}\nextension Picture { var description: String { \"\" } }\n",
            "Conformances.swift": "extension Picture: CustomStringConvertible {}\n",
            "PictureTests.swift": "import Testing\n@Suite struct PictureTests { @Test func picture() { _ = Picture() } }\n",
        ]
        let s = Self.select(["Helpers.swift"], files: files, scanner: scanner)
        #expect(s.testTargets.map(\.types) == [["PictureTests"]])
    }

    @Test(arguments: Scanner.allCases)
    func whatADeclarationItReachesHoldsCountsToo(scanner: Scanner) {
        let files = Self.files.merging(["Operators.swift": "func + (a: Picture, b: Picture) -> Int { makeKit() }\n"]) { _, new in
            new
        }
        let s = Self.select(["Fixtures.swift"], files: files, scanner: scanner)
        #expect(s.testTargets.map(\.all) == [true])
        #expect(s.testTargets[0].reasons == [
            "Tests/KitTests/Fixtures.swift: helper file changed; Tests/KitTests/Operators.swift, which it reaches, declares the operator +, which code can use without naming it; running the whole target",
        ])
    }

    /// `test…()` methods of a class that may not be a test case run only if
    /// the map names it, so a helper file it reaches can't be narrowed to
    /// its tests (row 71).
    @Test(arguments: Scanner.allCases)
    func aReachedFileWithTestMethodsOfAClassThatMayNotBeATestCaseRunsTheWholeTarget(scanner: Scanner) {
        let files = Self.files.merging(["Checks.swift": "class Checks: Unknown { func testKit() { _ = makeKit() } }\n"]) { _, new in
            new
        }
        let s = Self.select(["Fixtures.swift"], files: files, scanner: scanner)
        #expect(s.testTargets.map(\.all) == [true])
        #expect(s.testTargets[0].reasons == [
            "Tests/KitTests/Fixtures.swift: helper file changed; Tests/KitTests/Checks.swift, which it reaches, is a helper; its test…() methods in Checks run as tests only if .affected-tests.json's xcTestCases names Checks or its superclass, Unknown; running the whole target",
        ])
    }

    /// A file in which the scanner finds no declarations gives no names to
    /// follow.
    @Test(arguments: Scanner.allCases)
    func aHelperWithNoDeclarationsRunsTheWholeTarget(scanner: Scanner) {
        let files = ["Helpers.swift": "import Foundation\n", "OtherTests.swift": Self.files["OtherTests.swift"] ?? ""]
        let s = Self.select(["Helpers.swift"], files: files, scanner: scanner)
        #expect(s.testTargets.map(\.all) == [true])
        #expect(s.testTargets[0].reasons == [
            "Tests/KitTests/Helpers.swift: helper file changed; no declarations found to follow, running the whole target",
        ])
    }

    /// What the selector selects when `changed` changes, a name alone being a
    /// file of the test target `KitTests`, whose files `files` holds by name,
    /// as `scanner` reads them. The target depends on the library `Kit`.
    static func select(_ changed: [String], files: [String: String], scanner: Scanner) -> Selection {
        let directory = "/pkg/Tests/KitTests"
        let unit = Project.Unit(
            directory: "/pkg",
            targets: [
                .init(name: "Kit", moduleName: "Kit", kind: .library, directory: "/pkg/Sources/Kit", sources: ["/pkg/Sources/Kit/Kit.swift"], dependencies: []),
                .init(
                    name: "KitTests",
                    moduleName: "KitTests",
                    kind: .test,
                    directory: directory,
                    sources: files.keys.sorted().map { "\(directory)/\($0)" },
                    dependencies: ["Kit"]
                ),
            ]
        )
        let sources = files.reduce(into: [String: String]()) { sources, file in
            sources["\(directory)/\(file.key)"] = file.value
        }
        let selector = AffectedTestsCore.Selector(project: Project.Model(root: unit)) { path in
            sources[path].map(scanner.scan)
        }
        let paths = changed.map { file in
            file.hasPrefix("/") ? file : "\(directory)/\(file)"
        }
        return selector.select(changedFiles: paths)
    }

    /// A helper file, `Fixtures.swift`, and the test files that use it:
    /// `PictureTests` and `KitTests` directly, `BuilderTests` through
    /// `Builders.swift`. `OtherTests` names `makeKit` only in a comment and
    /// a string.
    static let files = [
        "Fixtures.swift": "enum Fixtures { static let picture = 1 }\nfunc makeKit() -> Int { 1 }\n",
        "Builders.swift": "func makeBuilder() -> Int { Fixtures.picture }\n",
        "BuilderTests.swift": "import Testing\n@Suite struct BuilderTests { @Test func builds() { #expect(makeBuilder() == 1) } }\n",
        "KitTests.swift": "import Testing\n@Suite struct KitTests { @Test func kit() { #expect(makeKit() == 1) } }\n",
        "PictureTests.swift": "import Testing\n@Suite struct PictureTests { @Test func picture() { #expect(Fixtures.picture == 1) } }\n",
        "OtherTests.swift": "import Testing\n// makeKit\n@Suite struct OtherTests { @Test func other() { #expect(\"makeKit\" != \"\") } }\n",
    ]
}
