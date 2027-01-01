import Foundation

// A scanner finds the facts the selector needs in a Swift file. Each kind of
// fact has a protocol of its own, with static requirements, and a scanner
// takes on the kinds it supports by conforming to their protocols. All of
// them find their facts in the one `ParsedSource` the scanner reads a file
// into, so a file is read once whatever the number of kinds. The selector is
// generic over the scanner, which is chosen when the code is compiled.

/// Reads source into what a scanner finds its facts in.
///
/// A scanner's type is `SendableMetatype`: its conformances belong to no
/// actor, so the selector can call its static methods from any task, as a
/// `@Sendable` closure.
public protocol SourceParsing: SendableMetatype {
    /// What the scanner reads a file into once, such as its tokens or a
    /// syntax tree.
    associatedtype ParsedSource

    static func parse(_ source: String) -> ParsedSource
}


/// Finds the modules a file imports.
public protocol ImportScanning: SourceParsing {
    static func imports(in source: ParsedSource) -> Set<String>
}


/// Finds the tests a file declares, and the top-level types they are in.
public protocol TestDeclarationScanning: SourceParsing {
    static func testDeclarations(in source: ParsedSource) -> TestDeclarations

    /// The tests the file declares, where `xcTestCases` names the classes
    /// that are XCTest test cases beyond what the file shows (row 71). A
    /// scanner that doesn't read XCTest's tests needn't implement it.
    static func testDeclarations(in source: ParsedSource, xcTestCases: XCTestCases) -> TestDeclarations
}


extension TestDeclarationScanning {
    /// The tests the file declares, as `testDeclarations(in:)` finds them,
    /// whatever `xcTestCases` names.
    public static func testDeclarations(in source: ParsedSource, xcTestCases: XCTestCases) -> TestDeclarations {
        Self.testDeclarations(in: source)
    }
}


/// Every kind of fact the selector needs.
public protocol SourceScanning: ImportScanning, TestDeclarationScanning {}


extension SourceScanning {
    /// The facts of `source`, every kind found in the one parse of it.
    public static func scan(_ source: String) -> SourceFacts {
        Self.scan(source, xcTestCases: .none)
    }

    /// The facts of `source`, where `xcTestCases` names the classes that are
    /// XCTest test cases (row 71).
    public static func scan(_ source: String, xcTestCases: XCTestCases) -> SourceFacts {
        let parsed = Self.parse(source)
        let declarations = Self.testDeclarations(in: parsed, xcTestCases: xcTestCases)
        return SourceFacts(
            imports: Self.imports(in: parsed),
            topLevelTypes: declarations.topLevelTypes,
            freeTestFunctions: declarations.freeTestFunctions,
            declaresTests: declarations.declaresTests,
            declaresHelpers: declarations.declaresHelpers,
            testCounts: declarations.testCounts,
            xcTestTypes: declarations.xcTestTypes,
            pathMacros: declarations.pathMacros,
            declarations: declarations.declarations,
            typeHeaders: declarations.typeHeaders,
            tests: declarations.tests,
            tags: declarations.tags
        )
    }

    /// The facts of the file at `path`, or nil when it can't be read, as for
    /// a deleted file.
    public static func scan(fileAt path: String) -> SourceFacts? {
        Self.scan(fileAt: path, xcTestCases: .none)
    }

    /// The facts of the file at `path`, where `xcTestCases` names the
    /// classes that are XCTest test cases, or nil when it can't be read.
    public static func scan(fileAt path: String, xcTestCases: XCTestCases) -> SourceFacts? {
        guard let data = FileManager.default.contents(atPath: path) else {
            return nil
        }
        let source = String(decoding: data, as: UTF8.self)
        return Self.scan(source, xcTestCases: xcTestCases)
    }
}


