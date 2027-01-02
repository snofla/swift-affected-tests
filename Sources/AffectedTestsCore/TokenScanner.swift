import Foundation

/// A tolerant scanner that reads tokens, with no parser and no regular
/// expressions. It blanks comments and string literals, then looks at the
/// tokens and the brace depth. Good enough to correlate imports and top-level
/// test containers; not a compiler.
public struct TokenScanner: SourceScanning, Sendable {
    /// A file's tokens, line by line, with its comments and string literals
    /// blanked.
    public struct Tokens: Sendable {
        init(lines: [[String]]) {
            self.lines = lines
        }

        public let lines: [[String]]
    }

    // MARK: Naming tests

    /// A scope that a `{` opens: a type's or an extension's body, with the
    /// keyword that declares it and the names of its path, or any other.
    enum Scope {
        case type(keyword: String, path: [String])
        case other
    }

    public init() {}

    public static func parse(_ source: String) -> Tokens {
        let code = Self.stripCommentsAndStrings(source)
        let lines = code.split(separator: "\n", omittingEmptySubsequences: false).map { line in
            Self.tokenize(String(line))
        }
        return Tokens(lines: lines)
    }

    public static func imports(in source: Tokens) -> Set<String> {
        let modules = source.lines.compactMap(Self.importedModule(inTokens:))
        return Set(modules)
    }

    public static func testDeclarations(in source: Tokens) -> TestDeclarations {
        Self.testDeclarations(in: source, xcTestCases: .none)
    }

    public static func testDeclarations(in source: Tokens, xcTestCases: XCTestCases) -> TestDeclarations {
        let tokens = Array(source.lines.joined())
        return Self.testDeclarations(inTokens: tokens, xcTestCases: xcTestCases)
    }

    // MARK: Declarations

    /// The top-level types and the tests that tokens declare, with the
    /// classes that `xcTestCases` names as test cases.
    static func testDeclarations(inTokens tokens: [String], xcTestCases: XCTestCases = .none) -> TestDeclarations {
        let file = XCTestFile(tokens: tokens, xcTestCases: xcTestCases)
        var topLevelTypes: [String] = []
        var freeTestFunctions: [String] = []
        var declaresTests = false
        var depth = 0
        var pendingTestAttribute = false
        // The top-level type whose body the tokens are in, its keyword,
        // whether it is a test case, the `@Test` that waits for its function
        // there, the tests each type declares, and the methods XCTest would
        // run in each class or extension.
        var currentType: String?
        var currentKeyword: String?
        var currentIsTestCase = false
        var pendingMemberTest = false
        var testCounts: [String: Int] = [:]
        var testMethods: [String: Int] = [:]
        for index in tokens.indices {
            let token = tokens[index]
            let previous = Self.token(at: index - 1, in: tokens)
            let next = Self.token(at: index + 1, in: tokens)
            let attribute = Self.attributeName(at: index, in: tokens)
            switch token {
            case "{":
                depth += 1
            case "}":
                depth = max(0, depth - 1)
                currentType = depth == 0 ? nil : currentType
                currentKeyword = depth == 0 ? nil : currentKeyword
                currentIsTestCase = depth == 0 ? false : currentIsTestCase
            case "@" where attribute == "Test" && depth == 0:
                declaresTests = true
                pendingTestAttribute = true
            case "@" where attribute == "Test":
                declaresTests = true
                pendingMemberTest = true
            case "@" where attribute == "Suite":
                declaresTests = true
            case "XCTestCase" where Self.isInheritedOrExtended(at: index, in: tokens):
                declaresTests = true
            case "func" where depth == 0 && pendingTestAttribute:
                // A free function marked `@Test`, when it has a name.
                if Self.isIdentifier(next) {
                    Self.appendNew(Self.testFunctionName(next), to: &freeTestFunctions)
                }
                pendingTestAttribute = false
            case "func" where depth > 0:
                // A function in a type, which is a test when marked `@Test`
                // or when XCTest runs it: a method it would run, in a test
                // case.
                let method = Self.isXCTestMethod(at: index, in: tokens, inTypeDeclaredBy: currentKeyword)
                let xcTest = method && currentIsTestCase
                declaresTests = declaresTests || xcTest
                let isTest = pendingMemberTest || xcTest
                if isTest, let type = currentType {
                    testCounts[type, default: 0] += 1
                }
                if method, let type = currentType {
                    testMethods[type, default: 0] += 1
                }
                pendingMemberTest = false
            case _ where previous == ".":
                // A member's name, which may spell a keyword, as in
                // `Kind.class`.
                break
            case _ where depth == 0 && TokenRules.typeKeywords.contains(token) && !TokenRules.typeKeywords.contains(next):
                // A top-level type or extension.
                // - `class func` and `class var` can't occur at depth 0.
                let name = Self.spelledName(next)
                Self.appendNew(name, to: &topLevelTypes)
                currentType = name
                currentKeyword = token
                currentIsTestCase = file.isTestCase(token, name)
                // A test case declares tests, with or without methods yet.
                declaresTests = declaresTests || (token == "class" && currentIsTestCase)
                pendingTestAttribute = false
            case _ where depth == 0 && TokenRules.typeKeywords.contains(token):
                // Two type keywords in a row, which name no type.
                pendingTestAttribute = false
            default:
                break
            }
        }
        return TestDeclarations(
            topLevelTypes: topLevelTypes,
            freeTestFunctions: freeTestFunctions,
            declaresTests: declaresTests,
            declaresHelpers: Self.declaresHelpers(inTokens: tokens, file: file),
            testCounts: testCounts,
            xcTestTypes: file.types(testMethods: testMethods),
            pathMacros: Self.pathMacros(inTokens: tokens),
            declarations: Self.namedDeclarations(inTokens: tokens),
            typeHeaders: Self.typeHeaders(inTokens: tokens),
            tests: Self.testNames(inTokens: tokens, file: file),
            tags: Self.tags(inTokens: tokens, file: file)
        )
    }

    /// The tests that tokens declare, as `TestDeclarations.tests` names them
    /// (row 66): a function marked `@Test` in the bodies of types only, or
    /// at the top level, and a method XCTest runs in a top-level test case
    /// of `file`. One in a function's or a property's body is left out.
    static func testNames(inTokens tokens: [String], file: XCTestFile) -> [String] {
        var names: [String] = []
        var scopes: [Scope] = []
        var pendingType: Scope? = nil
        var pendingTest = false
        var index = tokens.startIndex
        while index < tokens.endIndex {
            let token = tokens[index]
            let previous = Self.token(at: index - 1, in: tokens)
            switch token {
            case "{":
                scopes.append(pendingType ?? .other)
                pendingType = nil
                pendingTest = false
            case "}":
                scopes = scopes.dropLast()
                pendingTest = false
            case "@" where Self.attributeName(at: index, in: tokens) == "Test":
                pendingTest = true
                // Past the attribute's arguments, whose closures open no
                // scope of the declaration.
                index = Self.closingIndex(ofParenthesisAt: index + 2, in: tokens) ?? index
            case "func":
                let test = Self.testName(ofFunctionAt: index, in: tokens, scopes: scopes, marked: pendingTest, file: file)
                if let test, !names.contains(test) {
                    names.append(test)
                }
                pendingTest = false
            case _ where previous != "." && TokenRules.typeKeywords.contains(token):
                pendingType = Self.typeScope(declaredAt: index, in: tokens) ?? pendingType
            default:
                break
            }
            index += 1
        }
        return names
    }

