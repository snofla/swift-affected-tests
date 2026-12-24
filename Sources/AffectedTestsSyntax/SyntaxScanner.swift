import AffectedTestsCore
import SwiftParser
import SwiftSyntax

/// A scanner that parses a file with SwiftParser and reads its facts from the
/// syntax tree. It finds the same kinds of facts as `TokenScanner`, and sees
/// what only a parser sees, such as raw strings, string interpolation, `#if`
/// blocks and attributes over several lines.
public struct SyntaxScanner: SourceScanning, Sendable {
    public init() {}

    public static func parse(_ source: String) -> SourceFileSyntax {
        Parser.parse(source: source)
    }

    public static func imports(in source: SourceFileSyntax) -> Set<String> {
        let declarations = Self.topLevelDeclarations(in: source.statements)
        let modules = declarations.compactMap(Self.importedModule)
        return Set(modules)
    }

    public static func testDeclarations(in source: SourceFileSyntax) -> TestDeclarations {
        let declarations = Self.topLevelDeclarations(in: source.statements)
        let topLevelTypes = declarations.compactMap(Self.typeName(declaredBy:))
        let freeTestFunctions = declarations.compactMap(Self.freeTestFunctionName)
        return TestDeclarations(
            topLevelTypes: Self.removingRepeats(topLevelTypes),
            freeTestFunctions: Self.removingRepeats(freeTestFunctions),
            declaresTests: Self.declaresTests(Syntax(source)),
            declaresHelpers: Self.declaresHelpers(declarations),
            testCounts: Self.testCounts(in: declarations)
        )
    }

    // MARK: Counting tests

    /// How many tests each top-level type declares, for the types that
    /// declare some (row 63).
    static func testCounts(in declarations: [DeclSyntax]) -> [String: Int] {
        let counts = declarations.compactMap { declaration -> (String, Int)? in
            guard let type = Self.typeName(declaredBy: declaration) else {
                return nil
            }
            let count = Self.testCount(in: Syntax(declaration))
            return count > 0 ? (type, count) : nil
        }
        return Dictionary(counts, uniquingKeysWith: +)
    }

    /// How many test functions the node holds: functions marked `@Test`,
    /// and functions named `test…` with no parameters, as XCTest's are.
    /// A function inside a test function's body is not counted.
    static func testCount(in node: Syntax) -> Int {
        guard let function = node.as(FunctionDeclSyntax.self) else {
            let counts = node.children(viewMode: .sourceAccurate).map(Self.testCount(in:))
            return counts.reduce(0, +)
        }
        let named = Self.name(function.name)?.hasPrefix("test") ?? false
        let xcTest = named && function.signature.parameterClause.parameters.isEmpty
        return Self.isTest(function.attributes) || xcTest ? 1 : 0
    }

    // MARK: Declarations

    /// The declarations at the top level of a file, with those in its `#if`
    /// blocks, whichever branch they are in.
    static func topLevelDeclarations(in statements: CodeBlockItemListSyntax) -> [DeclSyntax] {
        statements.flatMap { statement -> [DeclSyntax] in
            guard let declaration = statement.item.as(DeclSyntax.self) else {
                return []
            }
            guard let block = declaration.as(IfConfigDeclSyntax.self) else {
                return [declaration]
            }
            let branches = block.clauses.compactMap { clause in
                clause.elements?.as(CodeBlockItemListSyntax.self)
            }
            return branches.flatMap(Self.topLevelDeclarations(in:))
        }
    }

    /// The module an `import` names, or nil for another declaration. For
    /// `import struct Models.User`, this is `Models`.
    static func importedModule(_ declaration: DeclSyntax) -> String? {
        guard let component = declaration.as(ImportDeclSyntax.self)?.path.first else {
            return nil
        }
        return Self.name(component.name)
    }

    /// The type a declaration declares or extends, or nil when it is none of
    /// `struct`, `class`, `enum`, `actor` and `extension`. For
    /// `extension A.B`, this is `A`.
    static func typeName(declaredBy declaration: DeclSyntax) -> String? {
        switch declaration.as(DeclSyntaxEnum.self) {
        case .structDecl(let type):
            Self.name(type.name)
        case .classDecl(let type):
            Self.name(type.name)
        case .enumDecl(let type):
            Self.name(type.name)
        case .actorDecl(let type):
            Self.name(type.name)
        case .extensionDecl(let type):
            Self.rootName(of: type.extendedType)
        default:
            nil
        }
    }

    /// The name of a function marked `@Test`, or nil for another declaration.
    static func freeTestFunctionName(_ declaration: DeclSyntax) -> String? {
        guard let function = declaration.as(FunctionDeclSyntax.self), Self.isTest(function.attributes) else {
            return nil
        }
        return Self.name(function.name)
    }

    /// True when the node, or any node inside it, declares a test: an `@Test`
    /// or `@Suite` attribute, a type that inherits from or extends
    /// `XCTestCase`, or a function whose name starts with `test`.
    static func declaresTests(_ node: Syntax) -> Bool {
        Self.isTestDeclaration(node) || node.children(viewMode: .sourceAccurate).contains(where: Self.declaresTests)
    }