/// The tests a file declares, as a `TestDeclarationScanning` scanner finds
/// them.
public struct TestDeclarations: Equatable, Sendable {
    public init(
        topLevelTypes: [String],
        freeTestFunctions: [String],
        declaresTests: Bool,
        declaresHelpers: Bool = false,
        testCounts: [String: Int] = [:],
        xcTestTypes: [XCTestType] = [],
        pathMacros: [String] = [],
        declarations: [NamedDeclaration] = [],
        typeHeaders: [TypeHeader] = [],
        tests: [String] = [],
        tags: [String: [String]] = [:]
    ) {
        self.topLevelTypes = topLevelTypes
        self.freeTestFunctions = freeTestFunctions
        self.declaresTests = declaresTests
        self.declaresHelpers = declaresHelpers
        self.testCounts = testCounts
        self.xcTestTypes = xcTestTypes
        self.pathMacros = pathMacros
        self.declarations = declarations
        self.typeHeaders = typeHeaders
        self.tests = tests
        self.tags = tags
    }

    /// Names of top-level types declared or extended in the file
    /// (`struct`, `class`, `enum`, `actor`, `extension`). For `extension A.B`, this is `A`.
    public let topLevelTypes: [String]
    /// Names of top-level functions marked `@Test` (Swift Testing free functions).
    public let freeTestFunctions: [String]
    /// True when the file appears to declare tests: `@Test`, `@Suite`,
    /// `XCTestCase`, a test case, or a method XCTest runs in one.
    public let declaresTests: Bool
    /// True when the file declares, at its top level, something another
    /// file can use that is no test: a function, a variable, a type or an
    /// extension that holds no tests, and isn't `private` or `fileprivate`.
    /// An extension of a type that holds tests in the same file doesn't
    /// count. Row 60 of TODOs-Archive.md.
    public let declaresHelpers: Bool
    /// How many tests each top-level type that holds some declares in the
    /// file, nested types' included: functions marked `@Test`, and the
    /// methods XCTest runs in a test case. A parameterized test counts once.
    /// Row 63 of TODOs-Archive.md.
    public let testCounts: [String: Int]
    /// The top-level classes that inherit a type, and the top-level
    /// extensions, with what `XCTestCases` decided about each (row 71).
    public let xcTestTypes: [XCTestType]
    /// The macros that give the file's own path, `#filePath` and `#file`,
    /// each once, in the order they first occur: a test uses one to find
    /// files beside it, which no import shows (row 83). Left out where one
    /// only passes a source location on: as a parameter's default value,
    /// `file: StaticString = #filePath`, and as an argument labelled `file`
    /// or `filePath`.
    public let pathMacros: [String]
    /// The file's top-level declarations that other files can reach, each
    /// with the macros giving the file's path that it holds and the names it
    /// uses, which the selector follows to the test files that reach a macro
    /// through another file (row 91), and to those that use a changed helper
    /// (row 64). One that other files reach by no name, such as an operator,
    /// is there for what it holds that they can use without one. An import
    /// is left out.
    public let declarations: [NamedDeclaration]
    /// Every type the file declares, at any depth, and every extension, with
    /// the types its inheritance clause names, in source order: where the
    /// file gives a type a conformance, which may call an extension's
    /// members without naming them (row 64).
    public let typeHeaders: [TypeHeader]
    /// The tests the file declares, each as `swift test list` names it
    /// within its module, in the order they occur (row 66): a test in a
    /// suite after the suite's path, `OutputTests/hardCase()` and
    /// `OutputTests/Inner/deep()`, with its argument labels, as
    /// `sized(value:)`; a free `@Test` function alone, `freeCheck()`; and a
    /// method XCTest runs with no parentheses, `LegacyTests/testHard`. A
    /// test in an extension is in the suite it extends. The suites are the
    /// paths before the tests' last names.
    public let tests: [String]
    /// The Swift Testing tags of each suite and test that `.tags(...)` in
    /// its `@Suite` or `@Test` gives any, by its name as `tests` names it,
    /// a suite by its path, `OutputTests/Inner` (row 38): a tag as
    /// `.tags(...)` writes it, without the leading dot, `smoke` for
    /// `.smoke` and for `Tag.smoke`. A suite's tags apply to every suite and
    /// test in it too, which this leaves to the reader.
    public let tags: [String: [String]]
}