    /// The tags of the suites and tests that tokens declare, as
    /// `TestDeclarations.tags` says (row 38): what `.tags(...)` gives in a
    /// `@Test(...)` before a function that `testNames(inTokens:file:)`
    /// names, or in a `@Suite(...)` before a type in the bodies of types
    /// only.
    static func tags(inTokens tokens: [String], file: XCTestFile) -> [String: [String]] {
        var tags: [String: [String]] = [:]
        var scopes: [Scope] = []
        var pendingType: Scope? = nil
        var pendingTags: [String] = []
        func record(_ name: String?) {
            guard let name, !pendingTags.isEmpty else {
                return
            }
            let known = tags[name] ?? []
            tags[name] = known + pendingTags.filter { !known.contains($0) }
        }
        var index = tokens.startIndex
        while index < tokens.endIndex {
            let token = tokens[index]
            let previous = Self.token(at: index - 1, in: tokens)
            switch token {
            case "{":
                if let type = pendingType {
                    record(Self.suiteName(of: scopes + [type]))
                }
                scopes.append(pendingType ?? .other)
                pendingType = nil
                pendingTags = []
            case "}":
                scopes = scopes.dropLast()
                pendingTags = []
            case "@" where ["Test", "Suite"].contains(Self.attributeName(at: index, in: tokens)):
                // An attribute that doesn't close, in code that doesn't
                // compile, holds what is left of the file.
                let close = Self.closingIndex(ofParenthesisAt: index + 2, in: tokens)
                if Self.token(at: index + 2, in: tokens) == "(" {
                    pendingTags += Self.tags(inTokens: tokens[(index + 3)..<(close ?? tokens.endIndex)])
                }
                index = close ?? index
            case "func":
                if !pendingTags.isEmpty {
                    record(Self.testName(ofFunctionAt: index, in: tokens, scopes: scopes, marked: true, file: file))
                }
                pendingTags = []
            case _ where previous != "." && TokenRules.typeKeywords.contains(token):
                pendingType = Self.typeScope(declaredAt: index, in: tokens) ?? pendingType
            default:
                break
            }
            index += 1
        }
        return tags
    }

    /// The path of the innermost of `scopes`, a suite's name as
    /// `TestDeclarations.tests` names it, or nil when one of them is no
    /// type's.
    static func suiteName(of scopes: [Scope]) -> String? {
        let paths = scopes.map { scope -> [String]? in
            guard case .type(_, let path) = scope else {
                return nil
            }
            return path
        }
        guard !paths.contains(where: { $0 == nil }) else {
            return nil
        }
        return paths.compactMap { $0 }.flatMap { $0 }.joined(separator: "/")
    }

    /// The tags that `.tags(...)` gives among an attribute's arguments, in
    /// order, without repeats: each argument that is a path of names, as
    /// `TestDeclarations.tags` spells it.
    static func tags(inTokens slice: ArraySlice<String>) -> [String] {
        let arguments = Array(slice)
        var tags: [String] = []
        var index = 0
        while index + 2 < arguments.count {
            let opensArgument = index == 0 || arguments[index - 1] == ","
            guard opensArgument, arguments[index] == ".", arguments[index + 1] == "tags", arguments[index + 2] == "(" else {
                index += 1
                continue
            }
            let close = Self.closingIndex(ofParenthesisAt: index + 2, in: arguments) ?? arguments.count
            for argument in arguments[(index + 3)..<close].split(separator: ",", omittingEmptySubsequences: false) {
                if let tag = Self.tagName(Array(argument)), !tags.contains(tag) {
                    tags.append(tag)
                }
            }
            index = close
        }
        return tags
    }

    /// A tag's name, as `TestDeclarations.tags` spells it, from the tokens of
    /// one argument of `.tags(...)`: `smoke` for `.smoke` and `Tag.smoke`,
    /// `Area.parsing` for `Tag.Area.parsing`; nil for any other argument,
    /// as a variable or a call.
    static func tagName(_ tokens: [String]) -> String? {
        guard tokens.first == "." || tokens.first == "Tag" else {
            return nil
        }
        let dotted = tokens.first == "." ? tokens : ["."] + tokens
        let names = stride(from: 1, to: dotted.count, by: 2).map { dotted[$0] }
        let dots = stride(from: 0, to: dotted.count, by: 2).map { dotted[$0] }
        guard dotted.count % 2 == 0, dots.allSatisfy({ $0 == "." }), names.allSatisfy(TestName.isPlain) else {
            return nil
        }
        let path = names.first == "Tag" && tokens.first != "." ? Array(names.dropFirst()) : names
        return path.isEmpty ? nil : path.joined(separator: ".")
    }

    /// The name of the test that the `func` at `index` declares, in
    /// `scopes`, or nil when it declares none: when it isn't `marked` with
    /// `@Test` and isn't a method XCTest runs, or when a scope that is no
    /// type's holds it.
    static func testName(ofFunctionAt index: Int, in tokens: [String], scopes: [Scope], marked: Bool, file: XCTestFile) -> String? {
        let paths = scopes.map { scope -> [String]? in
            guard case .type(_, let path) = scope else {
                return nil
            }
            return path
        }
        let name = Self.token(at: index + 1, in: tokens)
        guard !paths.contains(where: { $0 == nil }), Self.isName(name) else {
            return nil
        }
        let path = paths.compactMap { $0 }.flatMap { $0 }
        let spelled = Self.testFunctionName(name)
        if marked {
            let labels = Self.argumentLabels(ofFunctionAt: index, in: tokens) ?? []
            let call = spelled + "(" + labels.map { $0 + ":" }.joined() + ")"
            return (path + [call]).joined(separator: "/")
        }
        guard scopes.count == 1, case .type(let keyword, let typePath) = scopes[0],
            file.isTestCase(keyword, typePath[0]),
            Self.isXCTestMethod(at: index, in: tokens, inTypeDeclaredBy: keyword)
        else {
            return nil
        }
        return (path + [spelled]).joined(separator: "/")
    }

    /// The name token of a test function as a test's ID spells it (row 34),
    /// as `TestName.spelledAsMember(_:)` spells the name without backticks:
    /// `` func `init`() `` is `` `init` ``, `` func `class`() `` is `class`.
    static func testFunctionName(_ token: String) -> String {
        TestName.spelledAsMember(Self.unquoted(token))
    }

    /// A name token as the facts spell it, as `TestName.spelled(_:)` spells
    /// the name without backticks: `` `class` `` is `class`, and
    /// `` `Output checks` `` stays as it is (row 95).
    static func spelledName(_ token: String) -> String {
        Self.isRawIdentifier(token) ? TestName.spelled(Self.unquoted(token)) : token
    }

    /// A token without the backticks of a raw identifier.
    static func unquoted(_ token: String) -> String {
        Self.isRawIdentifier(token) ? String(token.dropFirst().dropLast()) : token
    }

    /// The scope of the type or extension that the keyword at `index`
    /// declares, with the names of its path, or nil where the keyword
    /// declares none, as `class` in `class func` does.
    static func typeScope(declaredAt index: Int, in tokens: [String]) -> Scope? {
        let keyword = tokens[index]
        let name = Self.token(at: index + 1, in: tokens)
        guard Self.isName(name) else {
            return nil
        }
        var path = [Self.spelledName(name)]
        var next = index + 2
        while keyword == "extension", Self.token(at: next, in: tokens) == ".", Self.isName(Self.token(at: next + 1, in: tokens)) {
            path.append(Self.spelledName(tokens[next + 1]))
            next += 2
        }
        return .type(keyword: keyword, path: path)
    }

    /// The argument labels of the function declared at `index`, the first
    /// name of each parameter, `_` included; nil when no parameter clause
    /// follows its name and generic clause.
    static func argumentLabels(ofFunctionAt index: Int, in tokens: [String]) -> [String]? {
        var open = index + 2
        if Self.token(at: open, in: tokens) == "<" {
            var depth = 0
            while open < tokens.endIndex {
                depth += tokens[open] == "<" ? 1 : (tokens[open] == ">" ? -1 : 0)
                open += 1
                if depth == 0 {
                    break
                }
            }
        }
        guard Self.token(at: open, in: tokens) == "(", let close = Self.closingIndex(ofParenthesisAt: open, in: tokens) else {
            return nil
        }
        var labels: [String] = []
        var depth = 0
        var expectsLabel = true
        for position in (open + 1)..<close {
            let token = tokens[position]
            let arrow = token == ">" && Self.token(at: position - 1, in: tokens) == "-"
            switch token {
            case "(", "[", "{", "<":
                depth += 1
            case ")", "]", "}":
                depth -= 1
            case ">" where !arrow:
                depth -= 1
            case "," where depth == 0:
                expectsLabel = true
                continue
            default:
                break
            }
            if expectsLabel, depth == 0, Self.isName(token) || token == "_" {
                labels.append(Self.spelledName(token))
            }
            expectsLabel = false
        }
        return labels
    }

