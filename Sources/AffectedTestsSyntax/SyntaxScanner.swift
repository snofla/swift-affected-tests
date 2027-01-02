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
        Self.testDeclarations(in: source, xcTestCases: .none)
    }

    public static func testDeclarations(in source: SourceFileSyntax, xcTestCases: XCTestCases) -> TestDeclarations {
        let declarations = Self.topLevelDeclarations(in: source.statements)
        let file = XCTestFile(declarations: declarations, xcTestCases: xcTestCases)
        let topLevelTypes = declarations.compactMap(Self.typeName(declaredBy:))
        let freeTestFunctions = declarations.compactMap(Self.freeTestFunctionName)
        return TestDeclarations(
            topLevelTypes: Self.removingRepeats(topLevelTypes),
            freeTestFunctions: Self.removingRepeats(freeTestFunctions),
            declaresTests: Self.declaresTests(Syntax(source), in: file),
            declaresHelpers: Self.declaresHelpers(declarations, in: file),
            testCounts: Self.testCounts(in: declarations, of: file),
            xcTestTypes: file.types(Self.xcTestMethodCount(in:)),
            pathMacros: Self.pathMacros(in: Syntax(source)),
            declarations: declarations.compactMap(Self.namedDeclaration),
            typeHeaders: Self.typeHeaders(in: Syntax(source)),
            tests: Self.removingRepeats(Self.testNames(in: Syntax(source), of: file)),
            tags: Self.tags(in: Syntax(source))
        )
    }

    // MARK: Following names

    /// `declaration`, as `TestDeclarations.declarations` says (row 91), or
    /// nil for an import, or for one that names nothing and holds nothing
    /// other code can use without a name.
    static func namedDeclaration(_ declaration: DeclSyntax) -> NamedDeclaration? {
        let names = Self.declaredNames(declaration)
        let unnamedUses = Self.unnamedUses(declaration)
        guard !names.isEmpty || !unnamedUses.isEmpty else {
            return nil
        }
        let uses = Self.identifiers(in: Syntax(declaration))
        return NamedDeclaration(
            names: names,
            pathMacros: Self.pathMacros(in: Syntax(declaration)),
            uses: Set(uses),
            extended: declaration.as(ExtensionDeclSyntax.self).flatMap { Self.extendedName($0.extendedType) },
            unnamedUses: unnamedUses
        )
    }

    /// What other code can use in `declaration` without naming it, as
    /// `NamedDeclaration.unnamedUses` says (row 64).
    static func unnamedUses(_ declaration: DeclSyntax) -> [UnnamedUse] {
        switch declaration.as(DeclSyntaxEnum.self) {
        case .operatorDecl(let declared):
            return [.operator(declared.name.text)]
        case .precedenceGroupDecl(let group):
            return [.precedenceGroup(group.name.text)]
        case .functionDecl(let function) where Self.isOperator(function.name):
            return [.operator(function.name.text)]
        case .extensionDecl(let extended):
            let members = Self.members(of: extended.memberBlock.members)
            return Self.removingRepeats(members.flatMap(Self.memberUnnamedUses))
        default:
            return []
        }
    }

    /// What an extension's member lets other code use without naming it:
    /// an override, then an operator function, a subscript or
    /// `callAsFunction`.
    static func memberUnnamedUses(_ member: DeclSyntax) -> [UnnamedUse] {
        let overrides = Self.overriddenName(member).map { [UnnamedUse.override($0)] } ?? []
        switch member.as(DeclSyntaxEnum.self) {
        case .subscriptDecl:
            return overrides + [.subscript]
        case .functionDecl(let function) where Self.isOperator(function.name):
            return overrides + [.operator(function.name.text)]
        case .functionDecl(let function) where function.name.text == "callAsFunction":
            return overrides + [.callAsFunction]
        default:
            return overrides
        }
    }

    /// The name of `member` when it overrides one: a function's, or its
    /// operator's, a variable's, `init` or `subscript`; nil when it
    /// overrides none.
    static func overriddenName(_ member: DeclSyntax) -> String? {
        guard let modifiers = member.asProtocol(WithModifiersSyntax.self)?.modifiers,
            modifiers.contains(where: { $0.name.tokenKind == .keyword(.override) })
        else {
            return nil
        }
        switch member.as(DeclSyntaxEnum.self) {
        case .functionDecl(let function):
            return Self.name(function.name) ?? function.name.text
        case .variableDecl(let variable):
            return Self.identifiers(in: Syntax(variable.bindings)).first ?? ""
        case .initializerDecl:
            return "init"
        case .subscriptDecl:
            return "subscript"
        default:
            return ""
        }
    }

    /// True when a function's name is an operator, as `==` is.
    static func isOperator(_ name: TokenSyntax) -> Bool {
        switch name.tokenKind {
        case .binaryOperator, .prefixOperator, .postfixOperator:
            true
        default:
            false
        }
    }

    /// The last component of the type an extension extends, as
    /// `NamedDeclaration.extended` says: `Bar` for `Foo.Bar`, and `Array`
    /// or `Dictionary` for `[Int]` and `[String: Int]`.
    static func extendedName(_ type: TypeSyntax) -> String? {
        switch type.as(TypeSyntaxEnum.self) {
        case .arrayType:
            "Array"
        case .dictionaryType:
            "Dictionary"
        default:
            Self.lastName(of: type)
        }
    }

    // MARK: Type headers

    /// Every type under `node`, at any depth, and every extension, as
    /// `TestDeclarations.typeHeaders` says (row 64).
    static func typeHeaders(in node: Syntax) -> [TypeHeader] {
        let own = Self.typeHeader(node).map { [$0] } ?? []
        return own + node.children(viewMode: .sourceAccurate).flatMap(Self.typeHeaders(in:))
    }

    /// The type that `node` declares or extends, or nil when it is no such
    /// declaration.
    static func typeHeader(_ node: Syntax) -> TypeHeader? {
        switch node.as(SyntaxEnum.self) {
        case .structDecl(let type):
            Self.typeHeader(.type, type.name, type.inheritanceClause)
        case .enumDecl(let type):
            Self.typeHeader(.type, type.name, type.inheritanceClause)
        case .actorDecl(let type):
            Self.typeHeader(.type, type.name, type.inheritanceClause)
        case .protocolDecl(let type):
            Self.typeHeader(.type, type.name, type.inheritanceClause)
        case .classDecl(let type):
            Self.typeHeader(.class, type.name, type.inheritanceClause)
        case .extensionDecl(let type):
            Self.extendedName(type.extendedType).map { name in
                TypeHeader(kind: .extension, name: name, inherits: Self.inheritedNames(type.inheritanceClause))
            }
        default:
            nil
        }
    }

    /// The header of a type of `kind` named `name`, or nil when the name is
    /// missing.
    static func typeHeader(_ kind: TypeHeader.Kind, _ name: TokenSyntax, _ clause: InheritanceClauseSyntax?) -> TypeHeader? {
        Self.name(name).map { name in
            TypeHeader(kind: kind, name: name, inherits: Self.inheritedNames(clause))
        }
    }

    /// The last components of the types `clause` names, as
    /// `TypeHeader.inherits` says.
    static func inheritedNames(_ clause: InheritanceClauseSyntax?) -> [String] {
        clause?.inheritedTypes.flatMap { inherited in
            Self.inheritedNames(inherited.type)
        } ?? []
    }

    /// The last components of the types that `type`, an entry of an
    /// inheritance clause, names: each of a composition's, none of a
    /// suppressed one's, and an attributed one's type's.
    static func inheritedNames(_ type: TypeSyntax) -> [String] {
        switch type.as(TypeSyntaxEnum.self) {
        case .compositionType(let composition):
            composition.elements.flatMap { Self.inheritedNames($0.type) }
        case .attributedType(let attributed):
            Self.inheritedNames(attributed.baseType)
        case .suppressedType:
            []
        default:
            Self.lastName(of: type).map { [$0] } ?? []
        }
    }

    /// The names `declaration` declares, as `NamedDeclaration.names` says.
    static func declaredNames(_ declaration: DeclSyntax) -> [String] {
        guard let extended = declaration.as(ExtensionDeclSyntax.self) else {
            return Self.memberNames(declaration)
        }
        let members = Self.members(of: extended.memberBlock.members)
        let names = members.flatMap(Self.memberNames)
        let type = Self.typeName(declaredBy: declaration).map { [$0] } ?? []
        let initializes = members.contains { member in
            member.is(InitializerDeclSyntax.self)
        }
        return Self.removingRepeats(names + (initializes ? type : []))
    }

    /// The identifiers under `node`, in source order, each spelled as
    /// `name(_:)` spells it.
    static func identifiers(in node: Syntax) -> [String] {
        node.tokens(viewMode: .sourceAccurate).filter { token in
            guard case .identifier = token.tokenKind else {
                return false
            }
            return true
        }.compactMap(Self.name)
    }

    /// The members of a type's body, those in `#if` blocks included.
    static func members(of list: MemberBlockItemListSyntax) -> [DeclSyntax] {
        list.flatMap { item -> [DeclSyntax] in
            guard let block = item.decl.as(IfConfigDeclSyntax.self) else {
                return [item.decl]
            }
            return block.clauses.compactMap { clause in
                clause.elements?.as(MemberBlockItemListSyntax.self)
            }.flatMap(Self.members(of:))
        }
    }

    /// The names a declaration that is no extension declares: a type's, a
    /// function's, a type alias's, and the variables' of a `let` or `var`.
    /// An operator's, a precedence group's and an operator function's name
    /// is no identifier, and is left out, and so is `_`, which names
    /// nothing.
    static func memberNames(_ declaration: DeclSyntax) -> [String] {
        if let named = declaration.asProtocol(NamedDeclSyntax.self) {
            return Self.identifiers(in: Syntax(named.name)).filter { _ in
                !declaration.is(PrecedenceGroupDeclSyntax.self)
            }
        }
        if let variables = declaration.as(VariableDeclSyntax.self) {
            return variables.bindings.flatMap { binding in
                Self.identifiers(in: Syntax(binding.pattern))
            }
        }
        return []
    }

    // MARK: Path macros

    /// The macros under `node` that give the file's own path, as
    /// `TestDeclarations.pathMacros` says: `#filePath` and `#file`, but for a
    /// parameter's default value and an argument labelled `file` or
    /// `filePath` (row 83).
    static func pathMacros(in node: Syntax) -> [String] {
        let macros = Self.pathMacroNodes(in: node).filter { macro in
            !Self.passesSourceLocationOn(macro)
        }.map { macro in
            "#" + macro.macroName.text
        }
        return Self.removingRepeats(macros)
    }

    /// Every `#filePath` and `#file` under `node`, in source order.
    static func pathMacroNodes(in node: Syntax) -> [MacroExpansionExprSyntax] {
        if let macro = node.as(MacroExpansionExprSyntax.self), ["filePath", "file"].contains(macro.macroName.text) {
            return [macro]
        }
        return node.children(viewMode: .sourceAccurate).flatMap(Self.pathMacroNodes(in:))
    }

    /// True when `macro` only passes a source location on: as a parameter's
    /// default value, or as an argument labelled `file` or `filePath`; not
    /// as `filePath:` in a call that makes a URL (row 90).
    static func passesSourceLocationOn(_ macro: MacroExpansionExprSyntax) -> Bool {
        if let initializer = macro.parent?.as(InitializerClauseSyntax.self) {
            return initializer.parent?.is(FunctionParameterSyntax.self) == true
                || initializer.parent?.is(EnumCaseParameterSyntax.self) == true
        }
        guard let argument = macro.parent?.as(LabeledExprSyntax.self), let label = argument.label?.text else {
            return false
        }
        let call = argument.parent?.parent?.as(FunctionCallExprSyntax.self)
        let makesURL = label == "filePath" && call.map(Self.makesURL) == true
        return ["file", "filePath"].contains(label) && !makesURL
    }

    /// True when `call` makes a URL, whose argument `filePath:` is a path to
    /// read from (row 90): `URL(…)`, also as `Foundation.URL(…)`,
    /// `URL.init(…)`, or `.init(…)` where the type is inferred. `.init(…)` of
    /// any other type, as `FilePath.init(…)`, isn't.
    static func makesURL(_ call: FunctionCallExprSyntax) -> Bool {
        Self.namesURL(call.calledExpression)
    }

    /// True when `expression` names the type `URL`, `Foundation.URL`, its
    /// initializer, or an initializer whose type is inferred.
    static func namesURL(_ expression: ExprSyntax) -> Bool {
        if let reference = expression.as(DeclReferenceExprSyntax.self) {
            return reference.baseName.text == "URL"
        }
        guard let member = expression.as(MemberAccessExprSyntax.self) else {
            return false
        }
        guard member.declName.baseName.text == "init" else {
            return member.declName.baseName.text == "URL"
        }
        return member.base.map(Self.namesURL) ?? true
    }

    // MARK: Counting tests

    /// How many tests each top-level type declares, for the types that
    /// declare some (row 63).
    static func testCounts(in declarations: [DeclSyntax], of file: XCTestFile) -> [String: Int] {
        let counts = declarations.compactMap { declaration -> (String, Int)? in
            guard let type = Self.typeName(declaredBy: declaration) else {
                return nil
            }
            let count = Self.testCount(in: Syntax(declaration), of: file)
            return count > 0 ? (type, count) : nil
        }
        return Dictionary(counts, uniquingKeysWith: +)
    }

    /// How many test functions the node holds: functions marked `@Test`,
    /// and the methods XCTest runs in a test case of `file`. A function
    /// inside a function's body is not counted.
    static func testCount(in node: Syntax, of file: XCTestFile) -> Int {
        guard let function = node.as(FunctionDeclSyntax.self) else {
            return node.children(viewMode: .sourceAccurate).reduce(0) { count, child in
                count + Self.testCount(in: child, of: file)
            }
        }
        return Self.isTest(function.attributes) || Self.isXCTestMethod(function, in: file) ? 1 : 0
    }

    // MARK: Naming tests

    /// The tests the node holds, as `TestDeclarations.tests` names them (row
    /// 66), reached as `testCount(in:of:)` reaches them. A test whose path
    /// can't be named, as in an extension of `[A]`, is left out.
    static func testNames(in node: Syntax, of file: XCTestFile) -> [String] {
        guard let function = node.as(FunctionDeclSyntax.self) else {
            return node.children(viewMode: .sourceAccurate).flatMap { child in
                Self.testNames(in: child, of: file)
            }
        }
        guard !Self.isTest(function.attributes) else {
            return Self.swiftTestingName(of: function).map { [$0] } ?? []
        }
        guard Self.isXCTestMethod(function, in: file),
            let name = Self.testFunctionName(function.name),
            let path = Self.suitePath(of: Syntax(function))
        else {
            return []
        }
        return [(path + [name]).joined(separator: "/")]
    }

    // MARK: Tags

    /// The tags of the suites and tests the node holds, as
    /// `TestDeclarations.tags` says (row 38). A name that two declarations
    /// share, as a suite and its extension may, holds the tags of both.
    static func tags(in node: Syntax) -> [String: [String]] {
        let tagged = Self.taggedDeclarations(in: node)
        return tagged.reduce(into: [String: [String]]()) { tags, declaration in
            let known = tags[declaration.name] ?? []
            tags[declaration.name] = known + declaration.tags.filter { !known.contains($0) }
        }
    }

    /// The suites and tests the node holds that `.tags(...)` gives tags, in
    /// source order, each by its name as `TestDeclarations.tests` names it.
    static func taggedDeclarations(in node: Syntax) -> [(name: String, tags: [String])] {
        let own = Self.taggedDeclaration(node).map { [$0] } ?? []
        return own + node.children(viewMode: .sourceAccurate).flatMap { child in
            Self.taggedDeclarations(in: child)
        }
    }

    /// The node's name and tags, when it is a `@Test` function or a
    /// `@Suite` type whose attribute gives it tags.
    static func taggedDeclaration(_ node: Syntax) -> (name: String, tags: [String])? {
        let named: (attributes: AttributeListSyntax, attribute: String, name: String?)? = switch node.as(DeclSyntax.self)?.as(DeclSyntaxEnum.self) {
        case .functionDecl(let function)?:
            (function.attributes, "Test", Self.swiftTestingName(of: function))
        case .structDecl(let type)?:
            (type.attributes, "Suite", Self.suiteName(of: node, named: type.name))
        case .classDecl(let type)?:
            (type.attributes, "Suite", Self.suiteName(of: node, named: type.name))
        case .enumDecl(let type)?:
            (type.attributes, "Suite", Self.suiteName(of: node, named: type.name))
        case .actorDecl(let type)?:
            (type.attributes, "Suite", Self.suiteName(of: node, named: type.name))
        default:
            nil
        }
        guard let named, let name = named.name else {
            return nil
        }
        let tags = Self.tags(in: named.attributes, of: named.attribute)
        return tags.isEmpty ? nil : (name, tags)
    }

    /// A `@Test` function's name as `TestDeclarations.tests` names it, or nil
    /// when its path can't be named.
    static func swiftTestingName(of function: FunctionDeclSyntax) -> String? {
        guard let name = Self.testFunctionName(function.name), let path = Self.suitePath(of: Syntax(function)) else {
            return nil
        }
        let labels = function.signature.parameterClause.parameters.map { parameter in
            (Self.name(parameter.firstName) ?? parameter.firstName.text) + ":"
        }
        return (path + ["\(name)(\(labels.joined()))"]).joined(separator: "/")
    }

    /// A type's path, as a suite's in `TestDeclarations.tests`, or nil when
    /// it can't be named.
    static func suiteName(of node: Syntax, named token: TokenSyntax) -> String? {
        guard let name = Self.name(token), let path = Self.suitePath(of: node) else {
            return nil
        }
        return (path + [name]).joined(separator: "/")
    }

    /// The tags that `.tags(...)` gives in the attributes named `attribute`,
    /// `Test` or `Suite`, in order, without repeats.
    static func tags(in attributes: AttributeListSyntax, of attribute: String) -> [String] {
        let arguments = attributes.flatMap { element -> [LabeledExprSyntax] in
            guard case .attribute(let found) = element,
                Self.attributeName(found) == attribute,
                let list = found.arguments?.as(LabeledExprListSyntax.self)
            else {
                return []
            }
            return Array(list)
        }
        let tags = arguments.flatMap { argument -> [String] in
            guard let call = argument.expression.as(FunctionCallExprSyntax.self),
                let callee = call.calledExpression.as(MemberAccessExprSyntax.self),
                callee.base == nil,
                callee.declName.baseName.text == "tags"
            else {
                return []
            }
            return call.arguments.compactMap { tag in
                Self.tagName(tag.expression)
            }
        }
        return Self.removingRepeats(tags)
    }

    /// A tag's name as `.tags(...)` writes it, without the leading dot:
    /// `smoke` for `.smoke` and for `Tag.smoke`, `Area.parsing` for
    /// `Tag.Area.parsing`; nil for an expression that is no such path, as a
    /// variable or a call.
    static func tagName(_ expression: ExprSyntax) -> String? {
        guard let member = expression.as(MemberAccessExprSyntax.self),
            let path = Self.tagPath(member),
            path.allSatisfy(TestName.isPlain)
        else {
            return nil
        }
        return path.joined(separator: ".")
    }

    /// The names of a member access after its leading dot, or after the
    /// `Tag` it starts with: `["smoke"]` for `.smoke` and `Tag.smoke`; nil
    /// for one that starts with anything else.
    static func tagPath(_ member: MemberAccessExprSyntax) -> [String]? {
        let name = member.declName.baseName.text
        guard let base = member.base else {
            return [name]
        }
        if let reference = base.as(DeclReferenceExprSyntax.self) {
            return reference.baseName.text == "Tag" ? [name] : nil
        }
        return base.as(MemberAccessExprSyntax.self).flatMap(Self.tagPath).map { $0 + [name] }
    }

    /// The names of the types around the node, outermost first, with an
    /// extension's extended type by its path: `["OutputTests", "Inner"]`
    /// for a member of `extension OutputTests.Inner`. Nil when one has no
    /// path, as `extension [A]` has none.
    static func suitePath(of node: Syntax) -> [String]? {
        guard let parent = node.parent else {
            return []
        }
        guard let outer = Self.suitePath(of: parent) else {
            return nil
        }
        let declaration = parent.as(DeclSyntax.self)
        let own: [String]? = switch declaration?.as(DeclSyntaxEnum.self) {
        case .structDecl(let type)?:
            Self.name(type.name).map { [$0] }
        case .classDecl(let type)?:
            Self.name(type.name).map { [$0] }
        case .enumDecl(let type)?:
            Self.name(type.name).map { [$0] }
        case .actorDecl(let type)?:
            Self.name(type.name).map { [$0] }
        case .extensionDecl(let type)?:
            Self.typePath(of: type.extendedType)
        default:
            []
        }
        return own.map { outer + $0 }
    }

    /// The names a type is written with, `["A", "B"]` for `A.B`, or nil for
    /// one that isn't a path of names, such as `[A]`.
    static func typePath(of type: TypeSyntax) -> [String]? {
        switch type.as(TypeSyntaxEnum.self) {
        case .identifierType(let identifier):
            Self.name(identifier.name).map { [$0] }
        case .memberType(let member):
            Self.typePath(of: member.baseType).flatMap { base in
                Self.name(member.name).map { base + [$0] }
            }
        default:
            nil
        }
    }

    /// How many methods the node holds that XCTest would run in a test
    /// case, as `isXCTestMethod(_:)` says, whether or not it is one.
    static func xcTestMethodCount(in node: Syntax) -> Int {
        guard let function = node.as(FunctionDeclSyntax.self) else {
            return node.children(viewMode: .sourceAccurate).map(Self.xcTestMethodCount(in:)).reduce(0, +)
        }
        return Self.isXCTestMethod(function) ? 1 : 0
    }

    /// True for a method that XCTest runs in a test case of `file`, as
    /// `XCTestCases` decides (row 71).
    static func isXCTestMethod(_ function: FunctionDeclSyntax, in file: XCTestFile) -> Bool {
        guard Self.isXCTestMethod(function), let type = Self.nearestType(of: Syntax(function)) else {
            return false
        }
        return file.isTestCase(type)
    }

    /// True for a method that XCTest would run in a test case: `test…()`, a
    /// name that starts with `test` and no parameters, neither `static` nor
    /// `class`, in a class or an extension (row 70). A struct's, an enum's
    /// or a protocol's `test…()` is a helper's, and so is a free or a local
    /// function's without `@Test`.
    static func isXCTestMethod(_ function: FunctionDeclSyntax) -> Bool {
        let named = Self.name(function.name)?.hasPrefix("test") ?? false
        let typeMethod = function.modifiers.contains { modifier in
            ["static", "class"].contains(modifier.name.text)
        }
        let noParameters = function.signature.parameterClause.parameters.isEmpty
        return named && noParameters && !typeMethod && Self.nearestType(of: Syntax(function)) != nil
    }

    /// The class or extension whose member the node is, the nearest type
    /// around it; nil when another type, a function's, a closure's or an
    /// accessor's body comes first, or no type.
    static func nearestType(of node: Syntax) -> Syntax? {
        guard let parent = node.parent else {
            return nil
        }
        if parent.is(ClassDeclSyntax.self) || parent.is(ExtensionDeclSyntax.self) {
            return parent
        }
        let boundary = parent.isProtocol(DeclGroupSyntax.self) || parent.is(CodeBlockSyntax.self)
            || parent.is(ClosureExprSyntax.self) || parent.is(AccessorBlockSyntax.self)
        return boundary ? nil : Self.nearestType(of: parent)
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
        return Self.testFunctionName(function.name)
    }

    /// True when the node, or any node inside it, declares a test: an `@Test`
    /// or `@Suite` attribute, a type that inherits from or extends
    /// `XCTestCase`, a test case of `file`, or a method that XCTest runs in
    /// one.
    static func declaresTests(_ node: Syntax, in file: XCTestFile) -> Bool {
        let inside = node.children(viewMode: .sourceAccurate).contains { child in
            Self.declaresTests(child, in: file)
        }
        return Self.isTestDeclaration(node, in: file) || inside
    }

    /// True when the node itself declares a test, as
    /// `declaresTests(_:in:)` lists.
    static func isTestDeclaration(_ node: Syntax, in file: XCTestFile) -> Bool {
        switch node.as(SyntaxEnum.self) {
        case .attribute(let attribute):
            ["Test", "Suite"].contains(Self.attributeName(attribute))
        case .inheritedType(let inherited):
            Self.lastName(of: inherited.type) == "XCTestCase"
        case .classDecl:
            file.isTestCase(node)
        case .extensionDecl(let type):
            Self.lastName(of: type.extendedType) == "XCTestCase"
        case .functionDecl(let function):
            Self.isXCTestMethod(function, in: file)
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
    static func declaresHelpers(_ declarations: [DeclSyntax], in file: XCTestFile) -> Bool {
        let suites = declarations.filter { declaration in
            Self.holdsTests(declaration, in: file)
        }
        let suiteNames = Set(suites.compactMap(Self.typeName(declaredBy:)))
        return declarations.contains { declaration in
            Self.isHelper(declaration, besides: suiteNames, in: file)
        }
    }

    /// True when a top-level declaration is one that other files can use and
    /// that holds no tests: no `import`, no freestanding macro such as
    /// `#warning`, nothing `private` or `fileprivate`, and no extension of
    /// one of `suites`, the file's types that hold tests.
    static func isHelper(_ declaration: DeclSyntax, besides suites: Set<String>, in file: XCTestFile) -> Bool {
        guard Self.isUsable(declaration), !Self.isPrivate(declaration), !Self.holdsTests(declaration, in: file) else {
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

    /// True when a declaration holds a test, as `declaresTests(_:in:)`
    /// finds one.
    static func holdsTests(_ declaration: DeclSyntax, in file: XCTestFile) -> Bool {
        Self.containsTests(Syntax(declaration), in: file)
    }

    /// True when the node, or any node inside it, declares a test, as
    /// `declaresTests(_:in:)` finds one, but for `extension XCTestCase`: its
    /// members are no tests, and every test case may call them.
    static func containsTests(_ node: Syntax, in file: XCTestFile) -> Bool {
        let declares = Self.isTestDeclaration(node, in: file) && !node.is(ExtensionDeclSyntax.self)
        let inside = node.children(viewMode: .sourceAccurate).contains { child in
            Self.containsTests(child, in: file)
        }
        return declares || inside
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

    /// The name a token spells, as `TestName.spelled(_:)` spells it, or
    /// nil for a token that is no name, or that the parser found missing, as
    /// in a `struct` with no name.
    static func name(_ token: TokenSyntax) -> String? {
        guard token.presence == .present, let identifier = token.identifier else {
            return nil
        }
        return TestName.spelled(identifier.name)
    }

    /// The name of a test function that a token spells, as
    /// `TestName.spelledAsMember(_:)` spells it in a test's ID (row 34).
    static func testFunctionName(_ token: TokenSyntax) -> String? {
        guard token.presence == .present, let identifier = token.identifier else {
            return nil
        }
        return TestName.spelledAsMember(identifier.name)
    }

    /// The items in their order, each kept where it first occurs.
    static func removingRepeats<Item: Equatable>(_ items: [Item]) -> [Item] {
        items.reduce(into: []) { kept, item in
            guard !kept.contains(item) else {
                return
            }
            kept.append(item)
        }
    }
}


extension SyntaxScanner {
    /// A file's top-level classes that inherit a type and its top-level
    /// extensions, as XCTest may run their methods, and which of them are
    /// test cases (row 71).
    struct XCTestFile {
        init(declarations: [DeclSyntax], xcTestCases: XCTestCases) {
            let types = declarations.compactMap(Self.type(declaredBy:))
            let classes = types.compactMap { type in
                type.superclass.map { superclass in
                    (type.name, superclass)
                }
            }
            self.types = types
            self.classes = Dictionary(classes) { first, _ in
                first
            }
            self.xcTestCases = xcTestCases
            self.testCases = xcTestCases.testCases(among: self.classes)
        }

        /// The name and superclass of a declaration that `xcTestTypes`
        /// lists: a class that inherits a type, or an extension of anything
        /// but `XCTestCase`; nil for any other.
        static func type(declaredBy declaration: DeclSyntax) -> (name: String, superclass: String?, node: DeclSyntax)? {
            if let type = declaration.as(ClassDeclSyntax.self) {
                Self.type(of: type, declaredBy: declaration)
            } else if let type = declaration.as(ExtensionDeclSyntax.self) {
                Self.type(of: type, declaredBy: declaration)
            } else {
                nil
            }
        }

        /// The name and superclass of a class that inherits a type; nil for
        /// one that inherits none.
        static func type(of type: ClassDeclSyntax, declaredBy declaration: DeclSyntax) -> (name: String, superclass: String?, node: DeclSyntax)? {
            guard let superclass = SyntaxScanner.superclass(of: type), let name = SyntaxScanner.name(type.name) else {
                return nil
            }
            return (name, superclass, declaration)
        }

        /// The name of the type an extension extends; nil for an extension
        /// of `XCTestCase`.
        static func type(of type: ExtensionDeclSyntax, declaredBy declaration: DeclSyntax) -> (name: String, superclass: String?, node: DeclSyntax)? {
            guard let name = SyntaxScanner.rootName(of: type.extendedType), name != "XCTestCase" else {
                return nil
            }
            return (name, nil, declaration)
        }

        /// True when `node`, a class or an extension at any depth, is a test
        /// case.
        func isTestCase(_ node: Syntax) -> Bool {
            guard let type = node.as(ClassDeclSyntax.self) else {
                return self.isTestCase(extension: node.as(ExtensionDeclSyntax.self))
            }
            return self.isTestCase(class: type)
        }

        /// True when the class is a test case: it inherits a type, and the
        /// file or the map's `xcTestCases` makes it one.
        func isTestCase(class type: ClassDeclSyntax) -> Bool {
            guard let superclass = SyntaxScanner.superclass(of: type), let name = SyntaxScanner.name(type.name) else {
                return false
            }
            return self.testCases.contains(name)
                || self.xcTestCases.isTestCase(named: name, inheriting: superclass, given: self.testCases)
        }

        /// True when the node is an extension of a test case.
        func isTestCase(extension type: ExtensionDeclSyntax?) -> Bool {
            guard let type, let name = SyntaxScanner.rootName(of: type.extendedType) else {
                return false
            }
            return self.xcTestCases.isTestCase(extending: name, given: self.testCases)
        }

        /// The file's classes and extensions, once each by name, with the
        /// methods XCTest would run in each, as `count` counts them.
        func types(_ count: (Syntax) -> Int) -> [XCTestType] {
            var seen: Set<String> = []
            let names = self.types.map(\.name).filter { name in
                seen.insert(name).inserted
            }
            return names.map { name in
                let declared = self.types.filter { type in
                    type.name == name
                }
                let methods = declared.map { type in
                    count(Syntax(type.node))
                }
                let superclass = self.classes[name]
                let isTestCase = if superclass == nil {
                    self.xcTestCases.isTestCase(extending: name, given: self.testCases)
                } else {
                    self.testCases.contains(name)
                }
                return XCTestType(name: name, superclass: superclass, testMethods: methods.reduce(0, +), isTestCase: isTestCase)
            }
        }

        let types: [(name: String, superclass: String?, node: DeclSyntax)]
        let classes: [String: String]
        let xcTestCases: XCTestCases
        let testCases: Set<String>
    }

    /// The first type a class inherits, the last component of its name, or
    /// nil when it inherits none.
    static func superclass(of type: ClassDeclSyntax) -> String? {
        type.inheritanceClause?.inheritedTypes.first.flatMap { inherited in
            Self.lastName(of: inherited.type)
        }
    }
}


extension SyntaxScanner: CodeShapeScanning {
    /// The shape of `source`'s code (row 62): every node of its syntax tree
    /// in order, a token by its kind and text, as a binary or a prefix
    /// operator, and any other node by its kind, which shows how the parser
    /// read the tokens, as a call or a statement of its own. Comments and
    /// white space are trivia, and no part of it.
    public static func codeShape(of source: String) -> CodeShape {
        let tree = Self.parse(source)
        let converter = SourceLocationConverter(fileName: "", tree: tree)
        let nodes = Self.nodes(in: Syntax(tree))
        let elements = nodes.map { node in
            let text = node.as(TokenSyntax.self).map { token in
                "\(token.tokenKind)"
            } ?? "\(node.kind)"
            let location = node.startLocation(converter: converter)
            return CodeShape.Element(text, line: location.line, column: location.column)
        }
        let tokens = tree.tokens(viewMode: .sourceAccurate).map(\.text)
        return CodeShape(elements: elements, usesPositions: CodeShape.usesPositions(tokens))
    }

    /// `node` and every node under it, in the order of the source.
    static func nodes(in node: Syntax) -> [Syntax] {
        [node] + node.children(viewMode: .sourceAccurate).flatMap(Self.nodes(in:))
    }
}