/// A top-level declaration of a file, as the selector follows names through
/// it to the test files that reach `#filePath` or `#file` through it (row
/// 91), or that use it when its file changes (row 64).
public struct NamedDeclaration: Equatable, Sendable {
    public init(
        names: [String],
        pathMacros: [String],
        uses: Set<String>,
        extended: String? = nil,
        unnamedUses: [UnnamedUse] = []
    ) {
        self.names = names
        self.pathMacros = pathMacros
        self.uses = uses
        self.extended = extended
        self.unnamedUses = unnamedUses
    }

    /// The names other code reaches it by: a type's, a function's, a
    /// variable's or a type alias's; for an extension, its members' names,
    /// and the extended type's too when it declares an initializer.
    public let names: [String]
    /// The macros giving the file's own path that it holds, as
    /// `TestDeclarations.pathMacros` says.
    public let pathMacros: [String]
    /// The names it uses: every identifier in it, its own names included.
    public let uses: Set<String>
    /// For an extension, the last component of the type it extends: `Bar`
    /// for `extension Foo.Bar`, `Array` for `extension [Int]`; nil for any
    /// other declaration.
    public let extended: String?
    /// What other code can use in it without naming it, in source order: an
    /// operator, or an operator function, a precedence group, and in an
    /// extension a subscript, `callAsFunction` and an override (row 64).
    public let unnamedUses: [UnnamedUse]
}


/// What other code can use in a declaration without naming it, so that no
/// name leads from that code to it (row 64).
public enum UnnamedUse: Equatable, Sendable {
    /// An operator, or a function that implements one, by its spelling: `==`.
    case `operator`(String)
    /// A precedence group, by its name, which decides how operators group.
    case precedenceGroup(String)
    /// An extension's subscript, which `value[…]` calls.
    case `subscript`
    /// An extension's `callAsFunction`, which `value(…)` calls.
    case callAsFunction
    /// An extension's override of a member, by the member's name, which
    /// a call through the superclass reaches.
    case `override`(String)
}


/// A type a file declares, or an extension, with the types its inheritance
/// clause names, which tell where the file gives a type a conformance (row
/// 64).
public struct TypeHeader: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        /// A struct, an enum, an actor or a protocol.
        case type
        case `class`
        case `extension`
    }

    public init(kind: Kind, name: String, inherits: [String]) {
        self.kind = kind
        self.name = name
        self.inherits = inherits
    }

    public let kind: Kind
    /// The type's name; for an extension, the last component of the type it
    /// extends, as `NamedDeclaration.extended` says.
    public let name: String
    /// The last component of each type its inheritance clause names, in
    /// order: `Equatable` for `Swift.Equatable`, `Base` for `Base<Int>`, and
    /// `Sendable` for `@unchecked Sendable`. A suppressed one, as
    /// `~Copyable`, is left out. Empty without a clause.
    public let inherits: [String]
}


/// What a lightweight, syntax-only scan of one Swift file finds.
public struct SourceFacts: Equatable, Sendable {
    public init(
        imports: Set<String>,
        topLevelTypes: [String],
        freeTestFunctions: [String],
        declaresTests: Bool,
        declaresHelpers: Bool = false,
        testCounts: [String: Int] = [:],
        xcTestTypes: [XCTestType] = [],
        pathMacros: [String] = [],
        declarations: [NamedDeclaration] = [],
        typeHeaders: [TypeHeader] = [],
        tests: [String] = [],
        tags: [String: [String]] = [:]
    ) {
        self.imports = imports
        self.topLevelTypes = topLevelTypes
        self.freeTestFunctions = freeTestFunctions
        self.declaresTests = declaresTests
        self.declaresHelpers = declaresHelpers
        self.testCounts = testCounts
        self.xcTestTypes = xcTestTypes
        self.pathMacros = pathMacros
        self.declarations = declarations
        self.typeHeaders = typeHeaders
        self.tests = tests
        self.tags = tags
    }