    /// The index of the `)` that closes the `(` at `index`, or nil when no
    /// `(` is there, or none closes it.
    static func closingIndex(ofParenthesisAt index: Int, in tokens: [String]) -> Int? {
        guard Self.token(at: index, in: tokens) == "(" else {
            return nil
        }
        var depth = 0
        for position in index..<tokens.endIndex {
            depth += tokens[position] == "(" ? 1 : (tokens[position] == ")" ? -1 : 0)
            if depth == 0 {
                return position
            }
        }
        return nil
    }

    /// True for a token that is a name: a raw identifier, or a letter or `_`
    /// first, then letters, digits and `_`, and no keyword that may stand
    /// where a declaration's name does, as `func` in `class func`.
    static func isName(_ token: String) -> Bool {
        guard !Self.isRawIdentifier(token) else {
            return true
        }
        guard let first = token.unicodeScalars.first, !CharacterSet.decimalDigits.contains(first) else {
            return false
        }
        let scalars = token.unicodeScalars.allSatisfy(TokenRules.isNameScalar)
        return scalars && token != "_" && !TokenRules.typeHeaderStops.contains(token) && !TokenRules.memberModifiers.contains(token)
    }

    /// Whether a token is a name that keeps its backticks, as `tokenize(_:)`
    /// gives `` `adds two numbers` `` (row 34).
    static func isRawIdentifier(_ token: String) -> Bool {
        token.count > 1 && token.hasPrefix("`") && token.hasSuffix("`")
    }

    // MARK: Following names

    /// The top-level declarations among `tokens` that other files can reach
    /// by a name, as `TestDeclarations.declarations` says (row 91). A
    /// declaration runs from its keyword, as `topLevelDeclarations(inTokens:file:)`
    /// finds it, to the next one's.
    static func namedDeclarations(inTokens tokens: [String]) -> [NamedDeclaration] {
        var depth = 0
        var starts: [Int] = []
        for index in tokens.indices {
            let token = tokens[index]
            let previous = Self.token(at: index - 1, in: tokens)
            depth = max(0, depth + (token == "{" ? 1 : 0) - (token == "}" ? 1 : 0))
            let declares = depth == 0 && TokenRules.declarationKeywords.contains(token)
            if declares, previous != ".", !TokenRules.declarationKeywords.contains(previous) {
                starts.append(index)
            }
        }
        let ends = starts.dropFirst() + [tokens.count]
        return zip(starts, ends).compactMap { start, end in
            Self.namedDeclaration(Array(tokens[start..<end]))
        }
    }

    /// The declaration that `tokens` hold, its keyword first, or nil for an
    /// import, or for one that names nothing and holds nothing other code
    /// can use without a name.
    static func namedDeclaration(_ tokens: [String]) -> NamedDeclaration? {
        let names = Self.declaredNames(in: tokens).filter { $0 != "_" }
        let unnamedUses = Self.unnamedUses(in: tokens)
        guard !names.isEmpty || !unnamedUses.isEmpty else {
            return nil
        }
        return NamedDeclaration(
            names: names.map(Self.spelledName),
            pathMacros: Self.pathMacros(inTokens: tokens),
            uses: Set(tokens.filter(Self.isIdentifier).map(Self.spelledName)),
            extended: Self.token(at: 0, in: tokens) == "extension" ? Self.typeName(startingAt: 1, in: tokens).map(Self.spelledName) : nil,
            unnamedUses: unnamedUses.map { use in
                guard case .override(let name) = use else {
                    return use
                }
                return .override(Self.spelledName(name))
            }
        )
    }

    /// The names that the declaration `tokens` hold, its keyword first,
    /// declares, as `NamedDeclaration.names` says, and `_` where it names
    /// nothing, which `namedDeclaration(_:)` leaves out.
    static func declaredNames(in tokens: [String]) -> [String] {
        let keyword = Self.token(at: 0, in: tokens)
        let name = Self.token(at: 1, in: tokens)
        switch keyword {
        case "extension":
            return Self.memberNames(in: tokens, extending: name)
        case "let" where name == "(", "var" where name == "(":
            // A tuple's names, as in `let (a, b) = …`.
            return tokens.dropFirst(2).prefix { $0 != ")" }.filter(Self.isIdentifier)
        case "import", "operator", "precedencegroup":
            return []
        default:
            return Self.isIdentifier(name) ? [name] : []
        }
    }

    /// The names of the members that the extension `tokens` hold declares
    /// directly in its body, and `type`, the extended type's, when one of
    /// them is an initializer.
    static func memberNames(in tokens: [String], extending type: String) -> [String] {
        var depth = 0
        var names: [String] = []
        for index in tokens.indices {
            let token = tokens[index]
            let next = Self.token(at: index + 1, in: tokens)
            depth = max(0, depth + (token == "{" ? 1 : 0) - (token == "}" ? 1 : 0))
            guard depth == 1, Self.token(at: index - 1, in: tokens) != "." else {
                continue
            }
            if TokenRules.memberKeywords.contains(token), Self.isIdentifier(next), !TokenRules.memberKeywords.contains(next) {
                Self.appendNew(next, to: &names)
            } else if token == "init" {
                Self.appendNew(type, to: &names)
            }
        }
        return names
    }

    /// What other code can use without naming it in the declaration that
    /// `tokens` hold, its keyword first, as `NamedDeclaration.unnamedUses`
    /// says (row 64).
    static func unnamedUses(in tokens: [String]) -> [UnnamedUse] {
        switch Self.token(at: 0, in: tokens) {
        case "operator":
            return [.operator(Self.operatorSpelling(startingAt: 1, in: tokens))]
        case "precedencegroup":
            return [.precedenceGroup(Self.token(at: 1, in: tokens))]
        case "func" where Self.isOperatorCharacter(Self.token(at: 1, in: tokens)):
            return [.operator(Self.operatorSpelling(startingAt: 1, in: tokens))]
        case "extension":
            return Self.removingRepeats(Self.memberUnnamedUses(in: tokens))
        default:
            return []
        }
    }

    /// What the members of the extension `tokens` hold, directly in its
    /// body, let other code use without naming it: an operator function, a
    /// subscript, `callAsFunction`, and an override, which comes before the
    /// member it overrides.
    static func memberUnnamedUses(in tokens: [String]) -> [UnnamedUse] {
        var depth = 0
        var uses: [UnnamedUse] = []
        for index in tokens.indices {
            let token = tokens[index]
            let next = Self.token(at: index + 1, in: tokens)
            depth = max(0, depth + (token == "{" ? 1 : 0) - (token == "}" ? 1 : 0))
            guard depth == 1, Self.token(at: index - 1, in: tokens) != "." else {
                continue
            }
            switch token {
            case "override" where next != ":":
                // Not a parameter's label, as in `f(override: true)`.
                uses.append(.override(Self.overriddenName(after: index, in: tokens)))
            case "subscript" where next == "(" || next == "<":
                uses.append(.subscript)
            case "func" where Self.isOperatorCharacter(next):
                uses.append(.operator(Self.operatorSpelling(startingAt: index + 1, in: tokens)))
            case "func" where next == "callAsFunction":
                uses.append(.callAsFunction)
            default:
                break
            }
        }
        return uses
    }

