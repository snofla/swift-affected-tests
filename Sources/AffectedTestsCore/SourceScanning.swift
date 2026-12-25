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
            pathMacros: declarations.pathMacros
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
        pathMacros: [String] = []
    ) {
        self.topLevelTypes = topLevelTypes
        self.freeTestFunctions = freeTestFunctions
        self.declaresTests = declaresTests
        self.declaresHelpers = declaresHelpers
        self.testCounts = testCounts
        self.xcTestTypes = xcTestTypes
        self.pathMacros = pathMacros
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
        pathMacros: [String] = []
    ) {
        self.imports = imports
        self.topLevelTypes = topLevelTypes
        self.freeTestFunctions = freeTestFunctions
        self.declaresTests = declaresTests
        self.declaresHelpers = declaresHelpers
        self.testCounts = testCounts
        self.xcTestTypes = xcTestTypes
        self.pathMacros = pathMacros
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