    /// Modules named in `import` statements (including `@testable import`).
    public let imports: Set<String>
    /// Names of top-level types declared or extended in the file
    /// (`struct`, `class`, `enum`, `actor`, `extension`). For `extension A.B`, this is `A`.
    public let topLevelTypes: [String]
    /// Names of top-level functions marked `@Test` (Swift Testing free functions).
    public let freeTestFunctions: [String]
    /// True when the file appears to declare tests, as `TestDeclarations.declaresTests` says.
    public let declaresTests: Bool
    /// True when the file declares, at its top level, something another
    /// file can use that is no test, as `TestDeclarations.declaresHelpers`
    /// says.
    public let declaresHelpers: Bool
    /// How many tests each top-level type declares in the file, as
    /// `TestDeclarations.testCounts` says.
    public let testCounts: [String: Int]
    /// The classes and extensions XCTest may run methods of, as
    /// `TestDeclarations.xcTestTypes` says.
    public let xcTestTypes: [XCTestType]
    /// The macros that give the file's own path, as
    /// `TestDeclarations.pathMacros` says.
    public let pathMacros: [String]
    /// The top-level declarations, as `TestDeclarations.declarations` says.
    public let declarations: [NamedDeclaration]
    /// The types and extensions, as `TestDeclarations.typeHeaders` says.
    public let typeHeaders: [TypeHeader]
    /// The tests the file declares, as `TestDeclarations.tests` says.
    public let tests: [String]
    /// The tags of its suites and tests, as `TestDeclarations.tags` says.
    public let tags: [String: [String]]

    /// True when a change to the file may change tests in other files of its
    /// target: it declares no tests, or it declares helpers beside them.
    public var isHelper: Bool {
        !self.declaresTests || self.declaresHelpers
    }

    /// How many tests the file declares: in its types, and as free functions.
    public var testCount: Int {
        self.testCounts.values.reduce(self.freeTestFunctions.count, +)
    }
}


/// Finds the shape of a file's code, which tells a change to its code from
/// one to its comments and white space (row 62).
public protocol CodeShapeScanning: SendableMetatype {
    static func codeShape(of source: String) -> CodeShape
}


extension CodeShapeScanning {
    /// True when `new` differs from `old` only in comments and white space,
    /// as the two shapes say.
    public static func changesOnlyTrivia(from old: String, to new: String) -> Bool {
        Self.codeShape(of: old).matches(Self.codeShape(of: new))
    }
}


/// A file's code without its comments and white space: the elements a
/// scanner reads it into, each where it starts, and whether the code uses
/// where it is, as `#line` does (row 62).
public struct CodeShape: Equatable, Sendable {
    /// A token, or a syntax node, as a text that tells it from every other,
    /// and the line and column where it starts.
    public struct Element: Equatable, Sendable {
        public init(_ text: String, line: Int, column: Int) {
            self.text = text
            self.line = line
            self.column = column
        }

        public let text: String
        public let line: Int
        public let column: Int
    }

    public init(elements: [Element], usesPositions: Bool) {
        self.elements = elements
        self.usesPositions = usesPositions
    }

    /// True when code of this shape and of `other` does the same: the same
    /// elements, and, where either uses positions, at the same places, since
    /// a comment that adds a line moves what `#line` gives.
    public func matches(_ other: CodeShape) -> Bool {
        let texts = self.elements.map(\.text) == other.elements.map(\.text)
        guard self.usesPositions || other.usesPositions else {
            return texts
        }
        return texts && self.elements == other.elements
    }

    /// True when `tokens`, a file's tokens in their order, use where code
    /// is: `#line`, `#column` or `#sourceLocation`, a `#` and its name or
    /// one token, or the type `SourceLocation`.
    public static func usesPositions(_ tokens: [String]) -> Bool {
        let macro = zip(tokens, tokens.dropFirst()).contains { pound, name in
            pound == "#" && Self.positionMacros.contains(name)
        }
        return macro || tokens.contains { token in
            token == "#sourceLocation" || token == "SourceLocation"
        }
    }

    /// The elements, in the order of the code.
    public let elements: [Element]
    /// True when the code uses where it is.
    public let usesPositions: Bool

    /// The macros whose value is where they are.
    static let positionMacros: Set<String> = ["line", "column", "sourceLocation"]
}