    /// The name of the member that the `override` at `index` comes before,
    /// past its other modifiers: a function's, or its operator's, a
    /// variable's, `init` or `subscript`; "" before any other keyword.
    static func overriddenName(after index: Int, in tokens: [String]) -> String {
        let rest = tokens[(index + 1)...].drop(while: TokenRules.memberModifiers.contains)
        let keyword = rest.first ?? ""
        let name = Self.token(at: rest.startIndex + 1, in: tokens)
        switch keyword {
        case "init", "subscript":
            return keyword
        case "func" where Self.isOperatorCharacter(name):
            return Self.operatorSpelling(startingAt: rest.startIndex + 1, in: tokens)
        case "func", "var", "let":
            return name
        default:
            return ""
        }
    }

    /// The operator that the characters at `index` spell, each a token of
    /// its own: `==` for `=`, `=`. A `<` that opens a generic function's
    /// parameters, as in `func == <T>(…)`, whose space the tokens don't
    /// keep, is left out.
    static func operatorSpelling(startingAt index: Int, in tokens: [String]) -> String {
        let characters = tokens[index...].prefix(while: Self.isOperatorCharacter)
        let after = Self.token(at: index + characters.count, in: tokens)
        let generic = characters.count > 1 && characters.last == "<" && Self.isIdentifier(after)
        return (generic ? characters.dropLast() : characters).joined()
    }

    /// True for a token that is one character an operator is spelled with:
    /// punctuation but for brackets, separators and the sigils of
    /// attributes, macros and names, so `√` is one as `=` is.
    static func isOperatorCharacter(_ token: String) -> Bool {
        token.count == 1 && !Self.isIdentifier(token) && !TokenRules.nonOperatorPunctuation.contains(token)
    }

    /// The last component of the type named at `index`, as
    /// `NamedDeclaration.extended` says: `Bar` for `Foo.Bar<Int>`, and
    /// `Array` or `Dictionary` for `[Int]` and `[String: Int]`.
    static func typeName(startingAt index: Int, in tokens: [String]) -> String? {
        guard Self.token(at: index, in: tokens) == "[" else {
            return Self.plainTypeName(startingAt: index, in: tokens)
        }
        let end = Self.closing(index, in: tokens) ?? tokens.count
        let inside = Self.atDepthZero(tokens[(index + 1)..<end])
        return inside.contains(":") ? "Dictionary" : "Array"
    }

    /// The last component of the type named at `index` when it isn't in
    /// brackets: `Bar` for `Foo.Bar<Int>`.
    static func plainTypeName(startingAt index: Int, in tokens: [String]) -> String? {
        let name = tokens[min(index, tokens.count)...].prefix { token in
            token != "<"
        }
        return Self.lastName(in: name)
    }

    /// The index of the bracket that closes the one at `index`, `>` for `<`
    /// and `]` for `[`, or nil when none does.
    static func closing(_ index: Int, in tokens: [String]) -> Int? {
        var open: [String] = []
        for position in tokens.indices.dropFirst(index) {
            switch tokens[position] {
            case "<", "[", "(":
                open.append(tokens[position])
            case ">", "]", ")":
                _ = open.popLast()
            default:
                break
            }
            if open.isEmpty {
                return position
            }
        }
        return nil
    }

    /// The tokens of `tokens` outside any `<…>`, `[…]` and `(…)` they hold.
    static func atDepthZero(_ tokens: ArraySlice<String>) -> [String] {
        var depth = 0
        var outside: [String] = []
        for token in tokens {
            if ["<", "[", "("].contains(token) {
                depth += 1
            } else if [">", "]", ")"].contains(token) {
                depth = max(0, depth - 1)
            } else if depth == 0 {
                outside.append(token)
            }
        }
        return outside
    }

    // MARK: Type headers

    /// Every type that `tokens` declare, at any depth, and every extension,
    /// as `TestDeclarations.typeHeaders` says (row 64).
    static func typeHeaders(inTokens tokens: [String]) -> [TypeHeader] {
        tokens.indices.compactMap { index in
            Self.typeHeader(at: index, in: tokens)
        }
    }

    /// The type that the keyword at `index` declares or extends, or nil when
    /// it is no such keyword: `class` before `func`, `var` or another
    /// keyword is a modifier, and `actor` before `=` a name.
    static func typeHeader(at index: Int, in tokens: [String]) -> TypeHeader? {
        let keyword = tokens[index]
        let next = Self.token(at: index + 1, in: tokens)
        guard TokenRules.inheritingKeywords.contains(keyword), Self.token(at: index - 1, in: tokens) != "." else {
            return nil
        }
        guard keyword != "extension" else {
            return Self.extensionHeader(at: index, in: tokens)
        }
        guard Self.isIdentifier(next), !TokenRules.typeHeaderStops.contains(next) else {
            return nil
        }
        let generic = Self.token(at: index + 2, in: tokens) == "<" ? Self.closing(index + 2, in: tokens) : nil
        let clause = Self.inheritanceClause(after: (generic ?? index + 1) + 1, in: tokens)
        return TypeHeader(kind: keyword == "class" ? .class : .type, name: Self.spelledName(next), inherits: clause.map(Self.spelledName))
    }

    /// The type that the `extension` at `index` extends, with the types its
    /// clause inherits, as `typeHeader(at:in:)` gives it.
    static func extensionHeader(at index: Int, in tokens: [String]) -> TypeHeader? {
        let name = Self.typeName(startingAt: index + 1, in: tokens)
        let clause = Self.inheritanceClause(after: Self.endOfType(startingAt: index + 1, in: tokens), in: tokens)
        return name.map { name in
            TypeHeader(kind: .extension, name: Self.spelledName(name), inherits: clause.map(Self.spelledName))
        }
    }

    /// The index just past the type named at `index`, as in an extension's
    /// `Foo.Bar<Int>` or `[String: Int]`.
    static func endOfType(startingAt index: Int, in tokens: [String]) -> Int {
        var position = index
        while tokens.indices.contains(position) {
            let token = tokens[position]
            if ["<", "["].contains(token) {
                position = (Self.closing(position, in: tokens) ?? tokens.count) + 1
            } else if Self.isIdentifier(token) && token != "where" || token == "." {
                position += 1
            } else {
                break
            }
        }
        return position
    }

    /// The last components of the types an inheritance clause names when one
    /// starts at `index`, with `:`, as `TypeHeader.inherits` says; none when
    /// none starts there.
    static func inheritanceClause(after index: Int, in tokens: [String]) -> [String] {
        guard Self.token(at: index, in: tokens) == ":" else {
            return []
        }
        let clause = tokens[min(index + 1, tokens.count)...].prefix { token in
            token != "{" && token != "where"
        }
        let entries = Self.atDepthZero(clause).split { token in
            token == "," || token == "&"
        }
        return entries.compactMap(Self.inheritedName)
    }