    /// True when the node itself declares a test, as `declaresTests(_:)`
    /// lists.
    static func isTestDeclaration(_ node: Syntax) -> Bool {
        switch node.as(SyntaxEnum.self) {
        case .attribute(let attribute):
            ["Test", "Suite"].contains(Self.attributeName(attribute))
        case .inheritedType(let inherited):
            Self.lastName(of: inherited.type) == "XCTestCase"
        case .extensionDecl(let type):
            Self.lastName(of: type.extendedType) == "XCTestCase"
        case .functionDecl(let function):
            Self.name(function.name)?.hasPrefix("test") ?? false
        default:
            false
        }
    }

    /// True when the attributes hold `@Test`, in any branch of an `#if`
    /// among them too.
    static func isTest(_ attributes: AttributeListSyntax) -> Bool {
        attributes.contains { element in
            switch element {
            case .attribute(let attribute):
                Self.attributeName(attribute) == "Test"
            case .ifConfigDecl(let block):
                Self.isTest(block)
            }
        }
    }

    /// True when a branch of an `#if` among attributes holds `@Test`.
    static func isTest(_ block: IfConfigDeclSyntax) -> Bool {
        let branches = block.clauses.compactMap { clause in
            clause.elements?.as(AttributeListSyntax.self)
        }
        return branches.contains(where: Self.isTest)
    }

    // MARK: Helpers

    /// True when one of a file's top-level declarations is a helper, as
    /// `TestDeclarations.declaresHelpers` says.
    static func declaresHelpers(_ declarations: [DeclSyntax]) -> Bool {
        let suites = declarations.filter(Self.holdsTests).compactMap(Self.typeName(declaredBy:))
        let suiteNames = Set(suites)
        return declarations.contains { declaration in
            Self.isHelper(declaration, besides: suiteNames)
        }
    }

    /// True when a top-level declaration is one that other files can use and
    /// that holds no tests: no `import`, no freestanding macro such as
    /// `#warning`, nothing `private` or `fileprivate`, and no extension of
    /// one of `suites`, the file's types that hold tests.
    static func isHelper(_ declaration: DeclSyntax, besides suites: Set<String>) -> Bool {
        guard Self.isUsable(declaration), !Self.isPrivate(declaration), !Self.holdsTests(declaration) else {
            return false
        }
        guard let extended = declaration.as(ExtensionDeclSyntax.self) else {
            return true
        }
        guard let name = Self.rootName(of: extended.extendedType) else {
            return true
        }
        return !suites.contains(name)
    }

    /// True for a declaration that declares something other files can name:
    /// none of an `import`, a freestanding macro, a `#sourceLocation`, a
    /// placeholder and what the parser found missing.
    static func isUsable(_ declaration: DeclSyntax) -> Bool {
        switch declaration.as(DeclSyntaxEnum.self) {
        case .importDecl, .macroExpansionDecl, .poundSourceLocation, .editorPlaceholderDecl, .missingDecl:
            false
        default:
            true
        }
    }

    /// True when a declaration is `private` or `fileprivate`; not for
    /// `private(set)`, which leaves it readable.
    static func isPrivate(_ declaration: DeclSyntax) -> Bool {
        guard let modifiers = declaration.asProtocol(WithModifiersSyntax.self)?.modifiers else {
            return false
        }
        return modifiers.contains { modifier in
            ["private", "fileprivate"].contains(modifier.name.text) && modifier.detail == nil
        }
    }

    /// True when a declaration holds a test, as `declaresTests(_:)` finds
    /// one.
    static func holdsTests(_ declaration: DeclSyntax) -> Bool {
        Self.containsTests(Syntax(declaration))
    }

    /// True when the node, or any node inside it, declares a test, as
    /// `declaresTests(_:)` finds one, but for `extension XCTestCase`: its
    /// members are no tests, and every test case may call them.
    static func containsTests(_ node: Syntax) -> Bool {
        let declares = Self.isTestDeclaration(node) && !node.is(ExtensionDeclSyntax.self)
        return declares || node.children(viewMode: .sourceAccurate).contains(where: Self.containsTests)
    }

    // MARK: Names

    /// An attribute's name, the last component of a qualified one: `Test`
    /// for `@Test` and for `@Testing.Test`.
    static func attributeName(_ attribute: AttributeSyntax) -> String? {
        Self.lastName(of: attribute.attributeName)
    }

    /// The name a type starts with: `A` for `A`, `A.B` and `A<B>`, or nil for
    /// a type that starts with no name, such as `[A]`.
    static func rootName(of type: TypeSyntax) -> String? {
        switch type.as(TypeSyntaxEnum.self) {
        case .identifierType(let identifier):
            Self.name(identifier.name)
        case .memberType(let member):
            Self.rootName(of: member.baseType)
        default:
            nil
        }
    }

    /// The name a type ends with: `B` for `B` and `A.B`, or nil for a type
    /// that ends with no name, such as `[A]`.
    static func lastName(of type: TypeSyntax) -> String? {
        switch type.as(TypeSyntaxEnum.self) {
        case .identifierType(let identifier):
            Self.name(identifier.name)
        case .memberType(let member):
            Self.name(member.name)
        default:
            nil
        }
    }

    /// The name a token spells, without backticks, or nil for a token that
    /// is no name, or that the parser found missing, as in a `struct` with no
    /// name.
    static func name(_ token: TokenSyntax) -> String? {
        guard token.presence == .present, let identifier = token.identifier else {
            return nil
        }
        return identifier.name
    }

    /// The names in their order, each kept where it first occurs.
    static func removingRepeats(_ names: [String]) -> [String] {
        names.reduce(into: []) { kept, name in
            guard !kept.contains(name) else {
                return
            }
            kept.append(name)
        }
    }
}