    /// The last component of the type an entry of an inheritance clause
    /// names, after its attributes, as `@unchecked`; nil for a suppressed
    /// one, `~Copyable`, and for `class`, which only restricts a protocol to
    /// classes.
    static func inheritedName(_ entry: ArraySlice<String>) -> String? {
        guard entry.first != "~", entry.first != "class" else {
            return nil
        }
        guard entry.first == "@" else {
            return Self.lastName(in: entry)
        }
        return Self.inheritedName(entry.dropFirst(2))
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

    /// The macros among `tokens` that give the file's own path, as
    /// `TestDeclarations.pathMacros` says: `#filePath` and `#file`, but for
    /// one in parentheses after `=`, a parameter's default value, or after
    /// the label `file:` or `filePath:` (row 83). After `filePath:` in a call
    /// that makes a URL, `URL(filePath: #filePath)`, it counts (row 90).
    static func pathMacros(inTokens tokens: [String]) -> [String] {
        var open: [Int] = []
        var macros: [String] = []
        for index in tokens.indices {
            let token = tokens[index]
            switch token {
            case "(", "[", "{":
                open.append(index)
            case ")", "]", "}":
                _ = open.popLast()
            case "#" where ["filePath", "file"].contains(Self.token(at: index + 1, in: tokens)):
                let previous = Self.token(at: index - 1, in: tokens)
                let label = Self.token(at: index - 2, in: tokens)
                let parenthesis = open.last.flatMap { tokens[$0] == "(" ? $0 : nil }
                let labelled = previous == ":" && ["file", "filePath"].contains(label)
                let makesURL = label == "filePath" && parenthesis.map { Self.makesURL(callAt: $0, in: tokens) } == true
                let passedOn = parenthesis != nil && (previous == "=" || (labelled && !makesURL))
                let macro = "#" + Self.token(at: index + 1, in: tokens)
                if !passedOn, !macros.contains(macro) {
                    macros.append(macro)
                }
            default:
                break
            }
        }
        return macros
    }

    /// True when the `(` at `index` opens a call that makes a URL, whose
    /// argument `filePath:` is a path to read from (row 90): `URL(…)`, also
    /// as `Foundation.URL(…)`, `URL.init(…)`, or `.init(…)` where the type
    /// is inferred. `.init(…)` after any other name, as `FilePath.init(…)`,
    /// isn't.
    static func makesURL(callAt index: Int, in tokens: [String]) -> Bool {
        let callee = Self.token(at: index - 1, in: tokens)
        guard callee == "init", Self.token(at: index - 2, in: tokens) == "." else {
            return callee == "URL"
        }
        let type = Self.token(at: index - 3, in: tokens)
        return type == "URL" || !Self.isIdentifier(type)
    }

    /// True when the `func` at `index` declares a method that XCTest would
    /// run, in a type that `keyword` declares: `test…()`, a name that starts
    /// with `test` and no parameters, neither `static` nor `class`, in a
    /// class or an extension (row 70). A struct's, an enum's or a protocol's
    /// `test…()` is a helper's, and so is a free function's without `@Test`.
    /// It runs only in a test case, as `XCTestCases` decides (row 71).
    static func isXCTestMethod(at index: Int, in tokens: [String], inTypeDeclaredBy keyword: String?) -> Bool {
        let signature = (1...3).map { offset in
            Self.token(at: index + offset, in: tokens)
        }
        let named = signature[0].hasPrefix("test") && signature[1] == "(" && signature[2] == ")"
        let inTestCase = keyword.map(TokenRules.xcTestTypeKeywords.contains) ?? false
        return named && inTestCase && !Self.isTypeMethod(at: index, in: tokens)
    }

    /// True when the `func` at `index` declares a method XCTest runs in
    /// `declaration`, a test case of `file`.
    static func isXCTestMethod(at index: Int, in tokens: [String], inTestCase declaration: TopLevelDeclaration?, of file: XCTestFile) -> Bool {
        guard let declaration, file.isTestCase(declaration.keyword, declaration.name) else {
            return false
        }
        return Self.isXCTestMethod(at: index, in: tokens, inTypeDeclaredBy: declaration.keyword)
    }

    /// True when the modifiers before the `func` at `index` hold `static` or
    /// `class`.
    static func isTypeMethod(at index: Int, in tokens: [String]) -> Bool {
        let before = tokens[..<index].reversed().prefix(while: TokenRules.methodModifiers.contains)
        return before.contains(where: TokenRules.typeMethodModifiers.contains)
    }

    /// The token at `index`, or an empty string past either end.
    static func token(at index: Int, in tokens: [String]) -> String {
        tokens.indices.contains(index) ? tokens[index] : ""
    }

    /// The name of the attribute that the `@` at `index` starts, the last
    /// component of a qualified one: `Test` for `@Test` and for
    /// `@Testing.Test`. Nil when the token there is no `@`.
    static func attributeName(at index: Int, in tokens: [String]) -> String? {
        guard tokens[index] == "@" else {
            return nil
        }
        return Self.lastName(in: tokens[(index + 1)...])
    }

    /// The last component of the qualified name that tokens start with:
    /// `B` for `A . B`, and `A` for `A` alone. Nil for no tokens.
    static func lastName(in tokens: ArraySlice<String>) -> String? {
        guard let first = tokens.first else {
            return nil
        }
        let rest = tokens.dropFirst()
        guard rest.first == ".", rest.count > 1 else {
            return first
        }
        return Self.lastName(in: rest.dropFirst())
    }

    /// True when the type named at `index` is in a type's inheritance list or
    /// is the type an extension extends, as `XCTestCase` is in
    /// `class LegacyTests: XCTestCase` and in `extension XCTestCase`: going
    /// back from it over names and the punctuation of a list of types reaches
    /// a keyword that declares a type first.
    static func isInheritedOrExtended(at index: Int, in tokens: [String]) -> Bool {
        let before = tokens[..<index].reversed()
        let declaration = before.first { token in
            !Self.isInTypeList(token)
        }
        return declaration.map(TokenRules.inheritingKeywords.contains) ?? false
    }

    /// True for a token that a list of types can hold: a name that is no
    /// keyword these lists stop at, or `.`, `,`, `:`, `<`, `>` and `&`.
    static func isInTypeList(_ token: String) -> Bool {
        let stops = TokenRules.inheritingKeywords.union(TokenRules.nonInheritingKeywords)
        let isName = Self.isIdentifier(token) && !stops.contains(token)
        return isName || TokenRules.typeListPunctuation.contains(token)
    }

    /// Appends `name` to `names` when it is an identifier not yet there.
    static func appendNew(_ name: String, to names: inout [String]) {
        guard Self.isIdentifier(name), !names.contains(name) else {
            return
        }
        names.append(name)
    }

    // MARK: Helpers

    /// True when tokens declare a helper at the top level, as
    /// `TestDeclarations.declaresHelpers` says.
    static func declaresHelpers(inTokens tokens: [String], file: XCTestFile) -> Bool {
        let declarations = Self.topLevelDeclarations(inTokens: tokens, file: file)
        let suites = declarations.filter(\.holdsTests).map(\.name)
        let suiteNames = Set(suites)
        return declarations.contains { declaration in
            declaration.isHelper(besides: suiteNames)
        }
    }

    /// The declarations at the top level of tokens. A declaration begins
    /// with one of `TokenRules.declarationKeywords`, and its attributes and
    /// modifiers are the top-level tokens since the one before it began: so
    /// `private` and `@Test` count for the next declaration, and a test
    /// inside braces for the last one.
    /// A class that `file` takes for a test case holds tests, and so does a
    /// class or an extension that holds a method XCTest runs in it.
    static func topLevelDeclarations(inTokens tokens: [String], file: XCTestFile) -> [TopLevelDeclaration] {
        var declarations: [TopLevelDeclaration] = []
        var depth = 0
        var marked = false
        var isPrivate = false
        for index in tokens.indices {
            let token = tokens[index]
            let previous = Self.token(at: index - 1, in: tokens)
            let next = Self.token(at: index + 1, in: tokens)
            let attribute = Self.attributeName(at: index, in: tokens)
            let marksATest = attribute == "Test" || attribute == "Suite"
            switch token {
            case "{":
                depth += 1
            case "}":
                depth = max(0, depth - 1)
            case "@" where marksATest && depth == 0:
                marked = true
            case "@" where marksATest:
                Self.markLast(&declarations)
            case "func" where depth > 0 && Self.isXCTestMethod(at: index, in: tokens, inTestCase: declarations.last, of: file):
                Self.markLast(&declarations)
            case "XCTestCase" where declarations.last?.keyword != "extension" && Self.isInheritedOrExtended(at: index, in: tokens):
                // A test case, not `extension XCTestCase`, whose members
                // are helpers every test case may call.
                Self.markLast(&declarations)
            case _ where previous == ".":
                // A member's name, which may spell a keyword.
                break
            case _ where depth == 0 && TokenRules.privateModifiers.contains(token) && next != "(":
                // Not `private(set)`, which leaves the declaration readable.
                isPrivate = true
            case _ where depth == 0 && TokenRules.declarationKeywords.contains(token) && !TokenRules.declarationKeywords.contains(previous):
                // Not the `struct` of `import struct Models.User`.
                let testCase = token == "class" && file.isTestCase(token, next)
                let declaration = TopLevelDeclaration(keyword: token, name: next, isPrivate: isPrivate, holdsTests: marked || testCase)
                declarations.append(declaration)
                marked = false
                isPrivate = false
            default:
                break
            }
        }
        return declarations
    }

    /// Takes the last declaration as one that holds tests.
    static func markLast(_ declarations: inout [TopLevelDeclaration]) {
        guard let last = declarations.last else {
            return
        }
        declarations[declarations.count - 1] = last.holdingTests()
    }

    // MARK: Imports

    /// The module an `import` in a line's tokens names, or nil when the line
    /// imports nothing. For `import struct Models.User`, this is `Models`.
    static func importedModule(inTokens tokens: [String]) -> String? {
        let statement = Self.droppingAttributesAndModifiers(ArraySlice(tokens))
        guard statement.first == "import" else {
            return nil
        }
        let path = Self.droppingImportKind(statement.dropFirst())
        guard let module = path.first, Self.isIdentifier(module) else {
            return nil
        }
        return module
    }

    /// The tokens after any leading attributes, such as `@testable`,
    /// `@_spi(Internal)` and `@preconcurrency`, and access modifiers, such as
    /// the `public` of Swift 6's `public import Foo`.
    static func droppingAttributesAndModifiers(_ tokens: ArraySlice<String>) -> ArraySlice<String> {
        var rest = tokens
        while rest.first == "@" {
            rest = Self.droppingAttribute(rest)
        }
        while let first = rest.first, TokenRules.accessModifiers.contains(first) {
            rest = rest.dropFirst()
        }
        return rest
    }

    /// The tokens after the attribute they start with: its `@`, its name and
    /// any arguments in parentheses.
    static func droppingAttribute(_ tokens: ArraySlice<String>) -> ArraySlice<String> {
        let afterAt = tokens.dropFirst()
        let hasName = afterAt.first.map(Self.isIdentifier) ?? false
        let afterName = hasName ? afterAt.dropFirst() : afterAt
        guard afterName.first == "(" else {
            return afterName
        }
        let closing = afterName.drop { token in
            token != ")"
        }
        return closing.dropFirst()
    }

    /// The tokens after the kind of a single-declaration import, such as the
    /// `struct` of `import struct Models.User`.
    static func droppingImportKind(_ tokens: ArraySlice<String>) -> ArraySlice<String> {
        guard let first = tokens.first, TokenRules.importKinds.contains(first) else {
            return tokens
        }
        return tokens.dropFirst()
    }

    // MARK: Lexing helpers

    static func isIdentifier(_ s: String) -> Bool {
        guard let first = s.unicodeScalars.first else {
            return false
        }
        return first == "_" || CharacterSet.letters.contains(first) || first == "`"
    }

    /// Splits code into identifiers/keywords and single-character punctuation.
    /// A backticked identifier is one token, spelled as
    /// `TestName.spelled(_:)` spells it: `` `café` `` is `café`, and
    /// `` `adds two numbers` `` keeps its backticks (row 34), as does a word
    /// the scanner reads as a keyword, as `` `class` `` (row 95), which
    /// `spelledName(_:)` spells for the facts. One that no backtick closes on
    /// its line is read as if it had none.
    static func tokenize(_ code: String) -> [String] {
        var tokens: [String] = []
        var current = ""
        var quoted: String?

        func flush() {
            guard !current.isEmpty else {
                return
            }
            tokens.append(current)
            current = ""
        }

        for scalar in code.unicodeScalars {
            if let name = quoted {
                switch scalar {
                case "`":
                    tokens.append(TokenRules.escapedKeywords.contains(name) ? "`\(name)`" : TestName.spelled(name))
                    quoted = nil
                case "\n":
                    tokens += Self.tokenize(name)
                    quoted = nil
                default:
                    quoted = name + String(scalar)
                }
                continue
            }
            switch scalar {
            case "`":
                flush()
                quoted = ""
            case _ where scalar == "_" || CharacterSet.alphanumerics.contains(scalar):
                current.unicodeScalars.append(scalar)
            case _ where CharacterSet.whitespacesAndNewlines.contains(scalar):
                flush()
            default:
                flush()
                tokens.append(String(scalar))
            }
        }
        flush()
        if let name = quoted {
            tokens += Self.tokenize(name)
        }
        return tokens
    }

    /// Replaces comments, string-literal contents and regex literals with
    /// spaces, keeping newlines, so later passes see only code. Handles nested
    /// block comments, multi-line and raw strings, string interpolation, and
    /// regex literals bare (`/…/`) and extended (`#/…/#`).
    static func stripCommentsAndStrings(_ source: String) -> String {
        Self.lexed(source).stripped
    }

    /// `source` as the lexer reads it: stripped, as
    /// `stripCommentsAndStrings(_:)` gives it, and what each of its scalars
    /// is, code, comment or part of a literal (row 62).
    static func lexed(_ source: String) -> Lexed {
        let s = Array(source.unicodeScalars)
        var out = String.UnicodeScalarView()
        out.reserveCapacity(s.count)
        var kinds: [ScalarKind] = []
        kinds.reserveCapacity(s.count)

        enum Context {
            // nil: top level; n: inside \( … ) with n open parentheses.
            case code(interpolationParens: Int?)
            case string(hashes: Int, multiline: Bool)
        }
        var stack: [Context] = [.code(interpolationParens: nil)]
        var i = 0

        func at(_ offset: Int) -> Unicode.Scalar? {
            i + offset < s.count ? s[i + offset] : nil
        }

        func blanked(_ c: Unicode.Scalar) -> Unicode.Scalar {
            c == "\n" ? "\n" : " "
        }

        // The last scalar of the last token before here, or nil at the start:
        // a `"` after a string or regex literal. Comments don't change it, as
        // they don't change the previous token of Swift's lexer.
        var lastTokenEnd: Unicode.Scalar? = nil

        // Copies the next scalar unchanged and moves past it.
        func keep() {
            if !CharacterSet.whitespacesAndNewlines.contains(s[i]) {
                lastTokenEnd = s[i]
            }
            out.append(s[i])
            kinds.append(.code)
            i += 1
        }

        // Blanks the next `count` scalars, or as many as are left, each a
        // scalar of `kind`, and moves past them.
        func skip(_ count: Int, as kind: ScalarKind) {
            let end = min(i + count, s.count)
            let blanks = s[i..<end].map(blanked)
            out.append(contentsOf: blanks)
            kinds.append(contentsOf: repeatElement(kind, count: end - i))
            i = end
        }

        // Blanks a line comment, up to its newline.
        func skipLineComment() {
            let end = s[i...].firstIndex(of: "\n") ?? s.count
            skip(end - i, as: .comment)
        }

        // Blanks a block comment, which may nest.
        func skipBlockComment() {
            var nesting = 0
            repeat {
                switch (s[i], at(1)) {
                case ("/", "*"?):
                    nesting += 1
                    skip(2, as: .comment)
                case ("*", "/"?):
                    nesting -= 1
                    skip(2, as: .comment)
                default:
                    skip(1, as: .comment)
                }
            } while i < s.count && nesting > 0
        }

        // The delimiter of a string literal that starts here, or nil when
        // none does: its number of `#`s, and whether it is multiline.
        func stringOpening() -> (hashes: Int, multiline: Bool)? {
            let hashes = s[i...].prefix { c in c == "#" }.count
            guard at(hashes) == "\"" else {
                return nil
            }
            let multiline = at(hashes + 1) == "\"" && at(hashes + 2) == "\""
            return (hashes, multiline)
        }

        // True when the scalars here start with `delimiter`.
        func startsWith(_ delimiter: [Unicode.Scalar]) -> Bool {
            s[i...].starts(with: delimiter)
        }

        // How sure Swift's lexer is of a regex literal that starts here:
        // certain where nothing else can start, and possible where a prefix
        // `/` could, which holds only if the literal is well formed.
        enum RegexOpening {
            case certain
            case possible
        }

        // The opening of a bare regex literal at the `/` here, as Swift's
        // lexer reads one (SE-0354), or nil when none can start. The `/` is
        // part of an operator, the run of operator scalars it is in. Right
        // after a token, that operator is postfix or binary, and no regex. In
        // front of a token, it is a prefix, and the literal possible. Free on
        // both sides, the literal is certain where an expression starts, and
        // there is none after an operand: a name, a number, a closing bracket,
        // a literal, or a keyword that is a value, as `self`. Never where the
        // `/` names an operator, as after `func`. An operator of more scalars
        // free on both sides, such as `+/`, is taken for a binary one.
        func bareRegexOpening() -> RegexOpening? {
            let run = out.reversed().prefix(while: TokenRules.operatorScalars.contains)
            let start = i - run.count
            let before = start > 0 ? s[start - 1] : " "
            let afterComment = before == "/" && start > 1 && s[start - 2] == "*"
            guard !run.contains("/"), TokenRules.separatorsBefore.contains(before) || afterComment else {
                return nil
            }
            let code = out.reversed().dropFirst(run.count).drop { c in
                CharacterSet.whitespacesAndNewlines.contains(c)
            }
            let afterName = lastTokenEnd.map(TokenRules.isNameScalar) ?? false
            let word = afterName ? TokenRules.trailingWord(code) : ""
            let end = i + 1 + s[(i + 1)...].prefix(while: TokenRules.operatorScalars.contains).count
            let rightBound = end < s.count && !TokenRules.separatorsAfter.contains(s[end])
            guard !TokenRules.keywordsBeforeAnOperator.contains(word) else {
                return nil
            }
            guard !rightBound else {
                return .possible
            }
            guard run.isEmpty else {
                return nil
            }
            guard let last = lastTokenEnd else {
                return .certain
            }
            guard !afterName else {
                return TokenRules.keywordsBeforeARegex.contains(word) ? .certain : nil
            }
            guard !TokenRules.scalarsBeforeNoRegex.contains(last) else {
                return nil
            }
            return TokenRules.scalarsBeforeAPossibleRegex.contains(last) ? .possible : .certain
        }

        // The length of a regex literal that starts here, or nil when none
        // does, read as Swift's lexer reads it: `#/…/#`, with as many `#`s at
        // both ends, which spans lines when a newline follows its opening, or
        // a bare `/…/`. A backslash escapes the scalar after it. A possible
        // literal holds only when it closes, ends in no space or tab, and
        // closes every group it opens. A certain one left open ends at the end
        // of its line, or the end of its first line if it spans lines.
        func regexLength() -> Int? {
            let hashes = s[i...].prefix { c in c == "#" }.count
            guard at(hashes) == "/", let opening = hashes > 0 ? RegexOpening.certain : bareRegexOpening() else {
                return nil
            }
            let closing = [Unicode.Scalar("/")] + Array(repeating: Unicode.Scalar("#"), count: hashes)
            let start = i + hashes + 1
            let blanks = s[start...].prefix { c in c == " " || c == "\t" }.count
            let firstNewline = hashes > 0 && s[(start + blanks)...].first == "\n" ? start + blanks : nil
            let open = opening == .certain ? (firstNewline ?? s.count) - i : nil
            var j = start
            var groups = 0
            var classes = 0
            var lastSpace = -1
            while j < s.count {
                switch s[j] {
                case "\n" where firstNewline == nil:
                    return opening == .certain ? j - i : nil
                case "/" where hashes == 0 && (j + 1 < s.count && (s[j + 1] == "*" || s[j + 1] == "/")):
                    // A comment, which the lexer prefers to a closing slash.
                    return opening == .certain ? j - i : nil
                case "/" where s[j...].starts(with: closing):
                    let holds = opening == .certain || lastSpace != j - 1
                    return holds ? j + closing.count - i : nil
                case "\\" where j + 1 < s.count && s[j + 1] != "\n":
                    j += 1
                case "[":
                    classes += 1
                case "]":
                    classes = max(classes - 1, 0)
                case "(" where classes == 0:
                    groups += 1
                case ")" where classes == 0 && groups == 0 && opening == .possible:
                    return nil
                case ")" where classes == 0:
                    groups = max(groups - 1, 0)
                case " ", "\t":
                    lastSpace = j
                default:
                    break
                }
                j += 1
            }
            return open
        }

        // One step in code: a comment, the start of a string, a regex
        // literal, the end of an interpolation, or a scalar kept as it is.
        func stepInCode(interpolationParens parens: Int?) {
            switch (s[i], at(1), stringOpening(), regexLength(), parens) {
            case ("/", "/"?, _, _, _):
                skipLineComment()
            case ("/", "*"?, _, _, _):
                skipBlockComment()
            case (_, _, _, let length?, _):
                skip(length, as: .literal)
                lastTokenEnd = "\""
            case (_, _, let opening?, _, _):
                let quotes = opening.multiline ? 3 : 1
                skip(opening.hashes + quotes, as: .literal)
                stack.append(.string(hashes: opening.hashes, multiline: opening.multiline))
            case ("(", _, _, _, let parens?):
                stack[stack.count - 1] = .code(interpolationParens: parens + 1)
                keep()
            case (")", _, _, _, 0?):
                // Closes the interpolation, back in its string.
                stack.removeLast()
                skip(1, as: .literal)
            case (")", _, _, _, let parens?):
                stack[stack.count - 1] = .code(interpolationParens: parens - 1)
                keep()
            default:
                keep()
            }
        }

        // One step in a string: an interpolation, an escape sequence, the end
        // of the string, or a scalar blanked.
        func stepInString(hashes: Int, multiline: Bool) {
            let hashMarks = Array(repeating: Unicode.Scalar("#"), count: hashes)
            let quotes = Array(repeating: Unicode.Scalar("\""), count: multiline ? 3 : 1)
            let escape = startsWith(["\\"] + hashMarks)
            switch s[i] {
            case "\\" where escape && at(1 + hashes) == "(":
                // Opens an interpolation, which is code up to its closing
                // parenthesis.
                skip(2 + hashes, as: .literal)
                stack.append(.code(interpolationParens: 0))
            case "\\" where escape:
                // An escape sequence, blanked with the character it escapes.
                skip(2 + hashes, as: .literal)
            case "\"" where startsWith(quotes + hashMarks):
                skip(quotes.count + hashes, as: .literal)
                stack.removeLast()
                lastTokenEnd = "\""
            case "\n" where !multiline:
                // Ends a single-line string left open at the end of its line.
                stack.removeLast()
                lastTokenEnd = "\""
                skip(1, as: .code)
            default:
                skip(1, as: .literal)
            }
        }

        while i < s.count, let context = stack.last {
            switch context {
            case .code(let parens):
                stepInCode(interpolationParens: parens)
            case .string(let hashes, let multiline):
                stepInString(hashes: hashes, multiline: multiline)
            }
        }
        return Lexed(stripped: String(out), kinds: kinds)
    }
}


extension TokenScanner {
    /// A declaration at the top level of a file, as
    /// `topLevelDeclarations(inTokens:)` reads it.
    struct TopLevelDeclaration: Equatable {
        init(keyword: String, name: String, isPrivate: Bool, holdsTests: Bool) {
            self.keyword = keyword
            self.name = name
            self.isPrivate = isPrivate
            self.holdsTests = holdsTests
        }

        /// The same declaration, holding tests.
        func holdingTests() -> Self {
            Self(keyword: self.keyword, name: self.name, isPrivate: self.isPrivate, holdsTests: true)
        }

        /// True when other files can use the declaration and it holds no
        /// tests: no `import`, nothing `private` or `fileprivate`, and no
        /// extension of one of `suites`, the file's declarations that hold
        /// tests.
        func isHelper(besides suites: Set<String>) -> Bool {
            let extendsASuite = self.keyword == "extension" && suites.contains(self.name)
            return self.keyword != "import" && !self.isPrivate && !self.holdsTests && !extendsASuite
        }

        /// The keyword it begins with, such as `func` or `extension`.
        let keyword: String
        /// The token after the keyword: the name it declares, or for
        /// `extension A.B`, `A`.
        let name: String
        let isPrivate: Bool
        let holdsTests: Bool
    }
}


extension TokenScanner {
    /// A file's top-level classes that inherit a type and its top-level
    /// extensions, as XCTest may run their methods, and which of them are
    /// test cases (row 71).
    struct XCTestFile {
        init(tokens: [String], xcTestCases: XCTestCases) {
            var declarations: [(keyword: String, name: String)] = []
            var classes: [String: String] = [:]
            var depth = 0
            for index in tokens.indices {
                let token = tokens[index]
                let next = TokenScanner.token(at: index + 1, in: tokens)
                depth = max(0, depth + (token == "{" ? 1 : 0) - (token == "}" ? 1 : 0))
                let declares = depth == 0 && TokenRules.xcTestTypeKeywords.contains(token)
                guard declares, TokenScanner.token(at: index - 1, in: tokens) != ".", TokenScanner.isIdentifier(next) else {
                    continue
                }
                let superclass = TokenScanner.superclass(ofClassAt: index, in: tokens)
                guard token == "extension" || superclass != nil, next != "XCTestCase" else {
                    continue
                }
                let name = TokenScanner.spelledName(next)
                declarations.append((token, name))
                if let superclass, classes[name] == nil {
                    classes[name] = TokenScanner.spelledName(superclass)
                }
            }
            self.declarations = declarations
            self.classes = classes
            self.xcTestCases = xcTestCases
            self.testCases = xcTestCases.testCases(among: classes)
        }

        /// True when the type that `keyword` declares or extends, named
        /// `name`, is a test case.
        func isTestCase(_ keyword: String, _ name: String) -> Bool {
            switch keyword {
            case "class":
                self.testCases.contains(name)
            case "extension":
                self.xcTestCases.isTestCase(extending: name, given: self.testCases)
            default:
                false
            }
        }

        /// The file's classes and extensions, once each by name, with the
        /// methods XCTest would run in each, `testMethods`.
        func types(testMethods: [String: Int]) -> [XCTestType] {
            var seen: Set<String> = []
            return self.declarations.compactMap { declaration in
                guard seen.insert(declaration.name).inserted else {
                    return nil
                }
                let superclass = self.classes[declaration.name]
                let isTestCase = if superclass == nil {
                    self.isTestCase("extension", declaration.name)
                } else {
                    self.isTestCase("class", declaration.name)
                }
                return XCTestType(
                    name: declaration.name,
                    superclass: superclass,
                    testMethods: testMethods[declaration.name] ?? 0,
                    isTestCase: isTestCase
                )
            }
        }

        let declarations: [(keyword: String, name: String)]
        /// The classes that inherit a type, by name, with the first type each
        /// inherits.
        let classes: [String: String]
        let xcTestCases: XCTestCases
        let testCases: Set<String>
    }

    /// The first type that the class whose `class` is at `index` inherits,
    /// the last component of its name: `Base` for `class A: Base`,
    /// `class A<T>: Kit.Base<T>` and `class A: Base, Sendable`. Nil for a
    /// class that inherits nothing, and for a keyword that declares no class.
    static func superclass(ofClassAt index: Int, in tokens: [String]) -> String? {
        guard tokens[index] == "class" else {
            return nil
        }
        var position = index + 2
        if Self.token(at: position, in: tokens) == "<" {
            // The class's own generic parameters, which may nest.
            var depth = 0
            while position < tokens.count {
                depth += tokens[position] == "<" ? 1 : (tokens[position] == ">" ? -1 : 0)
                position += 1
                if depth == 0 {
                    break
                }
            }
        }
        guard Self.token(at: position, in: tokens) == ":" else {
            return nil
        }
        return Self.lastName(in: tokens[(position + 1)...])
    }
}


extension TokenScanner: CodeShapeScanning {
    /// What a scalar of a file is to the lexer (row 62).
    enum ScalarKind {
        case code
        case comment
        case literal
    }

    /// A file as `lexed(_:)` reads it.
    struct Lexed {
        init(stripped: String, kinds: [ScalarKind]) {
            self.stripped = stripped
            self.kinds = kinds
        }

        /// The file with its comments and literals blanked.
        let stripped: String
        /// What each of the file's scalars is, in their order.
        let kinds: [ScalarKind]
    }

    /// What separates a token from the one before it: nothing, spaces, or a
    /// newline. A comment counts as spaces, or as a newline when it holds
    /// one.
    enum Gap: Comparable {
        case none
        case space
        case newline

        /// How a punctuation token's text shows the gap before it.
        var marker: String {
            switch self {
            case .none:
                ""
            case .space:
                " "
            case .newline:
                "\n"
            }
        }
    }

    /// The shape of `source`'s code (row 62): its names and numbers, as
    /// `tokenize(_:)` splits code but keeping backticks, each literal whole
    /// with its white space, and each punctuation scalar with the gap
    /// before it, as a name or literal after an operator scalar. The gaps
    /// decide whether an operator is prefix, postfix or binary, and whether
    /// a parenthesis on a line of its own calls what is before it; reading
    /// no syntax, the scanner keeps them all.
    public static func codeShape(of source: String) -> CodeShape {
        let scalars = Array(source.unicodeScalars)
        let kinds = Self.lexed(source).kinds
        var elements: [CodeShape.Element] = []
        var tokens: [String] = []
        var word: (marker: String, text: String.UnicodeScalarView, kind: ScalarKind, line: Int, column: Int)? = nil
        var gap = Gap.newline
        var afterOperator = false
        var line = 1
        var column = 1
        // Inside backticks, where white space is part of the name (row 34).
        var quoted = false

        // Ends the name, number or literal being read, if any.
        func flush() {
            guard let open = word else {
                return
            }
            let text = String(open.text)
            elements.append(CodeShape.Element(open.marker + text, line: open.line, column: open.column))
            tokens.append(text)
            word = nil
            afterOperator = false
        }

        // Starts a name, number or literal of `kind` at `scalar`.
        func start(_ scalar: Unicode.Scalar, as kind: ScalarKind) {
            flush()
            let marker = afterOperator ? gap.marker : ""
            word = (marker, String.UnicodeScalarView([scalar]), kind, line, column)
            gap = .none
        }

        for (scalar, kind) in zip(scalars, kinds) {
            let blank = CharacterSet.whitespacesAndNewlines.contains(scalar)
            let inName = quoted && scalar != "\n" || scalar == "_" || scalar == "`" || CharacterSet.alphanumerics.contains(scalar)
            quoted = kind == .code && scalar == "`" ? !quoted : quoted && scalar != "\n"
            switch kind {
            case .literal where word?.kind == .literal, .code where inName && word?.kind == .code:
                word?.text.append(scalar)
            case .literal:
                start(scalar, as: .literal)
            case .code where inName:
                start(scalar, as: .code)
            case .code where !blank:
                flush()
                elements.append(CodeShape.Element(gap.marker + String(scalar), line: line, column: column))
                tokens.append(String(scalar))
                gap = .none
                afterOperator = TokenRules.operatorScalars.contains(scalar)
            case .code, .comment:
                flush()
                gap = max(gap, scalar == "\n" ? .newline : .space)
            }
            line += scalar == "\n" ? 1 : 0
            column = scalar == "\n" ? 1 : column + 1
        }
        flush()
        return CodeShape(elements: elements, usesPositions: CodeShape.usesPositions(tokens))
    }
}
